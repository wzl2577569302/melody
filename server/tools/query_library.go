package tools

import (
	"context"
	"encoding/json"
	"fmt"
	"strings"

	"melody-server/memory"
	"melody-server/provider"
)

// QueryLibraryTool 在库元数据镜像中模糊搜索歌曲/艺人/专辑。
// 工具只碰元数据镜像，不接触音频文件/路径。
type QueryLibraryTool struct {
	store *memory.Store
}

func NewQueryLibraryTool(store *memory.Store) *QueryLibraryTool {
	return &QueryLibraryTool{store: store}
}

func (t *QueryLibraryTool) Spec() provider.ToolSpec {
	params := json.RawMessage(`{
  "type": "object",
  "properties": {
    "query": {"type": "string", "description": "搜索关键词，匹配歌曲名/艺人/专辑"},
    "limit": {"type": "integer", "description": "返回上限，默认 20", "default": 20}
  },
  "additionalProperties": false
}`)
	return provider.ToolSpec{
		Name:        "query_library",
		Description: "在用户的本地曲库元数据镜像中搜索歌曲/艺人/专辑。返回匹配的 songIds 与摘要。不接触音频文件路径。",
		Parameters:  params,
	}
}

func (t *QueryLibraryTool) Run(ctx context.Context, args map[string]any) (provider.ToolResult, error) {
	query := strArg(args, "query", "")
	limit := intArg(args, "limit", 20)
	if limit <= 0 {
		limit = 20
	}
	if limit > 100 {
		limit = 100
	}
	songs, err := t.store.QuerySongs(query, limit)
	if err != nil {
		return provider.ToolResult{}, fmt.Errorf("query_library: %w", err)
	}
	songIds := make([]string, 0, len(songs))
	lines := make([]string, 0, len(songs))
	for _, s := range songs {
		songIds = append(songIds, s.ID)
		lines = append(lines, fmt.Sprintf("- %s — %s (%s)", s.Title, s.Artist, s.Album))
	}
	summary := fmt.Sprintf("找到 %d 首相关歌曲", len(songs))
	if query != "" {
		summary = fmt.Sprintf("找到 %d 首与 %q 相关的歌曲", len(songs), query)
	}
	if len(lines) > 0 {
		summary += ":\n" + strings.Join(lines, "\n")
	} else {
		summary = "曲库中没有匹配的歌曲"
	}
	return provider.ToolResult{
		Name: "query_library",
		Data: map[string]any{
			"songIds": songIds,
			"summary": summary,
			"count":   len(songs),
		},
	}, nil
}
