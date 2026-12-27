# ~/.config/zsh/path.zsh: PATH entries for interactive shells.
# Sourced by ~/.zshrc and re-sourced automatically before a prompt whenever
# this file changes, so open shells pick up edits on their next prompt.
# One directory per line; no `:$PATH`. Missing dirs are dropped.

typeset -gU path PKG_CONFIG_PATH  # dedupe, like fish_add_path (-g: sourced from a function)

path=(
  $HOME/.nix-profile/bin
  /nix/var/nix/profiles/default/bin
  $HOME/.cargo/bin
  $HOME/.zerobrew/bin
  /opt/zerobrew/prefix/bin
  /opt/zerobrew/bin
  $path
  /usr/local/go/bin
  /Applications/Docker.app/Contents/Resources/bin
  $HOME/.blood/bin
  $HOME/.forge/bin
)
path=(${^path}(N-/))               # drop dirs that don't exist
