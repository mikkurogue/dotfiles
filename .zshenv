# ~/.zshenv: sourced by every zsh (interactive or not). Keep it to env/PATH only.

# Nix
[[ -r /nix/var/nix/profiles/default/etc/profile.d/nix-daemon.sh ]] &&
  source /nix/var/nix/profiles/default/etc/profile.d/nix-daemon.sh

# uv & friends (~/.local/bin)
[[ -r $HOME/.local/bin/env ]] && source $HOME/.local/bin/env

# Vite+ (node, npm, vp)
[[ -r $HOME/.vite-plus/env ]] && source $HOME/.vite-plus/env

# Radicle
[[ -d $HOME/.radicle/bin ]] && export PATH="$PATH:$HOME/.radicle/bin"
