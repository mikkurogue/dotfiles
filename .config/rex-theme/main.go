// rex-theme keeps everything on the theme picked in Rex Rune (or Rexia).
//
// Rune doesn't tell the Rex server, or anyone else, when its theme changes:
// it only rewrites chrome_theme in ~/.config/rex-rune/workspace.json, and its
// theme colors are compiled into its binary. rex-theme reads both and
// publishes the result in one place:
//
//	~/.cache/rex-theme/current.json  the active theme (type Theme)
//	~/.cache/rex-theme/themes.json   every theme, in rex-theme.nvim's format
//	~/.config/rex-theme/hooks.d/*    executables run after each change, with
//	                                 REX_THEME_FILE=<current.json> and
//	                                 REX_THEME_BIN=<this binary>
//
// Build and install:
//
//	go build -C ~/.config/rex-theme -ldflags=-s -o ~/.local/bin/rex-theme .
package main

import (
	"bytes"
	"encoding/json"
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"sort"
	"time"
)

const usage = `usage: rex-theme [command]

  current         print the active theme as JSON (default)
  list            print every known theme
  sync [--force]  write ~/.cache/rex-theme, run hooks if the theme changed
  watch           sync now, then again whenever the theme changes
  waybar [--print]
                  write waybar's style-rex.css (and style.css if Rex is active)
`

var (
	home          = os.Getenv("HOME")
	cacheDir      = filepath.Join(envOr("XDG_CACHE_HOME", filepath.Join(home, ".cache")), "rex-theme")
	configDir     = filepath.Join(envOr("XDG_CONFIG_HOME", filepath.Join(home, ".config")), "rex-theme")
	currentFile   = filepath.Join(cacheDir, "current.json")
	themesFile    = filepath.Join(cacheDir, "themes.json")
	runeWorkspace = filepath.Join(home, ".config/rex-rune/workspace.json")
	runeInstall   = filepath.Join(home, ".local/share/rex-rune/install.json")
	rexiaSettings = filepath.Join(home, ".config/rexia/settings.toml")
	rexiaThemeDir = filepath.Join(home, ".config/rexia/themes")
	waybarDir     = filepath.Join(home, ".config/waybar")
)

func envOr(key, def string) string {
	if v := os.Getenv(key); v != "" {
		return v
	}
	return def
}

func warn(format string, args ...any) {
	fmt.Fprintf(os.Stderr, "rex-theme: "+format+"\n", args...)
}

func main() {
	args := os.Args[1:]
	cmd := "current"
	if len(args) > 0 {
		cmd, args = args[0], args[1:]
	}
	flag := func(name string) bool {
		for _, a := range args {
			if a == name {
				return true
			}
		}
		return false
	}

	var err error
	switch cmd {
	case "current":
		t, ok := current(allThemes())
		if !ok {
			err = errNoTheme
			break
		}
		var b []byte
		if b, err = encode(t); err == nil {
			_, err = os.Stdout.Write(b)
		}
	case "list":
		themes := allThemes()
		ids := make([]string, 0, len(themes))
		for id := range themes {
			ids = append(ids, id)
		}
		sort.Strings(ids)
		for _, id := range ids {
			fmt.Printf("%-22s %-5s %s\n", id, themes[id].Appearance, themes[id].Name)
		}
	case "sync":
		_, err = sync(flag("--force"), false)
	case "watch":
		watch(time.Second)
	case "waybar":
		err = waybar(flag("--print"))
	case "-h", "--help", "help":
		fmt.Print(usage)
	default:
		fmt.Fprint(os.Stderr, usage)
		os.Exit(2)
	}
	if err != nil {
		warn("%v", err)
		os.Exit(1)
	}
}

var errNoTheme = fmt.Errorf("no Rex Rune or Rexia theme found")

func allThemes() map[string]Theme {
	themes := runeThemes()
	for id, t := range rexiaThemes() { // a Rexia theme file wins over a built-in
		themes[id] = t
	}
	return themes
}

