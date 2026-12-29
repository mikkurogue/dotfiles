# ~/.zshrc: interactive shell config (migrated from fish)
# Env/PATH basics (nix, uv, vite+) live in ~/.zshenv.

# ── PATH ──────────────────────────────────────────────────────────────
# Entries live in ~/.config/zsh/path.zsh. Open shells re-source it before the
# next prompt whenever it changes, so no need to `source ~/.zshrc`.
_path_file=$HOME/.config/zsh/path.zsh
_path_mtime=0
_reload_path() {
  zmodload -F zsh/stat b:zstat
  local m
  m=$(zstat +mtime $_path_file 2>/dev/null) || return 0
  if (( m != _path_mtime )); then
    _path_mtime=$m
    source $_path_file
  fi
}
_reload_path
autoload -Uz add-zsh-hook
add-zsh-hook precmd _reload_path

export NX_TUI=false

# Home-manager session vars (EDITOR=nvim, npm prefix, terminfo)
[[ -r $HOME/.nix-profile/etc/profile.d/hm-session-vars.sh ]] &&
  source $HOME/.nix-profile/etc/profile.d/hm-session-vars.sh

# ── Options ───────────────────────────────────────────────────────────
HISTFILE=$HOME/.zsh_history
HISTSIZE=50000
SAVEHIST=50000
setopt share_history hist_ignore_all_dups hist_ignore_space hist_reduce_blanks
setopt interactive_comments no_beep

# ── zinit ─────────────────────────────────────────────────────────────
ZINIT_HOME="${XDG_DATA_HOME:-$HOME/.local/share}/zinit/zinit.git"
[[ -d $ZINIT_HOME ]] || git clone --depth=1 https://github.com/zdharma-continuum/zinit.git "$ZINIT_HOME"
source "$ZINIT_HOME/zinit.zsh"

zinit ice blockf
zinit light zsh-users/zsh-completions

autoload -Uz compinit && compinit
zinit cdreplay -q

zinit light Aloxaf/fzf-tab   # must load after compinit, before widget-wrapping plugins

# Fish-style autosuggestions + highlighting, deferred until after the prompt
zinit wait lucid for \
  atload'_zsh_autosuggest_start' zsh-users/zsh-autosuggestions \
  zdharma-continuum/fast-syntax-highlighting

# ── Completion (fish-like: case-insensitive, colored) ─────────────────
zstyle ':completion:*' matcher-list 'm:{a-zA-Z}={A-Za-z}' 'r:|=*' 'l:|=* r:|=*'
zstyle ':completion:*' list-colors ${(s.:.)LS_COLORS}
zstyle ':completion:*' menu no
zstyle ':fzf-tab:complete:cd:*' fzf-preview 'eza -1 --icons --color=always $realpath'

# ── Tool init (cached) ────────────────────────────────────────────────
# Runs `<cmd...>` once and sources the saved output on later starts.
# Regenerates when the binary changes (new path, e.g. nix upgrade, or newer mtime).
_evalcache() {
  local bin=${commands[$1]:A} cache=${XDG_CACHE_HOME:-$HOME/.cache}/zsh/evalcache/${(j:_:)@}.zsh first
  [[ -n $bin ]] || return
  [[ -s $cache ]] && read -r first < $cache
  if [[ $first != "# $bin" || $bin -nt $cache ]]; then
    mkdir -p ${cache:h}
    { print -r -- "# $bin"; "$@" } >| $cache
  fi
  source $cache
}

# OS icon for starship, computed without spawning anything (see starship.toml)
() {
  [[ -n $STARSHIP_OS_ICON ]] && return
  local id
  case $OSTYPE in
    darwin*) id=macos ;;
    linux*)  [[ -r /etc/os-release ]] && id=${${${(M)${(f)"$(</etc/os-release)"}:#ID=*}#ID=}//\"/} ;;
  esac
  case $id in
    macos)          STARSHIP_OS_ICON=$'\U000F0035' ;;
    arch|artix)     STARSHIP_OS_ICON=$'\U000F08C7' ;;
    cachyos)        STARSHIP_OS_ICON=$'' ;;
    ubuntu)         STARSHIP_OS_ICON=$'\U000F0548' ;;
    debian)         STARSHIP_OS_ICON=$'\U000F08DA' ;;
    fedora)         STARSHIP_OS_ICON=$'\U000F08DB' ;;
    linuxmint)      STARSHIP_OS_ICON=$'\U000F08ED' ;;
    manjaro)        STARSHIP_OS_ICON=$'' ;;
    gentoo)         STARSHIP_OS_ICON=$'\U000F08E8' ;;
    alpine)         STARSHIP_OS_ICON=$'' ;;
    *)              STARSHIP_OS_ICON=$'\U000F033D' ;;
  esac
  export STARSHIP_OS_ICON
}

