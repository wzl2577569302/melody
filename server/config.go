package main

import (
	"fmt"
	"os"
	"strconv"
	"strings"
)

// Config 是 config.yaml 解析后的结构。
type Config struct {
	Server    ServerConfig
	Provider  ProviderSection
	Providers map[string]ProviderInstanceConfig
	Tools     ToolsConfig
	Library   LibraryConfig
}

type ServerConfig struct {
	Addr  string
	Token string
}

type ProviderSection struct {
	Active             string
	Fallback           string
	RouteSimpleToLocal bool
}

type ProviderInstanceConfig struct {
	Type    string
	BaseURL string
	APIKey  string
	Model   string
	Stream  bool
}

type ToolsConfig struct {
	Enabled []string
}

type LibraryConfig struct {
	DBPath string
}

// LoadConfig 读取 config.yaml 并展开 ${ENV} 占位。
func LoadConfig(path string) (*Config, error) {
	data, err := os.ReadFile(path)
	if err != nil {
		return nil, fmt.Errorf("read config %q: %w", path, err)
	}
	root, err := parseYAML(data)
	if err != nil {
		return nil, fmt.Errorf("parse yaml: %w", err)
	}
	cfg := &Config{Providers: map[string]ProviderInstanceConfig{}}

	if server, ok := root["server"].(map[string]any); ok {
		cfg.Server.Addr = asString(server["addr"], ":8080")
		cfg.Server.Token = expandEnv(asString(server["token"], ""))
	}

	if provider, ok := root["provider"].(map[string]any); ok {
		cfg.Provider.Active = asString(provider["active"], "agnes")
		cfg.Provider.Fallback = asString(provider["fallback"], "")
		cfg.Provider.RouteSimpleToLocal = asBool(provider["route_simple_to_local"], false)
	}

	if providers, ok := root["providers"].(map[string]any); ok {
		for name, raw := range providers {
			pm, ok := raw.(map[string]any)
			if !ok {
				continue
			}
			pc := ProviderInstanceConfig{
				Type:    asString(pm["type"], ""),
				BaseURL: asString(pm["base_url"], ""),
				APIKey:  expandEnv(asString(pm["api_key"], "")),
				Model:   asString(pm["model"], ""),
				Stream:  asBool(pm["stream"], false),
			}
			cfg.Providers[name] = pc
		}
	}

	if tools, ok := root["tools"].(map[string]any); ok {
		if enabled, ok := tools["enabled"].([]any); ok {
			cfg.Tools.Enabled = make([]string, 0, len(enabled))
			for _, e := range enabled {
				if s, ok := e.(string); ok {
					cfg.Tools.Enabled = append(cfg.Tools.Enabled, s)
				}
			}
		}
	}

	if library, ok := root["library"].(map[string]any); ok {
		cfg.Library.DBPath = asString(library["db_path"], "./data/library.db")
	}

	if cfg.Server.Addr == "" {
		cfg.Server.Addr = ":8080"
	}
	if cfg.Library.DBPath == "" {
		cfg.Library.DBPath = "./data/library.db"
	}
	return cfg, nil
}

func asString(v any, def string) string {
	if v == nil {
		return def
	}
	if s, ok := v.(string); ok {
		return s
	}
	return fmt.Sprintf("%v", v)
}

func asBool(v any, def bool) bool {
	if v == nil {
		return def
	}
	switch x := v.(type) {
	case bool:
		return x
	case string:
		b, err := strconv.ParseBool(x)
		if err != nil {
			return def
		}
		return b
	}
	return def
}

// expandEnv 展开 ${VAR} 形式的环境变量占位。
// 不存在时返回空字符串（与 os.Expand 行为不同，但我们这里要的就是 ${VAR} 字面替换）。
func expandEnv(s string) string {
	var b strings.Builder
	i := 0
	for i < len(s) {
		if i+1 < len(s) && s[i] == '$' && s[i+1] == '{' {
			end := strings.IndexByte(s[i+2:], '}')
			if end < 0 {
				b.WriteByte(s[i])
				i++
				continue
			}
			name := s[i+2 : i+2+end]
			b.WriteString(os.Getenv(name))
			i = i + 2 + end + 1
			continue
		}
		b.WriteByte(s[i])
		i++
	}
	return b.String()
}

// ====== 最小 YAML 解析器（仅支持本 config.yaml 所需子集） ======
// 支持：嵌套 map（缩进）、key: value、key:（嵌套块）、流式序列 ["a","b"]、
// 块式序列 - item、双/单引号字符串、布尔、整数、注释 (#)。
// 不支持：锚点、别名、多行字符串、复杂标签等。

