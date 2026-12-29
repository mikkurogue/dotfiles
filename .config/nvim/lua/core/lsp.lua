local v = vim
-- LSP configurations

local function on_lsp_exit(code, signal, client_id)
  -- on_exit runs in a fast event context; schedule UI work
  v.schedule(function()
    if code == 0 and signal == 0 then
      return
    end

    local client = v.lsp.get_client_by_id(client_id)
    if not client then return end

    v.notify(
      string.format("LSP client '%s' crashed. (code: %s, signal: %s)", client.name, tostring(code), tostring(signal)),
      v.log.levels.WARN
    )

    v.notify(string.format("Attempting to restart LSP client: %s", client.name), v.log.levels.INFO)

    local new_client_id = v.lsp.start_client(client.config)
    if new_client_id then
      v.notify(string.format("LSP client '%s' has been restored.", client.name), v.log.levels.INFO)
      v.lsp.buf_attach_client(0, new_client_id)
    else
      v.notify(string.format("Failed to restart LSP client: %s", client.name), v.log.levels.ERROR)
    end
  end)
end

-- Shared config for all LSP servers
-- Note: capabilities are already set by blink.cmp's plugin file via vim.lsp.config('*')
v.lsp.config('*', {
  on_exit = on_lsp_exit,
})

local vue_ls_path = v.uv.fs_realpath(v.fn.exepath('vue-language-server')) or v.fn.exepath('vue-language-server')

local vue_plugin = {
  name = '@vue/typescript-plugin',
  location = v.fn.fnamemodify(vue_ls_path, ':p:h:h'),
  languages = { 'vue' },
  configNamespace = 'typescript',
}

local effect_plugin = {
  name = '@effect/language-service',
  languages = { 'javascript', 'javascriptreact', 'typescript', 'typescriptreact' },
  enableForWorkspaceTypeScriptVersions = true,
}

v.lsp.config('vtsls', {
  -- Keep vtsls only for Vue until TS 7 supports Vue/embedded-language plugins.
  settings = {
    vtsls = {
      autoUseWorkspaceTsdk = true,
      tsserver = {
        globalPlugins = {
          vue_plugin,
          effect_plugin,
        },
      },
    },
  },
  filetypes = { 'vue' },
})

v.lsp.config('tsc', {
  -- NOTE: tsc --lsp only accepts -stdio/-pipe/-socket/-pprofDir.
  -- --checkers and --plugins are CLI compiler flags, not LSP flags.
  cmd = { 'tsc', '--lsp', '--stdio' },
  filetypes = { 'javascript', 'javascriptreact', 'typescript', 'typescriptreact' },
  root_markers = { 'tsconfig.json', 'jsconfig.json', 'package.json', '.git' },
})

v.lsp.config('rust_analyzer', {
  settings = {
    ['rust-analyzer'] = {
      -- Own target dir (target/rust-analyzer): RA's startup build uses different
      -- flags/RUSTC_WRAPPER than terminal cargo/forge builds, so sharing target/
      -- made each invalidate the other and rebuild on every nvim open.
      cargo = { targetDir = true },
      check = {
        command = 'clippy',
        -- Check only the package of the saved file (`-p <pkg>`), not
        -- `--workspace`: keeps dependency features aligned with running
        -- cargo from the crate directory, so deps aren't rebuilt per shape.
        workspace = false,
        -- extraArgs = { '--', '-W', 'clippy::pedantic' },
      },
    },
  },
})


v.lsp.config('cargo_ws_lsp', {
  cmd = { 'cargo-ws-lsp' },
  filetypes = { 'toml' },
  -- Only attach to Cargo.toml, not every TOML file.
  root_dir = function(bufnr, on_dir)
    local name = v.api.nvim_buf_get_name(bufnr)
    if v.fs.basename(name) == 'Cargo.toml' then
      on_dir(v.fs.dirname(name))
    end
  end,
  -- Dependency versions are inlay hints, which Neovim keeps off by default.
  on_attach = function(_, bufnr)
    v.lsp.inlay_hint.enable(true, { bufnr = bufnr })
  end,
  init_options = {
    -- Show "✓ x.y.z" for deps that are already up to date (default: true).
    showUpToDate = true,
    -- "dotted" -> tokio.workspace = true        (default)
    -- "inline" -> tokio = { workspace = true }
    workspaceDependencyStyle = 'dotted',
  },
})

-- Blood: the language server is built into the `blood` CLI
v.lsp.config('blood', {
  cmd = { 'blood', 'lsp' },
  filetypes = { 'blood' },
  root_markers = { 'workspace.blood', 'package.blood', '.git' },
})

--
-- v.lsp.config('zzls', {
--   cmd = { 'zzls', 'server' },
--   filetypes = {'zig'}
-- })
--

local lsps = {
  'rust_analyzer',
  'clangd',
  'gopls',
  'tsc',
  'vtsls',
  -- 'vtsls',
  'lua_ls',
  'biome',
  'tailwindcss',
  'svelte',
  'oxfmt',
  'oxlint',
  'vue_ls',
  'bash-language-server',
  'emmet_language_server',
  'cargo_ws_lsp',
  'zls',
  'blood',
  -- 'zzls'
}

v.lsp.enable(lsps)

-- LSP client display (glyphs + rust-analyzer spinner status) lives in
-- the statusline now: see lua/configuration/lualine.lua.
