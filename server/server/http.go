package server

import (
	"encoding/json"
	"fmt"
	"net/http"
	"strings"

	"melody-server/memory"
	"melody-server/provider"
)

// LibrarySyncRequest 对齐 shared-contracts §4 的库同步请求体。
// 客户端发送的 songs **绝不包含 path 字段**；本结构也不接受 path。
type LibrarySyncRequest struct {
	Songs      []memory.Song `json:"songs"`
	DeletedIDs []string      `json:"deletedIds"`
}

// LibrarySyncResponse 返回体。
type LibrarySyncResponse struct {
	Accepted int `json:"accepted"`
}

// HTTPServer 持有所有依赖，由 main 注入后注册路由。
type HTTPServer struct {
	token     string
	store     *memory.Store
	agent     *Agent
	providers ActiveProvider
}

// ActiveProvider 暴露当前 active provider 名字给 /health 端点。
type ActiveProvider interface {
	ActiveName() string
}

// NewHTTPServer 构造一个 HTTPServer。
func NewHTTPServer(token string, store *memory.Store, agent *Agent, providers ActiveProvider) *HTTPServer {
	return &HTTPServer{
		token:     token,
		store:     store,
		agent:     agent,
		providers: providers,
	}
}

// Routes 返回路由 handler。使用标准库 http.ServeMux。
func (s *HTTPServer) Routes() http.Handler {
	mux := http.NewServeMux()
	mux.HandleFunc("/health", s.handleHealth)
	mux.HandleFunc("/api/library/sync", s.withAuth(s.handleLibrarySync))
	mux.HandleFunc("/api/behavior/log", s.withAuth(s.handleBehaviorLog))
	mux.HandleFunc("/api/behavior/batch", s.withAuth(s.handleBehaviorBatch))
	mux.HandleFunc("/api/chat", s.withAuth(s.handleChat))
	return mux
}

// withAuth 是中间件，校验 Authorization: Bearer <token>。
func (s *HTTPServer) withAuth(h http.HandlerFunc) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		if !s.checkAuth(r) {
			writeJSON(w, http.StatusUnauthorized, map[string]any{
				"error": "unauthorized",
			})
			return
		}
		h(w, r)
	}
}

func (s *HTTPServer) checkAuth(r *http.Request) bool {
	if s.token == "" {
		// 未配置 token 时允许（仅开发模式）；生产建议必须配置。
		return true
	}
	header := r.Header.Get("Authorization")
	const prefix = "Bearer "
	if !strings.HasPrefix(header, prefix) {
		return false
	}
	return strings.TrimPrefix(header, prefix) == s.token
}

// GET /health → {"ok":true,"provider":"<active>"}（不需要 token）
func (s *HTTPServer) handleHealth(w http.ResponseWriter, r *http.Request) {
	name := ""
	if s.providers != nil {
		name = s.providers.ActiveName()
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"ok":       true,
		"provider": name,
	})
}

// POST /api/library/sync → upsert + delete；返回 {"accepted":N}
// 客户端发来的 songs 必须无 path 字段（合规红线）。
func (s *HTTPServer) handleLibrarySync(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodPost {
		writeJSON(w, http.StatusMethodNotAllowed, map[string]any{"error": "method not allowed"})
		return
	}
	var req LibrarySyncRequest
	if err := decodeJSON(r, &req); err != nil {
		writeJSON(w, http.StatusBadRequest, map[string]any{"error": err.Error()})
		return
	}
	n, err := s.store.UpsertSongs(req.Songs)
	if err != nil {
		writeJSON(w, http.StatusInternalServerError, map[string]any{"error": err.Error()})
		return
	}
	if len(req.DeletedIDs) > 0 {
		if _, err := s.store.DeleteSongs(req.DeletedIDs); err != nil {
			writeJSON(w, http.StatusInternalServerError, map[string]any{"error": err.Error()})
			return
		}
	}
	writeJSON(w, http.StatusOK, LibrarySyncResponse{Accepted: n})
}

// POST /api/behavior/log → 单条；返回 {"ok":true}
func (s *HTTPServer) handleBehaviorLog(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodPost {
		writeJSON(w, http.StatusMethodNotAllowed, map[string]any{"error": "method not allowed"})
		return
	}
	var log memory.BehaviorLog
	if err := decodeJSON(r, &log); err != nil {
		writeJSON(w, http.StatusBadRequest, map[string]any{"error": err.Error()})
		return
	}
	if err := s.store.InsertBehavior(log); err != nil {
		writeJSON(w, http.StatusInternalServerError, map[string]any{"error": err.Error()})
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"ok": true})
}

// POST /api/behavior/batch → 批量；返回 {"accepted":N}
func (s *HTTPServer) handleBehaviorBatch(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodPost {
		writeJSON(w, http.StatusMethodNotAllowed, map[string]any{"error": "method not allowed"})
		return
	}
	var logs []memory.BehaviorLog
	if err := decodeJSON(r, &logs); err != nil {
		writeJSON(w, http.StatusBadRequest, map[string]any{"error": err.Error()})
		return
	}
	n, err := s.store.InsertBehaviors(logs)
	if err != nil {
		writeJSON(w, http.StatusInternalServerError, map[string]any{"error": err.Error()})
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"accepted": n})
}

// POST /api/chat → SSE 流式返回（见 agent.go + sse.go）
func (s *HTTPServer) handleChat(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodPost {
		writeJSON(w, http.StatusMethodNotAllowed, map[string]any{"error": "method not allowed"})
		return
	}
	var req ChatRequestWire
	if err := decodeJSON(r, &req); err != nil {
		writeJSON(w, http.StatusBadRequest, map[string]any{"error": err.Error()})
		return
	}
	// shared-contracts §2: enableTools 默认 true。
	// ChatRequestWire.EnableTools 为 *bool：未传或传 null 时默认 true，
	// 显式传 false 才禁用工具（见 agent.go EnableToolsValue）。

	sse, err := NewSSEWriter(w)
	if err != nil {
		writeJSON(w, http.StatusInternalServerError, map[string]any{"error": err.Error()})
		return
	}
	ch, err := s.agent.Chat(r.Context(), req)
	if err != nil {
		_ = sse.WriteEvent(provider.EventError(err.Error()))
		return
	}
	for ev := range ch {
		if err := sse.WriteEvent(ev); err != nil {
			return
		}
	}
}

// ====== 辅助函数 ======

func writeJSON(w http.ResponseWriter, status int, v any) {
	w.Header().Set("Content-Type", "application/json; charset=utf-8")
	w.WriteHeader(status)
	_ = json.NewEncoder(w).Encode(v)
}

func decodeJSON(r *http.Request, v any) error {
	dec := json.NewDecoder(r.Body)
	dec.DisallowUnknownFields() // 严格模式：未声明的字段报错，避免误传 path
	if err := dec.Decode(v); err != nil {
		return fmt.Errorf("decode json: %w", err)
	}
	return nil
}
