package main

import (
	"bufio"
	"encoding/json"
	"fmt"
	"os"
	"path/filepath"
	"sort"
	"strconv"
	"strings"
)

// ── Rex Rune ────────────────────────────────────────────────────────────
//
// Rune keeps the selected theme in workspace.json (chrome_theme) and compiles
// its themes into the binary. Each record there is "<id><Name>", zero padding
// to a 4-byte boundary, then 21 colors, each a little-endian 0x00RRGGBB word
// (bytes B G R 0): fg, accent, bg, selection, cursor, then the 16 terminal
// colors in ANSI order.

// decoderVersion is part of the cache key: bump it when decodeRune changes.
const decoderVersion = 8

func runeBinary() (path, key string) {
	var info struct {
		Path    string `json:"path"`
		Version string `json:"version"`
		SHA256  string `json:"sha256"`
	}
	if b, err := os.ReadFile(runeInstall); err == nil && json.Unmarshal(b, &info) == nil && info.Path != "" {
		id := info.SHA256
		if id == "" {
			id = info.Version
		}
		return info.Path, fmt.Sprintf("%d:%s", decoderVersion, id)
	}
	for _, dir := range filepath.SplitList(os.Getenv("PATH")) {
		p := filepath.Join(dir, "rex-rune")
		if st, err := os.Stat(p); err == nil && !st.IsDir() {
			return p, fmt.Sprintf("%d:%d-%d", decoderVersion, st.Size(), st.ModTime().UnixNano())
		}
	}
	return "", ""
}

func isLower(c byte) bool { return c >= 'a' && c <= 'z' || c >= '0' && c <= '9' }
func isUpper(c byte) bool { return c >= 'A' && c <= 'Z' }
func isNameByte(c byte) bool {
	return isUpper(c) || isLower(c) || c == ' '
}

// slug turns "Silver Point Dark" into "silver-point-dark".
func slug(name string) string {
	var b strings.Builder
	dash := false
	for _, r := range strings.ToLower(name) {
		if r >= 'a' && r <= 'z' || r >= '0' && r <= '9' {
			if dash && b.Len() > 0 {
				b.WriteByte('-')
			}
			b.WriteRune(r)
			dash = false
		} else {
			dash = true
		}
	}
	return b.String()
}

const maxNameLen = 40

func decodeRune(data []byte) map[string]Theme {
	themes := map[string]Theme{}
	for i := 1; i < len(data); i++ {
		// A record name starts with an uppercase letter right after its id.
		if !isUpper(data[i]) || !isLower(data[i-1]) {
			continue
		}
		// Theme names are short; the cap keeps long runs of text linear.
		end, limit := i+1, min(len(data), i+maxNameLen)
		for end < limit && isNameByte(data[end]) {
			end++
		}
		// The name may run into color bytes that happen to be letters:
		// try the longest name whose slug is the id in front of it.
		for k := end; k > i; k-- {
			if data[k-1] == ' ' {
				continue
			}
			if k-i < 2 { // single letters are noise
				break
			}
			name := string(data[i:k])
			id := slug(name)
			if id == "" || i < len(id) || string(data[i-len(id):i]) != id {
				continue
			}
			// Interface themes follow the previous record's last color (or
			// padding); Rune's terminal-theme table puts a snake_case id
			// ("gruvbox_dark") in front instead, and uses another layout.
			if j := i - len(id) - 1; j >= 0 && (isLower(data[j]) || isUpper(data[j]) || data[j] == '_') {
				break
			}
			if _, seen := themes[id]; seen {
				break
			}
			if t, ok := runeRecord(data, k, id, name); ok {
				themes[id] = t
				break
			}
		}
	}
	return themes
}

func runeRecord(data []byte, nameEnd int, id, name string) (Theme, bool) {
	start := nameEnd + (4-nameEnd%4)%4
	if start+84 > len(data) {
		return Theme{}, false
	}
	for _, b := range data[nameEnd:start] { // padding is zero
		if b != 0 {
			return Theme{}, false
		}
	}
	cols := make([]string, 21)
	for n := range cols {
		w := data[start+4*n : start+4*n+4]
		if w[3] != 0 {
			return Theme{}, false
		}
		cols[n] = rgb{float64(w[2]), float64(w[1]), float64(w[0])}.hex()
	}
	c := Colors{Fg: cols[0], Accent: cols[1], Bg: cols[2], Selection: cols[3], Cursor: cols[4]}
	if cols[3] == cols[0] && cols[2] != cols[4] {
		// The Merino themes use another order: fg, accent, selection, fg, bg.
		c.Selection, c.Bg, c.Cursor = cols[2], cols[4], cols[0]
	}
	return newTheme(id, name, c, cols[5:]), true
}

