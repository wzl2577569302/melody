package tools

import (
	"context"
	"encoding/json"
	"fmt"
	"strings"

	"melody-server/memory"
	"melody-server/provider"
)

// RecommendTool 基于用户画像 + 行为日志推荐歌曲，必须带 reason。
// 返回 {songIds, reason}，由客户端渲染成卡片。
type RecommendTool struct {
	store *memory.Store
}

func NewRecommendTool(store *memory.Store) *RecommendTool {
	return &RecommendTool{store: store}
}

func (t *RecommendTool) Spec() provider.ToolSpec {
	params := json.RawMessage(`{
  "type": "object",
  "properties": {
    "scene": {"type": "string", "description": "场景，如 coding/commute/sleep"},
    "mood":  {"type": "string", "description": "期望情绪，如 happy/calm/energetic"}
  },
  "additionalProperties": false
}`)
	return provider.ToolSpec{
		Name:        "recommend",
		Description: "基于用户画像与行为日志推荐歌曲，返回 songIds 与可读的理由 reason。仅在库元数据镜像上工作。",
		Parameters:  params,
	}
}

func (t *RecommendTool) Run(ctx context.Context, args map[string]any) (provider.ToolResult, error) {
	scene := strArg(args, "scene", "")
	mood := strArg(args, "mood", "")

	profile, _ := t.store.AnalyzePrefs()

	// 推荐策略：先按 top artist 找歌；不够则取最近行为涉及的歌；最后兜底取曲库前 N 首
	var topArtists []string
	if profile != nil {
		topArtists = profile.TopArtists
	}
	candidates, err := t.store.SongsByArtists(topArtists, 30)
	if err != nil || len(candidates) == 0 {
		candidates, err = t.store.RecentSongs(30)
		if err != nil {
			return provider.ToolResult{}, fmt.Errorf("recommend: %w", err)
		}
	}
	if len(candidates) == 0 {
		return provider.ToolResult{
			Name: "recommend",
			Data: map[string]any{
				"songIds": []string{},
				"reason":  "曲库为空，请先同步曲库后再来推荐",
			},
		}, nil
	}

	// 取前 10 首
	limit := 10
	if len(candidates) < limit {
		limit = len(candidates)
	}
	songIds := make([]string, 0, limit)
	titles := make([]string, 0, limit)
	for i := 0; i < limit; i++ {
		songIds = append(songIds, candidates[i].ID)
		titles = append(titles, fmt.Sprintf("%s — %s", candidates[i].Title, candidates[i].Artist))
	}

	// 构造可读理由
	reason := buildReason(profile, scene, mood, titles)
	return provider.ToolResult{
		Name: "recommend",
		Data: map[string]any{
			"songIds": songIds,
			"reason":  reason,
		},
	}, nil
}

func buildReason(profile *memory.UserPrefProfile, scene, mood string, titles []string) string {
	var b strings.Builder
	if scene != "" {
		b.WriteString(fmt.Sprintf("针对「%s」场景，", scene))
	} else {
		b.WriteString("根据你的偏好，")
	}
	if mood != "" {
		b.WriteString(fmt.Sprintf("希望带 %s 氛围，", mood))
	}
	if profile != nil && len(profile.TopArtists) > 0 {
		b.WriteString(fmt.Sprintf("你最常听 %s，", strings.Join(profile.TopArtists[:minInt(3, len(profile.TopArtists))], "、")))
	}
	if profile != nil && len(profile.ActiveHours) > 0 {
		b.WriteString(fmt.Sprintf("活跃时段集中在 %d 点前后，", profile.ActiveHours[0]))
	}
	b.WriteString("为你挑了：")
	b.WriteString(strings.Join(titles[:minInt(3, len(titles))], "、"))
	b.WriteString(" 等。")
	return b.String()
}

func minInt(a, b int) int {
	if a < b {
		return a
	}
	return b
}
