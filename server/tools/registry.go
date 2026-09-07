package tools

import (
	"context"
	"fmt"

	"melody-server/provider"
)

// ToolRegistry 管理工具的注册与启用。
// enabled 来自 config.tools.enabled；未启用的工具不暴露给模型。
type ToolRegistry struct {
	tools   map[string]Tool
	enabled map[string]bool
}

func NewToolRegistry() *ToolRegistry {
	return &ToolRegistry{
		tools:   map[string]Tool{},
		enabled: map[string]bool{},
	}
}

// Register 注册一个工具。
func (r *ToolRegistry) Register(t Tool) {
	r.tools[t.Spec().Name] = t
}

// Enable 启用指定名字的工具。未注册的名字会被忽略。
func (r *ToolRegistry) Enable(name string) {
	if _, ok := r.tools[name]; ok {
		r.enabled[name] = true
	}
}

// EnableAll 启用所有已注册工具。
func (r *ToolRegistry) EnableAll() {
	for name := range r.tools {
		r.enabled[name] = true
	}
}

// EnabledSpecs 返回启用工具的 ToolSpec 列表，供 provider 暴露给模型。
func (r *ToolRegistry) EnabledSpecs() []provider.ToolSpec {
	out := make([]provider.ToolSpec, 0, len(r.enabled))
	for name := range r.enabled {
		if t, ok := r.tools[name]; ok {
			out = append(out, t.Spec())
		}
	}
	return out
}

// Exec 执行一个 ToolCall，返回 ToolResult。
func (r *ToolRegistry) Exec(ctx context.Context, call provider.ToolCall) (provider.ToolResult, error) {
	t, ok := r.tools[call.Name]
	if !ok {
		return provider.ToolResult{}, fmt.Errorf("tool %q not registered", call.Name)
	}
	if !r.enabled[call.Name] {
		return provider.ToolResult{}, fmt.Errorf("tool %q not enabled", call.Name)
	}
	return t.Run(ctx, call.Args)
}

// Names 返回所有已注册工具的名字。
func (r *ToolRegistry) Names() []string {
	names := make([]string, 0, len(r.tools))
	for n := range r.tools {
		names = append(names, n)
	}
	return names
}
