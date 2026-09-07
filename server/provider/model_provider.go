// Package provider 定义与模型无关的 ModelProvider 契约、工具调用类型与 SSE 流事件。
// 所有 provider（agnes/openai_compat/ollama）实现同一接口，可热切换。
package provider

import (
	"context"
	"encoding/json"
)

// ChatMessage 是与模型对话的一条消息。
type ChatMessage struct {
	Role    string `json:"role"`    // system|user|assistant|tool
	Content string `json:"content"`
}

// ToolSpec 暴露给模型的工具声明（OpenAI function-calling 格式）。
type ToolSpec struct {
	Name        string          `json:"name"`
	Description string          `json:"description"`
	Parameters  json.RawMessage `json:"parameters"` // JSON Schema
}

// ToolCall 是模型请求调用某个工具的实例。
type ToolCall struct {
	Name string         `json:"name"`
	Args map[string]any `json:"args"`
}

// ToolResult 是工具执行的返回。
type ToolResult struct {
	Name string         `json:"name"`
	Data map[string]any `json:"data"`
}

// ToolExecutor 由编排核心实现：provider 在模型请求工具时回调它。
type ToolExecutor func(ctx context.Context, call ToolCall) (ToolResult, error)

// ChatRequest 是发给 active provider 的请求。
type ChatRequest struct {
	Messages []ChatMessage
	Tools    []ToolSpec
	Exec     ToolExecutor // provider 内部跑 tool-call loop 时调用
}

// StreamEvent 与 shared-contracts §3 的 SSE 事件一一对应。
// 字段使用 omitempty，未设置的字段不会序列化到 JSON。
type StreamEvent struct {
	Type    string         `json:"type"`              // token|tool_call|tool_result|card|done|error
	Text    string         `json:"text,omitempty"`    // type=token
	Name    string         `json:"name,omitempty"`    // type=tool_call|tool_result
	Args    map[string]any `json:"args,omitempty"`    // type=tool_call
	Data    map[string]any `json:"data,omitempty"`    // type=tool_result
	Kind    string         `json:"kind,omitempty"`    // type=card
	Title   string         `json:"title,omitempty"`   // type=card
	SongIDs []string       `json:"songIds,omitempty"` // type=card
	Reason  string         `json:"reason,omitempty"`  // type=card
	Usage   map[string]int `json:"usage,omitempty"`   // type=done
	Message string         `json:"message,omitempty"` // type=error
}

// ModelProvider：所有模型统一契约。编排核心只依赖此接口，不感知背后模型。
type ModelProvider interface {
	Name() string
	Chat(ctx context.Context, req ChatRequest) (<-chan StreamEvent, error)
}

// 辅助构造常用事件。
func EventToken(text string) StreamEvent {
	return StreamEvent{Type: "token", Text: text}
}

func EventToolCall(name string, args map[string]any) StreamEvent {
	return StreamEvent{Type: "tool_call", Name: name, Args: args}
}

func EventToolResult(name string, data map[string]any) StreamEvent {
	return StreamEvent{Type: "tool_result", Name: name, Data: data}
}

func EventCard(kind, title string, songIds []string, reason string) StreamEvent {
	return StreamEvent{Type: "card", Kind: kind, Title: title, SongIDs: songIds, Reason: reason}
}

func EventDone(tokens int) StreamEvent {
	return StreamEvent{Type: "done", Usage: map[string]int{"tokens": tokens}}
}

func EventError(msg string) StreamEvent {
	return StreamEvent{Type: "error", Message: msg}
}
