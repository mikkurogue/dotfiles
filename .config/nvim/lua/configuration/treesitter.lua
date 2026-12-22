return {
  "romus204/tree-sitter-manager.nvim",
  event = { "BufReadPost", "BufNewFile" },
  config = function()
    require("tree-sitter-manager").setup({
      ensure_installed = {
        "bash", "c", "css", "csv", "diff", "dockerfile",
        "git_config", "gitignore", "glimmer", "glsl",
        "go", "gomod", "gosum", "html", "javascript", "jsdoc",
        "json", "lua", "make", "markdown", "nix", "query",
        "rust", "sql", "toml", "tsx", "typescript",
        "vim", "vimdoc", "xml", "yaml", "zig", "blood",
      },
      languages = {
        -- Not in the built-in list: parser + queries from the Blood grammar repo
        blood = {
          install_info = {
            url = "https://github.com/anomalyco/tree-sitter-blood",
            queries = "queries",
          },
        },
      },
      auto_install = true,
      highlight = true,
    })
  end,
}
