package main

import (
	"fmt"
	"math"
	"strconv"
	"strings"
)

// Colors are the interface colors of a theme, as "#rrggbb".
type Colors struct {
	Fg        string `json:"fg"`
	Accent    string `json:"accent"`
	Bg        string `json:"bg"`
	Selection string `json:"selection"`
	Cursor    string `json:"cursor"`
}

// Theme is one entry of current.json.
type Theme struct {
	ID         string            `json:"id"`
	Name       string            `json:"name"`
	Appearance string            `json:"appearance"` // "dark" or "light"
	Colors     Colors            `json:"colors"`
	Ansi       []string          `json:"ansi"`   // the 16 terminal colors
	Tokens     map[string]string `json:"tokens"` // rex-theme.nvim's interface tokens
	Client     string            `json:"client,omitempty"`
}

type rgb [3]float64

func unhex(h string) rgb {
	h = strings.TrimPrefix(strings.TrimSpace(h), "#")
	var c rgb
	for i := range c {
		if len(h) >= 2*i+2 {
			v, _ := strconv.ParseUint(h[2*i:2*i+2], 16, 8)
			c[i] = float64(v)
		}
	}
	return c
}

func (c rgb) hex() string {
	var b [3]int
	for i, v := range c {
		b[i] = int(math.Max(0, math.Min(255, math.RoundToEven(v))))
	}
	return fmt.Sprintf("#%02x%02x%02x", b[0], b[1], b[2])
}

// normalize turns any "#RRGGBB" / "rrggbb" into lowercase "#rrggbb".
func normalize(h string) string { return unhex(h).hex() }

// mix is t of color a over color b.
func mix(a, b string, t float64) string {
	ca, cb := unhex(a), unhex(b)
	var out rgb
	for i := range out {
		out[i] = ca[i]*t + cb[i]*(1-t)
	}
	return out.hex()
}

func luminance(h string) float64 {
	c := unhex(h)
	return (0.2126*c[0] + 0.7152*c[1] + 0.0722*c[2]) / 255
}

func contrast(a, b string) float64 {
	la, lb := luminance(a), luminance(b)
	if lb > la {
		la, lb = lb, la
	}
	return (la + 0.05) / (lb + 0.05)
}

// tokens derives the interface tokens rex-theme.nvim reads, the way its
// rex.lua does for imported themes, but with the theme's own accent and
// selection.
func tokens(c Colors, ansi []string) map[string]string {
	bg, fg, acc := c.Bg, c.Fg, c.Accent
	tk := map[string]string{
		"bg": bg, "term-bg": bg, "pane": bg, "text": fg,
		"tt-fg": fg, "tt-cursor": c.Cursor, "tt-selection": c.Selection,
		"sidebar": mix(fg, bg, 0.04), "raised": mix(fg, bg, 0.08),
		"border": mix(fg, bg, 0.15), "border-strong": mix(fg, bg, 0.25),
		"hover": mix(fg, bg, 0.05), "selected": mix(fg, bg, 0.08),
		"text-secondary": mix(fg, bg, 0.6), "text-tertiary": mix(fg, bg, 0.45),
		"accent": acc, "accent-solid": acc, "accent-on-solid": bg,
		"accent-container": mix(acc, bg, 0.18), "accent-dim": mix(acc, bg, 0.23),
	}
	for i, col := range ansi {
		tk[fmt.Sprintf("tt-%d", i)] = col
	}
	for i, name := range []string{"danger", "success", "warning", "info"} {
		tk[name] = ansi[i+1]
		tk[name+"-container"] = mix(ansi[i+1], bg, 0.15)
	}
	return tk
}

func newTheme(id, name string, c Colors, ansi []string) Theme {
	if contrast(c.Selection, c.Fg) < 1.5 { // selected text must stay readable
		c.Selection = mix(c.Fg, c.Bg, 0.2)
	}
	if contrast(c.Cursor, c.Bg) < 1.5 { // and the cursor visible
		c.Cursor = c.Fg
	}
	appearance := "dark"
	if luminance(c.Bg) > 0.5 {
		appearance = "light"
	}
	return Theme{ID: id, Name: name, Appearance: appearance, Colors: c, Ansi: ansi, Tokens: tokens(c, ansi)}
}