type yamlLine struct {
	indent int
	text   string
}

func parseYAML(data []byte) (map[string]any, error) {
	var lines []yamlLine
	for _, raw := range strings.Split(string(data), "\n") {
		// 去注释（引号外）
		raw = stripYAMLComment(raw)
		// 去行尾空白
		raw = strings.TrimRight(raw, " \t\r")
		if strings.TrimSpace(raw) == "" {
			continue
		}
		indent := 0
		for indent < len(raw) && raw[indent] == ' ' {
			indent++
		}
		// 不允许用 Tab 缩进
		if indent < len(raw) && raw[indent] == '\t' {
			return nil, fmt.Errorf("tab indentation not allowed: %q", raw)
		}
		lines = append(lines, yamlLine{indent: indent, text: raw[indent:]})
	}
	if len(lines) == 0 {
		return map[string]any{}, nil
	}
	p := &yamlParser{lines: lines, idx: 0}
	result, err := p.parseBlock(0)
	if err != nil {
		return nil, err
	}
	m, ok := result.(map[string]any)
	if !ok {
		return nil, fmt.Errorf("top-level yaml must be a mapping, got %T", result)
	}
	return m, nil
}

type yamlParser struct {
	lines []yamlLine
	idx   int
}

func (p *yamlParser) cur() (yamlLine, bool) {
	if p.idx >= len(p.lines) {
		return yamlLine{}, false
	}
	return p.lines[p.idx], true
}

// parseBlock 解析一个块，最小缩进为 minIndent。
// 返回 map[string]any / []any / string / bool / int。
func (p *yamlParser) parseBlock(minIndent int) (any, error) {
	line, ok := p.cur()
	if !ok || line.indent < minIndent {
		return map[string]any{}, nil
	}
	// 判断是 sequence 还是 mapping
	if strings.HasPrefix(line.text, "- ") || line.text == "-" {
		return p.parseSeq(line.indent)
	}
	return p.parseMap(line.indent)
}

func (p *yamlParser) parseMap(indent int) (map[string]any, error) {
	m := map[string]any{}
	for {
		line, ok := p.cur()
		if !ok || line.indent != indent {
			break
		}
		if strings.HasPrefix(line.text, "- ") || line.text == "-" {
			break
		}
		colon := findYAMLColon(line.text)
		if colon < 0 {
			return nil, fmt.Errorf("invalid mapping line: %q", line.text)
		}
		key := unquoteYAML(strings.TrimSpace(line.text[:colon]))
		rest := ""
		if colon+1 < len(line.text) {
			rest = strings.TrimSpace(line.text[colon+1:])
		}
		p.idx++
		if rest == "" {
			// 嵌套块
			child, err := p.parseChild(indent)
			if err != nil {
				return nil, err
			}
			m[key] = child
		} else {
			m[key] = parseScalarValue(rest)
		}
	}
	return m, nil
}

func (p *yamlParser) parseChild(parentIndent int) (any, error) {
	line, ok := p.cur()
	if !ok || line.indent <= parentIndent {
		return nil, nil
	}
	return p.parseBlock(line.indent)
}

func (p *yamlParser) parseSeq(indent int) ([]any, error) {
	var seq []any
	for {
		line, ok := p.cur()
		if !ok || line.indent != indent {
			break
		}
		if !strings.HasPrefix(line.text, "-") {
			break
		}
		rest := strings.TrimPrefix(line.text, "-")
		rest = strings.TrimLeft(rest, " ")
		// 计算 "- " 后内容的虚拟缩进
		contentIndent := indent + 2
		if rest == "" {
			p.idx++
			child, err := p.parseChild(indent)
			if err != nil {
				return nil, err
			}
			seq = append(seq, child)
			continue
		}
		// 若 rest 是 "key: value" 形式，视为单行映射项；否则视为标量
		if col := findYAMLColon(rest); col >= 0 && !looksLikeFlow(rest) {
			// 构造一条虚拟 line，将其当作嵌套 map 解析
			// 简化：把它当作 map 解析
			key := unquoteYAML(strings.TrimSpace(rest[:col]))
			val := ""
			if col+1 < len(rest) {
				val = strings.TrimSpace(rest[col+1:])
			}
			p.idx++
			if val == "" {
				child, err := p.parseChild(contentIndent - 1)
				if err != nil {
					return nil, err
				}
				seq = append(seq, map[string]any{key: child})
			} else {
				seq = append(seq, map[string]any{key: parseScalarValue(val)})
			}
			// 若后续有同缩进的更多 key，需归并到当前 map——为简化，本配置用不到
			continue
		}
		seq = append(seq, parseScalarValue(rest))
		p.idx++
	}
	return seq, nil
}

