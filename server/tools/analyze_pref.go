package tools

import (
	"context"
	"encoding/json"
	"fmt"
	"time"

	"melody-server/memory"
	"melody-server/provider"
)

// AnalyzePrefTool 读行为日志派生 UserPrefProfile。
// 用于 system prompt 注入与 recommend 推荐。
type AnalyzePrefTool struct {
	store *memory.Store
}

func NewAnalyzePrefTool(store *memory.Store) *AnalyzePrefTool {
	return &AnalyzePrefTool{store: store}
}

func (t *AnalyzePrefTool) Spec() provider.ToolSpec {
	params := json.RawMessage(`{
  "type": "object",
  "properties": {},
  "additionalProperties": false
}`)
	return provider.ToolSpec{
		Name:        "analyze_pref",
		Description: "读取行为日志，派生用户偏好画像 UserPrefProfile（topArtists/topGenres/activeHours/moodVector）。无参数。",
		Parameters:  params,
	}
}

func (t *AnalyzePrefTool) Run(ctx context.Context, args map[string]any) (provider.ToolResult, error) {
	profile, err := t.store.AnalyzePrefs()
	if err != nil {
		return provider.ToolResult{}, fmt.Errorf("analyze_pref: %w", err)
	}
	if profile == nil {
		profile = &memory.UserPrefProfile{
			TopArtists:  []string{},
			TopGenres:   []string{},
			ActiveHours: []int{},
			MoodVector:  memory.MoodVector{},
			UpdatedAt:   time.Now().UnixMilli(),
		}
	}
	return provider.ToolResult{
		Name: "analyze_pref",
		Data: map[string]any{
			"topArtists":  profile.TopArtists,
			"topGenres":   profile.TopGenres,
			"activeHours": profile.ActiveHours,
			"moodVector": map[string]any{
				"energy":  profile.MoodVector.Energy,
				"valence": profile.MoodVector.Valence,
			},
			"updatedAt": profile.UpdatedAt,
		},
	}, nil
}
