-- Gruvbox, hard contrast (darkest background).
-- NB: this port uses `contrast = "hard"`, not `flavour = "hard"` (that's other ports).
-- Must be loaded before `:colorscheme gruvbox`, hence priority + config = true.
return  {
  {
    "freddiehaddad/ferric.nvim",
    lazy = false,
    priority = 1000,
  },
  {
    "rose-pine/neovim",
    name = "rose-pine",
    lazy = false,
    priority = 1000,
    variant = "moon",
    styles = {
      bold = true,
      italic = false,
      transparency = false
    }
  },
  {
  "ellisonleao/gruvbox.nvim",
  lazy = false,
  priority = 1000,
  config = true,
  opts = {
    contrast = "hard",
    terminal_colors = true,
    undercurl = true,
    underline = true,
    italic = {
      strings = true,
      emphasis = true,
      comments = true,
      folds = true,
    },
    inverse = true,
    transparent_mode = false,
  },
},
{
  "rebelot/kanagawa.nvim",
  theme = "wave"
},
{
  "mikkurogue/wisteria-nvim",
  lazy = false,
  priority = 1000,
  opts = {
    transparent = false,
    terminal_colors = true
  },
  config = function(_, opts)
    require("wisteria").setup(opts)
  end
}
}