func runeThemes() map[string]Theme {
	path, key := runeBinary()
	if path == "" {
		return map[string]Theme{}
	}
	cachePath := filepath.Join(cacheDir, "rune-themes.json")
	var cached struct {
		Key    string           `json:"key"`
		Themes map[string]Theme `json:"themes"`
	}
	if b, err := os.ReadFile(cachePath); err == nil && json.Unmarshal(b, &cached) == nil && cached.Key == key {
		return cached.Themes
	}
	data, err := os.ReadFile(path)
	if err != nil {
		warn("can't read %s: %v", path, err)
		return map[string]Theme{}
	}
	cached.Key, cached.Themes = key, decodeRune(data)
	if err := writeJSON(cachePath, cached); err != nil {
		warn("%v", err)
	}
	return cached.Themes
}

func runeSelected() string {
	var ws struct {
		ChromeTheme string `json:"chrome_theme"`
	}
	if b, err := os.ReadFile(runeWorkspace); err == nil {
		_ = json.Unmarshal(b, &ws)
	}
	return ws.ChromeTheme
}

// ── Rexia ───────────────────────────────────────────────────────────────
//
// Rexia names its theme in settings.toml ([themes] interface / terminal) and
// keeps custom themes as Ghostty-format files in ~/.config/rexia/themes.

func ghosttyTheme(path, id string) (Theme, bool) {
	f, err := os.Open(path)
	if err != nil {
		return Theme{}, false
	}
	defer f.Close()
	ansi := make([]string, 16)
	kv := map[string]string{}
	sc := bufio.NewScanner(f)
	for sc.Scan() {
		k, v, _ := strings.Cut(sc.Text(), "=")
		k, v = strings.TrimSpace(k), strings.TrimSpace(v)
		if k == "palette" {
			idx, col, _ := strings.Cut(v, "=")
			if n, err := strconv.Atoi(strings.TrimSpace(idx)); err == nil && n >= 0 && n < 16 {
				ansi[n] = normalize(col)
			}
		} else if v != "" {
			kv[k] = v
		}
	}
	for _, a := range ansi {
		if a == "" {
			return Theme{}, false
		}
	}
	if kv["background"] == "" || kv["foreground"] == "" {
		return Theme{}, false
	}
	c := Colors{Fg: normalize(kv["foreground"]), Bg: normalize(kv["background"]), Accent: ansi[4]}
	c.Selection = mix(c.Fg, c.Bg, 0.2)
	if s := kv["selection-background"]; s != "" {
		c.Selection = normalize(s)
	}
	c.Cursor = c.Fg
	if s := kv["cursor-color"]; s != "" {
		c.Cursor = normalize(s)
	}
	return newTheme(id, titleCase(id), c, ansi), true
}

// titleCase turns "onedark_custom" into "Onedark Custom".
func titleCase(id string) string {
	words := strings.FieldsFunc(id, func(r rune) bool { return r == '_' || r == '-' || r == ' ' })
	for i, w := range words {
		words[i] = strings.ToUpper(w[:1]) + strings.ToLower(w[1:])
	}
	return strings.Join(words, " ")
}

func rexiaThemes() map[string]Theme {
	themes := map[string]Theme{}
	entries, _ := os.ReadDir(rexiaThemeDir)
	sort.Slice(entries, func(i, j int) bool { return entries[i].Name() < entries[j].Name() })
	for _, e := range entries {
		if t, ok := ghosttyTheme(filepath.Join(rexiaThemeDir, e.Name()), e.Name()); ok {
			themes[e.Name()] = t
		}
	}
	return themes
}

// rexiaSelected reads [themes] interface (or terminal) from settings.toml.
func rexiaSelected() string {
	f, err := os.Open(rexiaSettings)
	if err != nil {
		return ""
	}
	defer f.Close()
	section, values := "", map[string]string{}
	sc := bufio.NewScanner(f)
	for sc.Scan() {
		line := strings.TrimSpace(sc.Text())
		if strings.HasPrefix(line, "[") {
			section = strings.Trim(line, "[] ")
			continue
		}
		if section != "themes" {
			continue
		}
		k, v, ok := strings.Cut(line, "=")
		if ok {
			values[strings.TrimSpace(k)] = strings.Trim(strings.TrimSpace(v), `"`)
		}
	}
	if values["interface"] != "" {
		return values["interface"]
	}
	return values["terminal"]
}
