package provider

// Agnes 是默认 active provider，本质是 OpenAI 兼容实现。
// base_url: https://api.agnes-ai.cn/v1，model: agnes-2.0-flash。
//
// 通过 NewAgnes 构造时把 name 固定为 "agnes"，其它配置从 config.yaml 注入。
type Agnes = OpenAICompat

// NewAgnes 构造一个 Agnes provider 实例。
// apiKey 由 config.go 从 ${AGNES_API_KEY} 环境变量展开得到，绝不写死。
func NewAgnes(baseURL, apiKey, model string, stream bool) *Agnes {
	return NewOpenAICompat("agnes", baseURL, apiKey, model, stream)
}
