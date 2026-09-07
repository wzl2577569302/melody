package provider

import (
	"bytes"
	"context"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"strings"
	"time"
)

// OpenAICompat 实现任意 OpenAI 兼容 /chat/completions 的 provider。
// 适用于 GPT/通义/文心/Agnes 等。各 provider 通过构造函数注入差异化配置。
type OpenAICompat struct {
	name    string
	baseURL string
	apiKey  string
	model   string
	stream  bool
	client  *http.Client
}

// NewOpenAICompat 构造一个 OpenAI 兼容 provider。
func NewOpenAICompat(name, baseURL, apiKey, model string, stream bool) *OpenAICompat {
	return &OpenAICompat{
		name:    name,
		baseURL: strings.TrimRight(baseURL, "/"),
		apiKey:  apiKey,
		model:   model,
		stream:  stream,
		client:  &http.Client{Timeout: 120 * time.Second},
	}
}

func (p *OpenAICompat) Name() string { return p.name }

// Chat 实现 ModelProvider。
// 内部跑 tool-call loop：调模型 → 若有 tool_calls 则用 req.Exec 执行 → 结果回灌 → 继续，直到最终文本/卡片。
// 全程把 token/tool_call/tool_result/card/done/error 写入返回的 channel。
//
// 内部用 []any 维护消息历史，以兼容 OpenAI tool_calls/tool_call_id 等额外字段。
func (p *OpenAICompat) Chat(ctx context.Context, req ChatRequest) (<-chan StreamEvent, error) {
	ch := make(chan StreamEvent, 32)
	go func() {
		defer close(ch)
		// 将 ChatMessage 转为 map[string]any，以便后续注入 tool_calls
		messages := make([]any, 0, len(req.Messages)+4)
		for _, m := range req.Messages {
			messages = append(messages, map[string]any{
				"role":    m.Role,
				"content": m.Content,
			})
		}
		const maxIter = 8
		totalTokens := 0
		for iter := 0; iter < maxIter; iter++ {
			body := map[string]any{
				"model":    p.model,
				"messages": messages,
				"stream":   false, // MVP：内部用非流式 API，外部再分 token 事件
			}
			if len(req.Tools) > 0 {
				tools := make([]map[string]any, 0, len(req.Tools))
				for _, t := range req.Tools {
					tools = append(tools, map[string]any{
						"type": "function",
						"function": map[string]any{
							"name":        t.Name,
							"description": t.Description,
							"parameters":  t.Parameters,
						},
					})
				}
				body["tools"] = tools
				body["tool_choice"] = "auto"
			}
			resp, err := p.callAPI(ctx, body)
			if err != nil {
				ch <- EventError(fmt.Sprintf("%s call failed: %v", p.name, err))
				return
			}
			choice := firstChoice(resp)
			if choice == nil {
				ch <- EventError("empty response from model")
				return
			}
			if usage := respUsage(resp); usage != nil {
				if t, ok := usage["total_tokens"]; ok {
					totalTokens += t
				}
			}
			toolCalls := choiceToolCalls(choice)
			if len(toolCalls) > 0 {
				// 把 assistant 的 tool_call 消息追加到上下文（保留 tool_calls 字段）
				assistantMsg := map[string]any{
					"role":       "assistant",
					"content":    msgContent(choice),
					"tool_calls": toolCallsToOpenAIFormat(toolCalls),
				}
				messages = append(messages, assistantMsg)
				// 逐个执行工具
				for _, tc := range toolCalls {
					ch <- EventToolCall(tc.Name, tc.Args)
					if req.Exec == nil {
						ch <- EventError(fmt.Sprintf("no tool executor for %s", tc.Name))
						return
					}
					result, err := req.Exec(ctx, ToolCall{Name: tc.Name, Args: tc.Args})
					if err != nil {
						ch <- EventError(fmt.Sprintf("tool %s failed: %v", tc.Name, err))
						return
					}
					ch <- EventToolResult(result.Name, result.Data)
					if ev, ok := cardFromToolResult(result); ok {
						ch <- ev
					}
					// OpenAI 格式：tool 消息需带 tool_call_id
					resultJSON, _ := json.Marshal(result.Data)
					messages = append(messages, map[string]any{
						"role":         "tool",
						"tool_call_id": tc.ID,
						"content":      string(resultJSON),
					})
				}
				continue
			}
			// 没有工具调用，输出最终文本
			text := msgContent(choice)
			if text != "" {
				for _, r := range text {
					select {
					case <-ctx.Done():
						return
					default:
					}
					ch <- EventToken(string(r))
				}
			}
			ch <- EventDone(totalTokens)
			return
		}
		ch <- EventError("exceeded tool-call loop iteration limit")
	}()
	return ch, nil
}

