{ config, pkgs, ... }:

{
  imports = [
    ./modules/fish.nix
  ];

  # Enable fish config from dotfiles
  dotfiles.fish.enable = true;

  # Home Manager needs a bit of information about you and the paths it should manage
  home.username = "mikku";
  home.homeDirectory = "/home/mikku";

  # This value determines the Home Manager release that your configuration is
  # compatible with. This helps avoid breakage when a new Home Manager release
  # introduces backwards incompatible changes.
  home.stateVersion = "24.11";

  # Let Home Manager install and manage itself
  programs.home-manager.enable = true;

  # ========================================
  # Packages
  # ========================================
  home.packages = with pkgs; [
    # Shell & CLI tools
    zoxide
    eza
    bat
    fzf
    ripgrep
    fd
    jq
    btop
    fastfetch
    
    # Development
    lazygit
    gh
    
    # Rust tools (managed by rustup typically)
    # nodejs
    # cargo
    
    # Add more packages as needed
  ];

  # ========================================
  # Programs - Declarative Configuration
  # ========================================
  
  programs.git = {
    enable = true;
    userName = "mikkurogue";
    userEmail = "me@mikkurogue.dev";
    
    extraConfig = {
      # Add your git config here
    };
  };

  programs.starship = {
    enable = true;
    # Starship config will be symlinked from dotfiles
    # Or you can manage it declaratively here
  };

  # zsh is NOT managed via programs.zsh (that would generate its own ~/.zshrc).
  # ~/.zshrc and ~/.config/zsh are symlinked from this repo by setup.sh;
  # plugins are handled by zinit inside .zshrc.

  # Fish shell is managed by modules/fish.nix - it symlinks the dotfiles
  # fish config directly instead of generating one via programs.fish.

  programs.neovim = {
    enable = true;
    defaultEditor = true;
    viAlias = true;
    vimAlias = true;
  };

  programs.tmux = {
    enable = true;
  };

  # ========================================
  # File Management - Symlink dotfiles
  # ========================================
  
  # Option 1: Use home.file for symlinking
  # home.file.".config/hypr".source = ./config/hypr;
  # home.file.".config/waybar".source = ./config/waybar;
  
  # Option 2: Use xdg.configFile (preferred for XDG-compliant configs)
  xdg.configFile = {
    "hypr".source = ./.config/hypr;
    "waybar".source = ./.config/waybar;
    "nvim".source = ./.config/nvim;
    "ghostty".source = ./.config/ghostty;
    "niri".source = ./.config/niri;
    "noctalia".source = ./.config/noctalia;
    "jj".source = ./.config/jj;
    "fastfetch".source = ./.config/fastfetch;
    "starship.toml".source = ./starship.toml;
    "git".source = ./git;
  };

  # ========================================
  # Environment Variables
  # ========================================
  
  home.sessionVariables = {
    EDITOR = "nvim";
    VISUAL = "nvim";
  };

  # ========================================
  # XDG User Directories
  # ========================================
  
  xdg.enable = true;
  xdg.userDirs = {
    enable = true;
    createDirectories = true;
  };
}