func mtime(path string) int64 {
	st, err := os.Stat(path)
	if err != nil {
		return 0
	}
	return st.ModTime().UnixNano()
}

// current is the theme of whichever client changed its settings last.
func current(themes map[string]Theme) (Theme, bool) {
	picks := []struct {
		mtime  int64
		client string
		id     string
	}{
		{mtime(runeWorkspace), "rex-rune", runeSelected()},
		{mtime(rexiaSettings), "rexia", rexiaSelected()},
	}
	sort.SliceStable(picks, func(i, j int) bool { return picks[i].mtime > picks[j].mtime })
	for _, p := range picks {
		if t, ok := themes[p.id]; ok && p.id != "" {
			t.Client = p.client
			return t, true
		}
	}
	return Theme{}, false
}

func encode(v any) ([]byte, error) {
	b, err := json.MarshalIndent(v, "", " ")
	return append(b, '\n'), err
}

// writeIfChanged replaces path atomically (watchers never see half a file)
// and reports whether its content changed.
func writeIfChanged(path string, data []byte) (bool, error) {
	if old, err := os.ReadFile(path); err == nil && bytes.Equal(old, data) {
		return false, nil
	}
	if err := os.MkdirAll(filepath.Dir(path), 0o755); err != nil {
		return false, err
	}
	tmp := fmt.Sprintf("%s.%d.tmp", path, os.Getpid())
	if err := os.WriteFile(tmp, data, 0o644); err != nil {
		return false, err
	}
	return true, os.Rename(tmp, path)
}

func writeJSON(path string, v any) error {
	b, err := encode(v)
	if err == nil {
		_, err = writeIfChanged(path, b)
	}
	return err
}

// sync writes themes.json and current.json and runs the hooks when the
// active theme changed (or force is set). It reports whether it did.
func sync(force, verbose bool) (bool, error) {
	themes := allThemes()
	nvim := map[string]any{}
	for id, t := range themes {
		nvim[id] = map[string]any{"name": t.Name, "appearance": t.Appearance, "tokens": t.Tokens}
	}
	if err := writeJSON(themesFile, nvim); err != nil {
		return false, err
	}

	t, ok := current(themes)
	if !ok {
		return false, errNoTheme
	}
	b, err := encode(t)
	if err != nil {
		return false, err
	}
	changed, err := writeIfChanged(currentFile, b)
	if err != nil || !(changed || force) {
		return false, err
	}
	if verbose {
		fmt.Printf("rex-theme: %s (%s)\n", t.ID, t.Client)
	}
	runHooks()
	return true, nil
}

func runHooks() {
	dir := filepath.Join(configDir, "hooks.d")
	entries, err := os.ReadDir(dir)
	if err != nil {
		return
	}
	self, _ := os.Executable()
	env := append(os.Environ(), "REX_THEME_FILE="+currentFile, "REX_THEME_BIN="+self)
	for _, e := range entries { // ReadDir returns them sorted by name
		p := filepath.Join(dir, e.Name())
		st, err := os.Stat(p)
		if err != nil || st.IsDir() || st.Mode()&0o111 == 0 {
			continue
		}
		cmd := exec.Command(p)
		cmd.Env, cmd.Stdout, cmd.Stderr = env, os.Stdout, os.Stderr
		if err := cmd.Run(); err != nil {
			warn("hook %s: %v", e.Name(), err)
		}
	}
}

// watch polls the files that name the theme; a stat a second costs nothing.
func watch(interval time.Duration) {
	files := []string{runeWorkspace, rexiaSettings, runeInstall, rexiaThemeDir}
	var seen []int64
	for {
		now := make([]int64, len(files))
		for i, f := range files {
			now[i] = mtime(f)
		}
		if !equal(now, seen) {
			seen = now
			if _, err := sync(false, true); err != nil {
				warn("%v", err) // keep watching: the file may be half-written
			}
		}
		time.Sleep(interval)
	}
}

func equal(a, b []int64) bool {
	if len(a) != len(b) {
		return false
	}
	for i := range a {
		if a[i] != b[i] {
			return false
		}
	}
	return true
}
