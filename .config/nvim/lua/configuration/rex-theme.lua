return {
  "Christian-SC26/rex-theme.nvim",
  lazy = false,
  priority = 1000,
  opts = {},
  keys = {
    { "<leader>uC", function() require("rex-theme").pick() end, desc = "Colorscheme (rex-theme)" },
    { "<leader>uB", function() require("rex-theme").toggle_transparent() end, desc = "Transparent background" },
  },
}