# Sourced before mise: safe-chain cd's in a subshell, which would fire mise's chpwd hook
[[ -r $HOME/.safe-chain/scripts/init-posix.sh ]] && source $HOME/.safe-chain/scripts/init-posix.sh
[[ -r $HOME/.config/laravel-cli/env.sh ]]        && source $HOME/.config/laravel-cli/env.sh

_evalcache mise activate zsh
_evalcache starship init zsh --print-full-init
[[ -n $REX_BLOCK ]] && source $HOME/.config/zsh/rex-starship.zsh
_evalcache zoxide init zsh

# vp completions (~/.zshenv already put vp on PATH, but ran before compdef existed)
(( $+commands[vp] )) && VP_COMPLETE=zsh _evalcache vp
[[ -r $HOME/.opam/opam-init/init.zsh ]]          && source $HOME/.opam/opam-init/init.zsh >/dev/null 2>&1
[[ -r $HOME/.ghcup/env ]]                        && source $HOME/.ghcup/env

# ── Aliases ───────────────────────────────────────────────────────────
alias ..='cd ..'
alias ...='cd ../..'
alias ....='cd ../../..'

alias ls='eza -l --no-permissions --icons --color=always --sort=created --group-directories-first'
alias cat='bat --paging=never'
alias ff='fd'
alias c='clear'
alias x='exit'
alias vim='nvim'
alias grep='rg --color=always'
alias fucking='sudo'
alias fuck='sudo $(fc -ln -1)'
alias git-purge="git fetch -p && git branch --merged | grep -v '*' | grep -v 'master' | xargs git branch -d"

# ── Functions ─────────────────────────────────────────────────────────
# cd with zoxide fallback and a path echo on change
cd() {
  local old=$PWD
  [[ $1 == -- ]] && shift
  if (( $# == 0 )); then
    builtin cd ~ || return
  elif [[ -d $1 ]]; then
    builtin cd "$1" || return
  else
    z "$@" || { print -P "%F{red}Error: Directory not found%f"; return 1; }
  fi
  [[ $old != $PWD ]] && { printf '\U000F17A9 '; print -P "%F{cyan}%~%f"; }
}

h() { fc -ln 1 | fzf; }

[[ -r $HOME/.config/zsh/cluster.zsh ]] && (( $+commands[systemctl] )) && source $HOME/.config/zsh/cluster.zsh

# ── Key bindings (fish equivalents) ───────────────────────────────────
bindkey -e

# Up/Down: prefix history search, like fish
autoload -Uz up-line-or-beginning-search down-line-or-beginning-search
zle -N up-line-or-beginning-search
zle -N down-line-or-beginning-search
bindkey '^[[A' up-line-or-beginning-search   '^[OA' up-line-or-beginning-search
bindkey '^[[B' down-line-or-beginning-search '^[OB' down-line-or-beginning-search

# Ctrl-R: fzf history → command line
fzf-history-widget() {
  local sel
  sel=$(fc -rln 1 | awk '!seen[$0]++' | fzf --scheme=history --query="$LBUFFER") && BUFFER=$sel && CURSOR=$#BUFFER
  zle reset-prompt
}
zle -N fzf-history-widget
bindkey '^R' fzf-history-widget

# Ctrl-T: fzf file → nvim
fzf-file-widget() {
  local f
  f=$(fd --type f | fzf) && { zle push-line; BUFFER="nvim ${(q)f}"; zle accept-line; }
  zle reset-prompt
}
zle -N fzf-file-widget
bindkey '^T' fzf-file-widget

# Alt-C: fzf dir → cd
fzf-cd-widget() {
  local d
  d=$(fd --type d | fzf) && { zle push-line; BUFFER="cd ${(q)d}"; zle accept-line; }
  zle reset-prompt
}
zle -N fzf-cd-widget
bindkey '^[c' fzf-cd-widget
[[ $OSTYPE != linux* || -S $SSH_AUTH_SOCK ]] || export SSH_AUTH_SOCK="$XDG_RUNTIME_DIR/ssh-agent.socket"
