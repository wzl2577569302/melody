// Command melody-server 启动音乐软件 MVP 的 Go agent 后端。
//
// 启动流程：
//  1. LoadConfig（解析 config.yaml + 展开 ${ENV} 占位）
//  2. 打开 memory store（SQLite）
//  3. 按 config.providers 实例化并 Register 各 provider；SetActive(provider.active)
//  4. 实例化并 Register 四个工具；按 config.tools.enabled 启用
//  5. 组装 Agent + HTTPServer，监听 server.addr
//
// 改 config.yaml 的 provider.active 重启即生效，不改代码（双注册表铁律）。
package main

import (
	"context"
	"fmt"
	"log"
	"net/http"
	"os"
	"os/signal"
	"syscall"
	"time"

	"melody-server/memory"
	"melody-server/provider"
	"melody-server/server"
	"melody-server/tools"
)

func main() {
	if err := run(); err != nil {
		log.Fatalf("melody-server: %v", err)
	}
}

func run() error {
	// 1. 加载配置
	configPath := "config.yaml"
	if p := os.Getenv("CONFIG_PATH"); p != "" {
		configPath = p
	}
	cfg, err := LoadConfig(configPath)
	if err != nil {
		return fmt.Errorf("load config: %w", err)
	}
	log.Printf("[config] loaded %q; active provider=%q; tools.enabled=%v", configPath, cfg.Provider.Active, cfg.Tools.Enabled)

	// 2. 打开 SQLite
	store, err := memory.Open(cfg.Library.DBPath)
	if err != nil {
		return fmt.Errorf("open memory: %w", err)
	}
	defer store.Close()
	log.Printf("[memory] opened %q", cfg.Library.DBPath)

	// 3. 双注册表之一：Provider 注册表
	providerRegistry := provider.NewProviderRegistry()
	for name, pc := range cfg.Providers {
		p, err := buildProvider(name, pc)
		if err != nil {
			log.Printf("[provider] WARN: skip %q: %v", name, err)
			continue
		}
		providerRegistry.Register(p)
		log.Printf("[provider] registered %q (type=%s, model=%s)", name, pc.Type, pc.Model)
	}
	if cfg.Provider.Fallback != "" {
		providerRegistry.SetFallback(cfg.Provider.Fallback)
	}
	providerRegistry.SetActive(cfg.Provider.Active)
	if _, err := providerRegistry.Active(); err != nil {
		log.Printf("[provider] WARN: active provider unavailable: %v", err)
	} else {
		log.Printf("[provider] active=%q", providerRegistry.ActiveName())
	}

	// 4. 双注册表之二：Tool 注册表
	toolRegistry := tools.NewToolRegistry()
	toolRegistry.Register(tools.NewQueryLibraryTool(store))
	toolRegistry.Register(tools.NewCreatePlaylistTool(store))
	toolRegistry.Register(tools.NewRecommendTool(store))
	toolRegistry.Register(tools.NewAnalyzePrefTool(store))
	for _, name := range cfg.Tools.Enabled {
		toolRegistry.Enable(name)
		log.Printf("[tool] enabled %q", name)
	}

	// 5. 组装 Agent + HTTPServer
	agent := server.NewAgent(store, providerRegistry, toolRegistry)
	httpServer := server.NewHTTPServer(cfg.Server.Token, store, agent, providerRegistry)

	mux := http.NewServeMux()
	mux.Handle("/", httpServer.Routes())

	httpSrv := &http.Server{
		Addr:              cfg.Server.Addr,
		Handler:           mux,
		ReadHeaderTimeout: 10 * time.Second,
	}

	// 6. 启动 + 优雅退出
	go func() {
		log.Printf("[http] listening on %s", cfg.Server.Addr)
		if err := httpSrv.ListenAndServe(); err != nil && err != http.ErrServerClosed {
			log.Fatalf("[http] listen error: %v", err)
		}
	}()

	stop := make(chan os.Signal, 1)
	signal.Notify(stop, os.Interrupt, syscall.SIGTERM)
	<-stop
	log.Printf("[shutdown] signal received, draining...")
	ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()
	if err := httpSrv.Shutdown(ctx); err != nil {
		log.Printf("[shutdown] http shutdown: %v", err)
	}
	log.Printf("[shutdown] done")
	return nil
}

// buildProvider 按 config.providers[name].type 实例化一个 provider。
// 新增 provider 只需在此 switch 增加一个 case，不改其它代码。
func buildProvider(name string, pc ProviderInstanceConfig) (provider.ModelProvider, error) {
	switch pc.Type {
	case "openai_compat":
		// agnes 与 openai_compat 同为 OpenAI 兼容实现，统一构造
		return provider.NewOpenAICompat(name, pc.BaseURL, pc.APIKey, pc.Model, pc.Stream), nil
	case "ollama":
		return provider.NewOllama(pc.BaseURL, pc.Model, pc.Stream), nil
	default:
		return nil, fmt.Errorf("unknown provider type %q for %q", pc.Type, name)
	}
}
