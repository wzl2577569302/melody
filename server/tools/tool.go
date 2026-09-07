// Package tools 实现可注册的 Tool 抽象。
// 每个工具实现同一 Tool 接口，由编排核心注入 memory.Store 后即可注册到 ToolRegistry。
// 工具只碰库元数据镜像 + 行为日志，绝不接触音频文件/路径。
package tools

import (
	"context"

	"melody-server/provider"
)

// Tool 是所有工具的统一契约。
type Tool interface {
	// Spec 返回暴露给模型的工具声明（OpenAI function-calling 格式）。
	Spec() provider.ToolSpec
	// Run 执行工具，返回 ToolResult.Data。
	Run(ctx context.Context, args map[string]any) (provider.ToolResult, error)
}