func (p *OpenAICompat) callAPI(ctx context.Context, body map[string]any) (map[string]any, error) {
	buf, err := json.Marshal(body)
	if err != nil {
		return nil, err
	}
	url := p.baseURL + "/chat/completions"
	httpReq, err := http.NewRequestWithContext(ctx, http.MethodPost, url, bytes.NewReader(buf))
	if err != nil {
		return nil, err
	}
	httpReq.Header.Set("Content-Type", "application/json")
	if p.apiKey != "" {
		httpReq.Header.Set("Authorization", "Bearer "+p.apiKey)
	}
	resp, err := p.client.Do(httpReq)
	if err != nil {
		return nil, err
	}
	defer resp.Body.Close()
	data, _ := io.ReadAll(resp.Body)
	if resp.StatusCode >= 400 {
		return nil, fmt.Errorf("http %d: %s", resp.StatusCode, truncate(data, 200))
	}
	var parsed map[string]any
	if err := json.Unmarshal(data, &parsed); err != nil {
		return nil, fmt.Errorf("decode response: %w (body: %s)", err, truncate(data, 200))
	}
	return parsed, nil
}

func truncate(b []byte, n int) string {
	if len(b) <= n {
		return string(b)
	}
	return string(b[:n]) + "..."
}

// ====== OpenAI 响应解析辅助 ======

func firstChoice(resp map[string]any) map[string]any {
	choices, ok := resp["choices"].([]any)
	if !ok || len(choices) == 0 {
		return nil
	}
	c, ok := choices[0].(map[string]any)
	if !ok {
		return nil
	}
	return c
}

func choiceMsg(choice map[string]any) map[string]any {
	if m, ok := choice["message"].(map[string]any); ok {
		return m
	}
	return map[string]any{}
}

func msgContent(choice map[string]any) string {
	m := choiceMsg(choice)
	if c, ok := m["content"].(string); ok {
		return c
	}
	return ""
}

func choiceToolCalls(choice map[string]any) []openAIToolCall {
	m := choiceMsg(choice)
	raw, ok := m["tool_calls"].([]any)
	if !ok {
		return nil
	}
	var out []openAIToolCall
	for _, item := range raw {
		tc, ok := item.(map[string]any)
		if !ok {
			continue
		}
		fn, ok := tc["function"].(map[string]any)
		if !ok {
			continue
		}
		name, _ := fn["name"].(string)
		argsStr, _ := fn["arguments"].(string)
		args := map[string]any{}
		if argsStr != "" {
			_ = json.Unmarshal([]byte(argsStr), &args)
		}
		out = append(out, openAIToolCall{
			ID:   strField(tc, "id"),
			Name: name,
			Args: args,
		})
	}
	return out
}

type openAIToolCall struct {
	ID   string
	Name string
	Args map[string]any
}

func toolCallsToOpenAIFormat(calls []openAIToolCall) []map[string]any {
	out := make([]map[string]any, 0, len(calls))
	for _, c := range calls {
		argBytes, _ := json.Marshal(c.Args)
		out = append(out, map[string]any{
			"id":   c.ID,
			"type": "function",
			"function": map[string]any{
				"name":      c.Name,
				"arguments": string(argBytes),
			},
		})
	}
	return out
}

func respUsage(resp map[string]any) map[string]int {
	u, ok := resp["usage"].(map[string]any)
	if !ok {
		return nil
	}
	out := map[string]int{}
	for k, v := range u {
		if n, ok := v.(float64); ok {
			out[k] = int(n)
		}
	}
	return out
}

func strField(m map[string]any, key string) string {
	if v, ok := m[key].(string); ok {
		return v
	}
	return ""
}

// cardFromToolResult 判断工具结果是否应渲染为 card 事件。
// recommend: 有 songIds + reason
// create_playlist: 有 name + songIds
func cardFromToolResult(result ToolResult) (StreamEvent, bool) {
	switch result.Name {
	case "recommend":
		songIds := toStringSlice(result.Data["songIds"])
		reason := strFromAny(result.Data["reason"])
		if len(songIds) > 0 {
			return EventCard("recommend", "为你推荐", songIds, reason), true
		}
	case "create_playlist":
		songIds := toStringSlice(result.Data["songIds"])
		name := strFromAny(result.Data["name"])
		if len(songIds) > 0 {
			return EventCard("playlist", name, songIds, "请确认是否创建歌单"), true
		}
	}
	return StreamEvent{}, false
}

func toStringSlice(v any) []string {
	if v == nil {
		return nil
	}
	if s, ok := v.([]string); ok {
		return s
	}
	if arr, ok := v.([]any); ok {
		out := make([]string, 0, len(arr))
		for _, e := range arr {
			if s, ok := e.(string); ok {
				out = append(out, s)
			}
		}
		return out
	}
	return nil
}

func strFromAny(v any) string {
	if v == nil {
		return ""
	}
	if s, ok := v.(string); ok {
		return s
	}
	return fmt.Sprintf("%v", v)
}