func parseScalarValue(s string) any {
	s = strings.TrimSpace(s)
	if len(s) >= 2 {
		if s[0] == '"' && s[len(s)-1] == '"' {
			return unquoteDouble(s)
		}
		if s[0] == '\'' && s[len(s)-1] == '\'' {
			return s[1 : len(s)-1]
		}
		if s[0] == '[' && s[len(s)-1] == ']' {
			return parseFlowSeq(s)
		}
		if s[0] == '{' && s[len(s)-1] == '}' {
			return parseFlowMap(s)
		}
	}
	if s == "true" || s == "True" || s == "TRUE" {
		return true
	}
	if s == "false" || s == "False" || s == "FALSE" {
		return false
	}
	if s == "null" || s == "Null" || s == "~" {
		return nil
	}
	if n, err := strconv.Atoi(s); err == nil {
		return n
	}
	if f, err := strconv.ParseFloat(s, 64); err == nil {
		return f
	}
	return s
}

func parseFlowSeq(s string) []any {
	inner := strings.TrimSpace(s[1 : len(s)-1])
	if inner == "" {
		return []any{}
	}
	var items []any
	var cur strings.Builder
	inSingle, inDouble := false, false
	for i := 0; i < len(inner); i++ {
		c := inner[i]
		switch {
		case c == '\'' && !inDouble:
			inSingle = !inSingle
			cur.WriteByte(c)
		case c == '"' && !inSingle:
			inDouble = !inDouble
			cur.WriteByte(c)
		case c == ',' && !inSingle && !inDouble:
			items = append(items, parseScalarValue(strings.TrimSpace(cur.String())))
			cur.Reset()
		default:
			cur.WriteByte(c)
		}
	}
	if cur.Len() > 0 {
		items = append(items, parseScalarValue(strings.TrimSpace(cur.String())))
	}
	return items
}

func parseFlowMap(s string) map[string]any {
	m := map[string]any{}
	inner := strings.TrimSpace(s[1 : len(s)-1])
	if inner == "" {
		return m
	}
	// 简化：不支持嵌套
	pairs := strings.Split(inner, ",")
	for _, p := range pairs {
		kv := strings.SplitN(p, ":", 2)
		if len(kv) == 2 {
			m[strings.TrimSpace(kv[0])] = parseScalarValue(strings.TrimSpace(kv[1]))
		}
	}
	return m
}

func looksLikeFlow(s string) bool {
	return len(s) > 0 && (s[0] == '[' || s[0] == '{' || s[0] == '"' || s[0] == '\'')
}

func stripYAMLComment(line string) string {
	inSingle, inDouble := false, false
	for i := 0; i < len(line); i++ {
		c := line[i]
		switch {
		case c == '\'' && !inDouble:
			inSingle = !inSingle
		case c == '"' && !inSingle:
			inDouble = !inDouble
		case c == '#' && !inSingle && !inDouble:
			if i == 0 || line[i-1] == ' ' || line[i-1] == '\t' {
				return line[:i]
			}
		}
	}
	return line
}

// findYAMLColon 找出第一个 ": " 或行尾 ":" 的冒号位置（不在引号内）。
func findYAMLColon(s string) int {
	inSingle, inDouble := false, false
	for i := 0; i < len(s); i++ {
		c := s[i]
		switch {
		case c == '\'' && !inDouble:
			inSingle = !inSingle
		case c == '"' && !inSingle:
			inDouble = !inDouble
		case c == ':' && !inSingle && !inDouble:
			if i == len(s)-1 || s[i+1] == ' ' || s[i+1] == '\t' {
				return i
			}
		}
	}
	return -1
}

func unquoteYAML(s string) string {
	if len(s) >= 2 {
		if s[0] == '"' && s[len(s)-1] == '"' {
			return unquoteDouble(s)
		}
		if s[0] == '\'' && s[len(s)-1] == '\'' {
			return s[1 : len(s)-1]
		}
	}
	return s
}

func unquoteDouble(s string) string {
	if len(s) < 2 || s[0] != '"' || s[len(s)-1] != '"' {
		return s
	}
	inner := s[1 : len(s)-1]
	inner = strings.ReplaceAll(inner, "\\\"", "\"")
	inner = strings.ReplaceAll(inner, "\\\\", "\\")
	inner = strings.ReplaceAll(inner, "\\n", "\n")
	inner = strings.ReplaceAll(inner, "\\t", "\t")
	return inner
}
