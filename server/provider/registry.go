package provider

import "fmt"

// ProviderRegistry 管理 provider 的注册与切换。
// 改 config.yaml 的 provider.active 重启即生效，不改代码。
type ProviderRegistry struct {
	providers map[string]ModelProvider
	active    string
	fallback  string
}

func NewProviderRegistry() *ProviderRegistry {
	return &ProviderRegistry{providers: map[string]ModelProvider{}}
}

// Register 注册一个 provider。同名会覆盖。
func (r *ProviderRegistry) Register(p ModelProvider) {
	r.providers[p.Name()] = p
}

// SetActive 设定当前 active provider。
func (r *ProviderRegistry) SetActive(name string) {
	r.active = name
}

// SetFallback 设定 fallback provider（MVP 默认不启用路由）。
func (r *ProviderRegistry) SetFallback(name string) {
	r.fallback = name
}

// Active 返回当前 active provider。
func (r *ProviderRegistry) Active() (ModelProvider, error) {
	if r.active == "" {
		return nil, fmt.Errorf("no active provider set")
	}
	p, ok := r.providers[r.active]
	if !ok {
		return nil, fmt.Errorf("active provider %q not registered", r.active)
	}
	return p, nil
}

// Fallback 返回 fallback provider（若配置且已注册）。
func (r *ProviderRegistry) Fallback() (ModelProvider, error) {
	if r.fallback == "" {
		return nil, fmt.Errorf("no fallback provider set")
	}
	p, ok := r.providers[r.fallback]
	if !ok {
		return nil, fmt.Errorf("fallback provider %q not registered", r.fallback)
	}
	return p, nil
}

// Names 返回所有已注册 provider 的名字。
func (r *ProviderRegistry) Names() []string {
	names := make([]string, 0, len(r.providers))
	for n := range r.providers {
		names = append(names, n)
	}
	return names
}

// Get 返回指定名字的 provider。
func (r *ProviderRegistry) Get(name string) (ModelProvider, bool) {
	p, ok := r.providers[name]
	return p, ok
}

// ActiveName 返回当前 active 名字。
func (r *ProviderRegistry) ActiveName() string {
	return r.active
}
