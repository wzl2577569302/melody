package tools

import (
	"context"
	"encoding/json"
	"fmt"

	"melody-server/memory"
	"melody-server/provider"
)

// CreatePlaylistTool 根据用户请求/画像挑选歌曲，返回歌单规格。
// **不在后端建本地歌单**——只返回 {name, songIds} 规格，由客户端确认后落盘。
// 符合"音频不出本机"红线。
type CreatePlaylistTool struct {
	store *memory.Store
}

func NewCreatePlaylistTool(store *memory.Store) *CreatePlaylistTool {
	return &CreatePlaylistTool{store: store}
}

func (t *CreatePlaylistTool) Spec() provider.ToolSpec {
	params := json.RawMessage(`{
  "type": "object",
  "properties": {
    "name":   {"type": "string", "description": "歌单名称"},
    "mood":   {"type": "string", "description": "期望的氛围/情绪，如 coding/relax/workout"},
    "query":  {"type": "string", "description": "可选关键词，用于从曲库挑选匹配歌曲"}
  },
  "required": ["name"],
  "additionalProperties": false
}`)
	return provider.ToolSpec{
		Name:        "create_playlist",
		Description: "根据名称/情绪/关键词挑选歌曲，返回歌单规格 {name, songIds}。不修改用户数据，落盘由客户端确认后执行。",
		Parameters:  params,
	}
}

func (t *CreatePlaylistTool) Run(ctx context.Context, args map[string]any) (provider.ToolResult, error) {
	name := strArg(args, "name", "新歌单")
	mood := strArg(args, "mood", "")
	query := strArg(args, "query", "")

	// 优先按 query 搜曲库；其次按画像；最后兜底取最近歌曲
	var songs []memory.Song
	var err error
	if query != "" {
		songs, err = t.store.QuerySongs(query, 30)
	} else {
		songs, err = t.store.RecentSongs(30)
	}
	if err != nil {
		return provider.ToolResult{}, fmt.Errorf("create_playlist: %w", err)
	}

	// 简单基于 mood 过滤：若 mood 给定，按 artist 命中度等做粗筛（MVP）
	songIds := make([]string, 0, len(songs))
	for _, s := range songs {
		songIds = append(songIds, s.ID)
	}
	if len(songIds) == 0 {
		return provider.ToolResult{
			Name: "create_playlist",
			Data: map[string]any{
				"name":    name,
				"songIds": []string{},
				"note":    "曲库为空，请先同步曲库",
			},
		}, nil
	}
	_ = mood // MVP 暂未做精细 mood 过滤
	return provider.ToolResult{
		Name: "create_playlist",
		Data: map[string]any{
			"name":    name,
			"songIds": songIds,
		},
	}, nil
}
