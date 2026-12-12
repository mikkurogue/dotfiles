local v = vim

-- Basic keymaps v specific
-- mapleader is set in init.lua (must be set before any keymaps)
v.keymap.set('n', '<leader>o', ':update<CR> :source<CR>')
v.keymap.set('n', '<leader>w', ':write<CR>')
v.keymap.set('n', '<leader>q', ':quit<CR>')

-- clear mutli cursors on esc
local clear_mc = v.api.nvim_create_namespace("nvim.multicursor")
v.keymap.set("n", "<Esc>", function()
  v.cmd("noh") -- preserve default behaviour
  v.api.nvim_buf_clear_namespace(0, clear_mc, 0, -1) -- remove every cursror in the ns from current buffer (O) lines 0 to -1 (start to end)
  return "<Esc>"
end, {expr = true, desc = "Esc+: clear hlsearch and multicursors"})

-- Fast access to new cursors based on current position
v.keymap.set("n", "<leader>j", 'Qj', {remap = false, desc = "Add a cursor below current cursor"})
v.keymap.set("n", "<leader>k", 'Qk', {remap = false, desc = "Add a cursor above current cursor"})

-- format current buffer
v.keymap.set("n", "<leader>lf", v.lsp.buf.format)

-- lsp keymaps (gd, gD, gr, gi handled by Peekr — see configuration/peekr.lua)
v.keymap.set("n", "K", function ()
  v.lsp.buf.hover({
    border = "rounded",
    max_width = 400,
    max_height = 200,
  })
end)
v.keymap.set("n", "<C-k>", v.lsp.buf.signature_help)
v.keymap.set("n", "<leader>rn", v.lsp.buf.rename)
-- both leader ca and la for code action cause i use la but i should use ca
-- v.keymap.set("n", "<leader>la", v.lsp.buf.code_action)
v.keymap.set({ 'n', 'x' }, '<leader>la', vim.lsp.buf.code_action, { desc = "Display code actions" })

-- select a session
v.keymap.set("n", "<leader>sl", function() require("persistence").select() end);
-- load the last session
v.keymap.set("n", "<leader>ss", function() require("persistence").load({last = true}) end);


-- Helper function to close all listed buffers
local function close_all_buffers()
  for _, bufnr in ipairs(v.api.nvim_list_bufs()) do
    if v.api.nvim_buf_is_loaded(bufnr) and v.bo[bufnr].buflisted then
      v.cmd("bd " .. bufnr)
    end
  end
end

-- Helper to close all but the current buffer
local function close_all_but_current()
  local current = v.api.nvim_get_current_buf()
  for _, bufnr in ipairs(v.api.nvim_list_bufs()) do
    if bufnr ~= current and v.api.nvim_buf_is_loaded(bufnr) and v.bo[bufnr].buflisted then
      v.cmd("bd " .. bufnr)
    end
  end
end

-- Keymaps
v.keymap.set("n", "bc", "<cmd>bd<CR>", { desc = "Close current buffer" })
v.keymap.set("n", "bcc", close_all_buffers, { desc = "Close all buffers" })
v.keymap.set("n", "bc1", close_all_but_current, { desc = "Close all but current buffer" })
