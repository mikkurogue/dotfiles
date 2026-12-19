-- rex-theme.nvim syncs with Rex.app only on macOS. On Linux, Rex Rune and
-- Rexia don't expose their theme to it, so `rex-theme` (~/.config/rex-theme)
-- publishes it instead: themes.json (every theme, in this plugin's format) and
-- current.json (the active one). Here we feed the themes to the plugin, so the
-- rex-* colorschemes exist, and follow current.json as it changes.
local cache = vim.fn.expand("~/.cache/rex-theme")

local function read_json(path)
  local f = io.open(path, "r")
  if not f then
    return nil
  end
  local ok, data = pcall(vim.json.decode, f:read("*a"))
  f:close()
  return ok and type(data) == "table" and data or nil
end

local function follow_rex()
  local themes = read_json(cache .. "/themes.json")
  if themes then
    require("rex-theme.colors").update(themes)
  end
  local cur = read_json(cache .. "/current.json")
  local name = cur and cur.id and ("rex-" .. cur.id)
  if name and vim.g.colors_name ~= name then
    pcall(vim.cmd.colorscheme, name)
  end
end

local function watch_rex()
  if vim.fn.isdirectory(cache) == 0 then
    vim.fn.mkdir(cache, "p")
  end
  -- current.json is replaced atomically (rename), so watch the directory
  local w = vim.uv.new_fs_event()
  local pending = false
  w:start(cache, {}, function(_, file)
    if (file == "current.json" or file == "themes.json") and not pending then
      pending = true
      vim.defer_fn(function() -- one update per burst of writes
        pending = false
        follow_rex()
      end, 100)
    end
  end)
end

return {
  "Christian-SC26/rex-theme.nvim",
  lazy = false,
  priority = 1000,
  opts = { fallback = { dark = "rose-pine", light = "rose-pine-dawn" } },
  config = function(_, opts)
    require("rex-theme").setup(opts)
    if vim.fn.has("mac") == 0 then
      follow_rex()
      watch_rex()
    end
  end,
  keys = {
    { "<leader>uC", function() require("rex-theme").pick() end, desc = "Colorscheme (rex-theme)" },
    { "<leader>uB", function() require("rex-theme").toggle_transparent() end, desc = "Transparent background" },
  },
}
