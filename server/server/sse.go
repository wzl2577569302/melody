// Package server 提供 REST + SSE 端点，严格对齐 shared-contracts §2 与 §3。
package server

import (
	"encoding/json"
	"fmt"
	"net/http"

	"melody-server/provider"
)

// SSEWriter 把 StreamEvent 编码成 `data: <json>\n\n` 写出。
// 字段名严格对齐 shared-contracts §3。
type SSEWriter struct {
	w       http.ResponseWriter
	flusher http.Flusher
}

// NewSSEWriter 设置 SSE 必需的响应头并返回 writer。
// 调用方需在写之前调用之。
func NewSSEWriter(w http.ResponseWriter) (*SSEWriter, error) {
	flusher, ok := w.(http.Flusher)
	if !ok {
		return nil, fmt.Errorf("response writer does not support flushing")
	}
	h := w.Header()
	h.Set("Content-Type", "text/event-stream")
	h.Set("Cache-Control", "no-cache, no-transform")
	h.Set("Connection", "keep-alive")
	h.Set("X-Accel-Buffering", "no") // nginx 等代理立即透传
	w.WriteHeader(http.StatusOK)
	flusher.Flush()
	return &SSEWriter{w: w, flusher: flusher}, nil
}

// WriteEvent 编码并写出一个 SSE 事件。
func (s *SSEWriter) WriteEvent(ev provider.StreamEvent) error {
	buf, err := json.Marshal(ev)
	if err != nil {
		return fmt.Errorf("marshal sse event: %w", err)
	}
	if _, err := fmt.Fprintf(s.w, "data: %s\n\n", buf); err != nil {
		return err
	}
	s.flusher.Flush()
	return nil
}

// WriteComment 写出 SSE 注释行（如心跳），格式为 ": <text>\n\n"。
func (s *SSEWriter) WriteComment(text string) error {
	if _, err := fmt.Fprintf(s.w, ": %s\n\n", text); err != nil {
		return err
	}
	s.flusher.Flush()
	return nil
}
