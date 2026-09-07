package server

import (
	"context"
	"fmt"
	"strings"
	"time"

	"melody-server/memory"
	"melody-server/provider"
	"melody-server/tools"
)

// Agent 编排 /api/chat 的处理：
// 1. 组装 system prompt（含用户画像）
// 2. 从 ToolRegistry 取工具声明，注入 Exec 闭包
// 3. 调 active provider.Chat 拿事件流
type Agent struct {
	store     *memory.Store
	providers *provider.ProviderRegistry
	tools     *tools.ToolRegistry
}

func NewAgent(store *memory.Store, providers *provider.ProviderRegistry, tools *tools.ToolRegistry) *Agent {
	return &Agent{store: store, providers: providers, tools: tools}
}

// ChatRequestWire 是客户端发来的 chat 请求体，对齐 shared-contracts §2。
// enableTools 用 *bool 实现"默认 true"：未传或传 null 时为 true，显式传 false 才禁用工具。
type ChatRequestWire struct {
	Messages      []provider.ChatMessage `json:"messages"`
	EnableTools   *bool                  `json:"enableTools"`
	Stream        bool                   `json:"stream"`
}

// EnableToolsValue 返回 enableTools 的解析值（默认 true）。
func (c ChatRequestWire) EnableToolsValue() bool {
	if c.EnableTools == nil {
		return true
	}
	return *c.EnableTools
}

// Chat 发起一次 agent 对话，返回事件流。
func (a *Agent) Chat(ctx context.Context, req ChatRequestWire) (<-chan provider.StreamEvent, error) {
	p, err := a.providers.Active()
	if err != nil {
		return nil, fmt.Errorf("no active provider: %w", err)
	}
	systemPrompt := a.buildSystemPrompt()
	messages := make([]provider.ChatMessage, 0, len(req.Messages)+1)
	messages = append(messages, provider.ChatMessage{Role: "system", Content: systemPrompt})
	messages = append(messages, req.Messages...)
	chatReq := provider.ChatRequest{
		Messages: messages,
		Tools:    nil,
		Exec:     nil,
	}
	if req.EnableToolsValue() {
		chatReq.Tools = a.tools.EnabledSpecs()
		chatReq.Exec = func(ctx context.Context, call provider.ToolCall) (provider.ToolResult, error) {
			return a.tools.Exec(ctx, call)
		}
	}
	return p.Chat(ctx, chatReq)
}

// buildSystemPrompt 构造 system prompt：
// - 声明身份与工具能力
// - 推荐必须带理由
// - 涉及建歌单/改列表时返回规格由客户端确认，不自行修改用户数据
// - 注入用户画像（若可分析得出）
func (a *Agent) buildSystemPrompt() string {
	var b strings.Builder
	b.WriteString("你是「音乐管家」，一个理解用户音乐偏好的助手。\n")
	b.WriteString("可用工具：\n")
	b.WriteString("- query_library：在用户曲库镜像中搜索歌曲/艺人/专辑\n")
	b.WriteString("- create_playlist：根据名称/情绪/关键词挑曲，返回歌单规格 {name, songIds}，不修改用户本地数据\n")
	b.WriteString("- recommend：基于画像与行为日志推荐歌曲，必须返回 songIds 与可读 reason\n")
	b.WriteString("- analyze_pref：分析行为日志派生用户画像\n")
	b.WriteString("\n规则：\n")
	b.WriteString("1. 推荐必须带可读理由（reason 字段），解释为什么选这些歌。\n")
	b.WriteString("2. 涉及建歌单/改列表时，返回规格数据 {name, songIds} 由客户端确认后落盘，绝不自行修改用户数据。\n")
	b.WriteString("3. 不接触音频文件路径；只看库元数据镜像与行为日志。\n")
	b.WriteString("4. 回答用中文，友好简洁。\n")

	// 注入用户画像
	if a.store != nil {
		profile, err := a.store.AnalyzePrefs()
		if err == nil && profile != nil && (len(profile.TopArtists) > 0 || len(profile.ActiveHours) > 0) {
			b.WriteString("\n用户偏好：\n")
			if len(profile.TopArtists) > 0 {
				b.WriteString(fmt.Sprintf("- 常听艺人：%s\n", strings.Join(profile.TopArtists, "、")))
			}
			if len(profile.ActiveHours) > 0 {
				b.WriteString(fmt.Sprintf("- 活跃时段：%d 点前后\n", profile.ActiveHours[0]))
			}
			if profile.MoodVector.Energy > 0 || profile.MoodVector.Valence > 0 {
				b.WriteString(fmt.Sprintf("- 情绪向量：能量 %.2f / 正向 %.2f\n", profile.MoodVector.Energy, profile.MoodVector.Valence))
			}
			b.WriteString(fmt.Sprintf("- 画像更新：%s\n", time.UnixMilli(profile.UpdatedAt).Format("2006-01-02 15:04")))
		}
	}
	return b.String()
}
