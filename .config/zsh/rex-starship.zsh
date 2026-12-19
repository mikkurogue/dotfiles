# Color the starship prompt with the active Rex theme's interface colors.
# Writes a copy of starship.toml with its [palettes.rex] table filled in from
# Rex (macOS: Rex.app's preferences; Linux: rex-theme's current.json). It is
# rebuilt before a prompt only when the Rex theme, starship.toml or this file
# changed; otherwise this is just a few file-time
# checks. Run `rex-starship` to force a rebuild.

typeset -g _rex_starship_out=${XDG_CACHE_HOME:-$HOME/.cache}/starship/rex.toml
typeset -g _rex_starship_src=${${(%):-%x}:A}

# jq: array of themes + $id -> "name = \"#rrggbb\"" lines
typeset -g _rex_starship_jq='
def mix($a; $b; $t): [range(3) | $a[.] * $t + $b[.] * (1 - $t)];
def hexval: explode | map(if . > 96 then . - 87 elif . > 64 then . - 55 else . - 48 end) | .[0] * 16 + .[1];
# "#rrggbb", "r g b" or "rgb(r g b / a)" -> [r, g, b], blended over $base
def css($base):
  if startswith("#") then [.[1:3], .[3:5], .[5:7]] | map(hexval)
  else [scan("[0-9.]+") | tonumber] as $n
    | if ($n | length) > 3 then mix($n; $base; $n[3]) else $n end
  end;
# Imported theme color -> sRGB (Rex may store Display P3)
def srgb:
  (.colorSpace // "srgb") as $space | [.red, .green, .blue]
  | if $space == "srgb" then . else
      map(if . <= 0.04045 then . / 12.92 else pow((. + 0.055) / 1.055; 2.4) end)
      | [1.2249 * .[0] - 0.2247 * .[1],
         1.0419 * .[1] - 0.0420 * .[0],
         1.0979 * .[2] - 0.0786 * .[1] - 0.0197 * .[0]]
      | map([0, ([1, .] | min)] | max
          | if . <= 0.0031308 then . * 12.92 else 1.055 * pow(.; 1 / 2.4) - 0.055 end)
    end
  | map(. * 255);
def hex: "#" + (map([0, ([255, round] | min)] | max
  | [(. / 16 | floor), . % 16] | map("0123456789abcdef"[.:. + 1]) | add) | add);

first(.[] | select(.id == $id))
| if .cssVariables then
    .cssVariables as $v | ($v["--super-bg"] | css([0, 0, 0])) as $bg
    | {accent: "accent", fg: "text", muted: "text-secondary",
       danger: "danger", success: "success", warning: "warning"}
    | map_values($v["--super-" + .] | css($bg))
  else # imported themes only have terminal colors: derive the rest
    .palette | (.background | srgb) as $bg | (.foreground | srgb) as $fg
    | {accent: (if .cursor then .cursor | srgb else $fg end), fg: $fg, muted: mix($fg; $bg; 0.6),
       danger: (.ansi[1] | srgb), success: (.ansi[2] | srgb), warning: (.ansi[3] | srgb)}
  end
| to_entries[] | "\(.key) = \"\(.value | hex)\""'

# Linux (Rex Rune, Rexia): `rex-theme` (~/.config/rex-theme) keeps this file on
# the active theme, with the same interface tokens as Rex.app's themes.
typeset -g _rex_starship_theme=${XDG_CACHE_HOME:-$HOME/.cache}/rex-theme/current.json

# Print the active theme's palette lines
_rex_starship_colors() {
  emulate -L zsh
  if [[ $OSTYPE != darwin* ]]; then
    [[ -r $_rex_starship_theme ]] || return
    jq -r '.tokens | {accent, fg: .text, muted: ."text-secondary", danger, success, warning}
      | to_entries[] | "\(.key) = \"\(.value)\""' $_rex_starship_theme
    return
  fi
  local prefs=com.superlogical.rex mode id colors
  local -a files
  mode=$(defaults read $prefs Workspace.appearance 2>/dev/null)
  if [[ $mode != (dark|light) ]]; then   # Auto: follow macOS
    [[ $(defaults read -g AppleInterfaceStyle 2>/dev/null) == Dark ]] && mode=dark || mode=light
  fi
  id=$(defaults read $prefs Workspace.${mode}ThemeID 2>/dev/null) || return

  files=({,$HOME}/Applications/Rex*.app/Contents/Resources/SuperUI_SuperDesignTokens.bundle/Contents/Resources/themes.json(N))
  (( $#files )) && colors=$(/usr/bin/jq -r --arg id "$id" "$_rex_starship_jq" $files[1])
  [[ -n $colors ]] || colors=$(
    defaults export $prefs - | plutil -extract 'Workspace\.customThemes' raw -o - - |
      base64 -D | /usr/bin/jq -r --arg id "$id" "$_rex_starship_jq"
  )
  [[ -n $colors ]] && print -r -- "$colors"
}

rex-starship() {
  local base=$HOME/.config/starship.toml tmp=$_rex_starship_out.$$ colors ret=0
  colors=$(_rex_starship_colors) || {
    print -u2 "rex-starship: can't read Rex's theme; using fallback colors"
    ret=1
  }
  [[ -d ${_rex_starship_out:h} ]] || mkdir -p ${_rex_starship_out:h}
  REX_COLORS=$colors /usr/bin/awk '
    /^\[/ { skip = 0 }
    !skip { print }
    $0 == "[palettes.rex]" && ENVIRON["REX_COLORS"] != "" { print ENVIRON["REX_COLORS"]; skip = 1 }
  ' $base >| $tmp && /bin/mv -f $tmp $_rex_starship_out || return
  return ret
}

_rex_starship_precmd() {
  local f
  for f in \
    $HOME/Library/Preferences/com.superlogical.rex.plist \
    $HOME/Library/Preferences/.GlobalPreferences.plist \
    $_rex_starship_theme \
    $HOME/.config/starship.toml \
    $_rex_starship_src
  do
    if [[ ! -e $_rex_starship_out || $f -nt $_rex_starship_out ]]; then
      rex-starship 2>/dev/null
      break
    fi
  done
  [[ -e $_rex_starship_out ]] && export STARSHIP_CONFIG=$_rex_starship_out
}

autoload -Uz add-zsh-hook
add-zsh-hook precmd _rex_starship_precmd
