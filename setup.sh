#!/bin/bash

set -e  # Exit on error

DOTFILES_DIR="$HOME/dotfiles"

echo "=================================="
echo "Dotfiles Setup Script"
echo "=================================="
echo ""

# Function to create backup or keep correct symlink
backup_if_exists() {
    # $1 = destination path, $2 = expected target
    if [ -L "$1" ]; then
        local current_target="$(readlink "$1")"
        if [ "$current_target" = "$2" ]; then
            echo "Symlink $1 already points to $2; skipping."
            return 0
        else
            echo "Removing existing symlink $1 (was -> $current_target)"
            rm "$1"
        fi
    elif [ -e "$1" ]; then
        echo "Backing up existing $1 to $1.backup"
        mv "$1" "$1.backup"
    fi
}

# Backup and symlink .zshrc
echo "Setting up zsh configuration..."
backup_if_exists "$HOME/.zshrc" "$DOTFILES_DIR/.zshrc"
ln -sf "$DOTFILES_DIR/.zshrc" "$HOME/.zshrc"
backup_if_exists "$HOME/.zshenv" "$DOTFILES_DIR/.zshenv"
ln -sf "$DOTFILES_DIR/.zshenv" "$HOME/.zshenv"

# Backup and symlink starship.toml
echo "Setting up starship configuration..."
mkdir -p "$HOME/.config"
backup_if_exists "$HOME/.config/starship.toml" "$DOTFILES_DIR/starship.toml"
ln -sf "$DOTFILES_DIR/starship.toml" "$HOME/.config/starship.toml"

# Backup and symlink git config directory
echo "Setting up git configuration..."
backup_if_exists "$HOME/.config/git" "$DOTFILES_DIR/git"
ln -sf "$DOTFILES_DIR/git" "$HOME/.config/git"

# Backup and symlink waybar
echo "Setting up waybar configuration..."
backup_if_exists "$HOME/.config/waybar" "$DOTFILES_DIR/.config/waybar"
ln -sf "$DOTFILES_DIR/.config/waybar" "$HOME/.config/waybar"

# Backup and symlink nvim
echo "Setting up neovim configuration..."
backup_if_exists "$HOME/.config/nvim" "$DOTFILES_DIR/.config/nvim"
ln -sf "$DOTFILES_DIR/.config/nvim" "$HOME/.config/nvim"

# Backup and symlink hypr
echo "Setting up hyprland configuration..."
backup_if_exists "$HOME/.config/hypr" "$DOTFILES_DIR/.config/hypr"
ln -sf "$DOTFILES_DIR/.config/hypr" "$HOME/.config/hypr"

# Backup and symlink ghostty
echo "Setting up ghostty configuration..."
backup_if_exists "$HOME/.config/ghostty" "$DOTFILES_DIR/.config/ghostty"
ln -sf "$DOTFILES_DIR/.config/ghostty" "$HOME/.config/ghostty"

# Backup and symlink kitty
echo "Setting up kitty configuration..."
backup_if_exists "$HOME/.config/kitty" "$DOTFILES_DIR/.config/kitty"
ln -sf "$DOTFILES_DIR/.config/kitty" "$HOME/.config/kitty"

# Backup and symlink fish
echo "Setting up fish configuration..."
backup_if_exists "$HOME/.config/fish" "$DOTFILES_DIR/.config/fish"
ln -sf "$DOTFILES_DIR/.config/fish" "$HOME/.config/fish"

# Backup and symlink nushell
echo "Setting up nushell configuration..."
backup_if_exists "$HOME/.config/nushell" "$DOTFILES_DIR/.config/nushell"
ln -sf "$DOTFILES_DIR/.config/nushell" "$HOME/.config/nushell"
# Generate zoxide init for nushell
mkdir -p "$HOME/.cache/zoxide"
if command -v zoxide &> /dev/null; then
    zoxide init nushell > "$HOME/.cache/zoxide/init.nu"
    echo "✓ Zoxide init generated for nushell"
fi

# Backup and symlink swaync
echo "Setting up swaync configuration..."
backup_if_exists "$HOME/.config/swaync" "$DOTFILES_DIR/.config/swaync"
ln -sf "$DOTFILES_DIR/.config/swaync" "$HOME/.config/swaync"

# Backup and symlink niri
echo "Setting up niri configuration..."
backup_if_exists "$HOME/.config/niri" "$DOTFILES_DIR/.config/niri"
ln -sf "$DOTFILES_DIR/.config/niri" "$HOME/.config/niri"

# Backup and symlink jujutsu
echo "Setting up jujutsu configuration..."
backup_if_exists "$HOME/.config/jj" "$DOTFILES_DIR/.config/jj"
ln -sf "$DOTFILES_DIR/.config/jj" "$HOME/.config/jj"

# Backup and symlink jjui
echo "Setting up jjui configuration..."
backup_if_exists "$HOME/.config/jjui" "$DOTFILES_DIR/.config/jjui"
ln -sf "$DOTFILES_DIR/.config/jjui" "$HOME/.config/jjui"

# Backup and symlink fastfetch
echo "Setting up fastfetch configuration..."
backup_if_exists "$HOME/.config/fastfetch" "$DOTFILES_DIR/.config/fastfetch"
ln -sf "$DOTFILES_DIR/.config/fastfetch" "$HOME/.config/fastfetch"

# Backup and symlink zsh extras (plugins are managed by zinit, which bootstraps itself)
echo "Setting up zsh configuration directory..."
backup_if_exists "$HOME/.config/zsh" "$DOTFILES_DIR/.config/zsh"
ln -sf "$DOTFILES_DIR/.config/zsh" "$HOME/.config/zsh"

echo ""
echo "=================================="
echo "Dotfiles setup complete!"
echo "=================================="
echo ""
echo "Your configuration files have been symlinked."
echo "Backups of existing configs are saved with .backup extension."
echo ""
echo "To apply zsh changes, run: source ~/.zshrc"
echo "To change default shell to zsh, run: chsh -s \$(which zsh)"
