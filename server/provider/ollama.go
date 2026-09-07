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

// Ollama 是本地 Ollama 模型的 provider 实现。
// API: POST {base_url}/api/chat，body 含 model/messages/tools，stream:false（内部非流式）。
// 与 OpenAI 兼容协议不同点：tool_calls.arguments 是对象（非字符串）；tool 消息无需 tool_call_id。
type Ollama struct {
	name    string
	baseURL string
	model   string
	stream  bool
	client  *http.Client
}

// NewOllama 构造一个 Ollama provider。Ollama 无需 API key。
func NewOllama(baseURL, model string, stream bool) *Ollama {
	return &Ollama{
		name:    "ollama",
		baseURL: strings.TrimRight(baseURL, "/"),
		model:   model,
		stream:  stream,
		client:  &http.Client{Timeout: 600 * time.Second},
	}
}

func (p *Ollama) Name() string { return p.name }

// Chat 实现 ModelProvider。内部跑 tool-call loop，与 OpenAICompat 同构。
func (p *Ollama) Chat(ctx context.Context, req ChatRequest) (<-chan StreamEvent, error) {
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
				"stream":   false,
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
			}
			resp, err := p.callAPI(ctx, body)
			if err != nil {
				ch <- EventError(fmt.Sprintf("ollama call failed: %v", err))
				return
			}
			msg, ok := resp["message"].(map[string]any)
			if !ok {
				ch <- EventError("ollama: empty message in response")
				return
			}
			content, _ := msg["content"].(string)
			toolCalls := parseOllamaToolCalls(msg["tool_calls"])
			if len(toolCalls) > 0 {
				// 把 assistant 的 tool_call 消息追加到上下文（Ollama 格式：tool_calls 在 message 中）
				assistantMsg := map[string]any{
					"role":       "assistant",
					"content":    content,
					"tool_calls": ollamaToolCallsFormat(toolCalls),
				}
				messages = append(messages, assistantMsg)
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
					// Ollama 格式：tool 消息只需 role+content，无需 tool_call_id
					resultJSON, _ := json.Marshal(result.Data)
					messages = append(messages, map[string]any{
						"role":    "tool",
						"content": string(resultJSON),
					})
				}
				continue
			}
			// 无工具调用，输出最终文本
			if content != "" {
				for _, r := range content {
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

func (p *Ollama) callAPI(ctx context.Context, body map[string]any) (map[string]any, error) {
	buf, err := json.Marshal(body)
	if err != nil {
		return nil, err
	}
	url := p.baseURL + "/api/chat"
	httpReq, err := http.NewRequestWithContext(ctx, http.MethodPost, url, bytes.NewReader(buf))
	if err != nil {
		return nil, err
	}
	httpReq.Header.Set("Content-Type", "application/json")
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

// parseOllamaToolCalls 解析 Ollama 响应的 tool_calls 字段。
// 格式：[{ "function": { "name": "...", "arguments": {...} } }]
func parseOllamaToolCalls(v any) []openAIToolCall {
	arr, ok := v.([]any)
	if !ok {
		return nil
	}
	var out []openAIToolCall
	for _, item := range arr {
		tc, ok := item.(map[string]any)
		if !ok {
			continue
		}
		fn, ok := tc["function"].(map[string]any)
		if !ok {
			continue
		}
		name, _ := fn["name"].(string)
		args, _ := fn["arguments"].(map[string]any)
		if args == nil {
			args = map[string]any{}
		}
		out = append(out, openAIToolCall{
			ID:   strField(tc, "id"),
			Name: name,
			Args: args,
		})
	}
	return out
}

// ollamaToolCallsFormat 把内部 toolCall 转为 Ollama 期望的 tool_calls 格式。
// 与 OpenAI 不同：arguments 是对象（非字符串）。
func ollamaToolCallsFormat(calls []openAIToolCall) []map[string]any {
	out := make([]map[string]any, 0, len(calls))
	for _, c := range calls {
		out = append(out, map[string]any{
			"function": map[string]any{
				"name":      c.Name,
				"arguments": c.Args,
			},
		})
	}
	return out
}
