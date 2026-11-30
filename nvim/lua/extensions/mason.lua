-- Mason自体の設定
require("mason").setup({
  ui = {
    icons = {
      package_installed = "✓",
      package_pending = "➜",
      package_uninstalled = "✗",
    },
    keymaps = {
      -- カスタムキーマップ
      toggle_package_expand = "<CR>",
      install_package = "i",
      update_package = "u",
      check_package_version = "c",
      update_all_packages = "U",
      check_outdated_packages = "C",
      uninstall_package = "X",
      cancel_installation = "<C-c>",
      apply_language_filter = "<C-f>",
    },
    border = "rounded",
    winhighlight = "Normal:NormalFloat,FloatBorder:FloatBorder",
  },
  max_concurrent_installers = 4, -- 同時インストール数
  github = {
    download_url_template = "https://github.com/%s/releases/download/%s/%s",
  },
  log_level = vim.log.levels.INFO,
})

-- サーバー固有の設定（nvim-lspconfig のデフォルト設定にマージされる）
-- Lua LSP
vim.lsp.config("lua_ls", {
  settings = {
    Lua = {
      diagnostics = {
        globals = { "vim" }, -- Vimグローバル変数を認識
      },
      workspace = {
        library = vim.api.nvim_get_runtime_file("", true), -- Neovim APIを認識
        checkThirdParty = false, -- サードパーティチェックは無効化
      },
      telemetry = {
        enable = false, -- テレメトリは無効化
      },
    },
  },
})

-- TypeScript Language Server
local ts_inlay_hints = {
  includeInlayParameterNameHints = "all",
  includeInlayParameterNameHintsWhenArgumentMatchesName = false,
  includeInlayFunctionParameterTypeHints = true,
  includeInlayVariableTypeHints = true,
  includeInlayPropertyDeclarationTypeHints = true,
  includeInlayFunctionLikeReturnTypeHints = true,
  includeInlayEnumMemberValueHints = true,
}
vim.lsp.config("ts_ls", {
  settings = {
    typescript = { inlayHints = ts_inlay_hints },
    javascript = { inlayHints = ts_inlay_hints },
    completions = {
      completeFunctionCalls = true,
    },
  },
})

-- スタイリング
vim.lsp.config("stylelint_lsp", {
  filetypes = { "css", "scss", "less", "sass" },
  settings = {
    stylelintplus = {
      autoFixOnFormat = true,
    },
  },
})

-- ESLint
-- on_attach は上書きになるため、nvim-lspconfig 側の on_attach（LspEslintFixAll の定義）を呼んでから追加する
local eslint_default_on_attach = vim.lsp.config.eslint.on_attach
vim.lsp.config("eslint", {
  on_attach = function(client, bufnr)
    if not eslint_default_on_attach then
      return
    end
    eslint_default_on_attach(client, bufnr)
    -- :LspRestart で再アタッチしても autocmd が重複しないよう、バッファ単位のグループで作り直す
    vim.api.nvim_create_autocmd("BufWritePre", {
      group = vim.api.nvim_create_augroup("EslintFixAll_" .. bufnr, { clear = true }),
      buffer = bufnr,
      command = "LspEslintFixAll",
    })
  end,
  settings = {
    format = true, -- 保存時にフォーマット
  },
})

-- 日本語校正LSP（ltex-ls の後継 LTeX+）
vim.lsp.config("ltex_plus", {
  settings = {
    ltex = {
      language = "ja",
      additionalRules = { enablePickyRules = true },
    },
  },
})

-- 基本機能のみ有効化
-- インストール済みのサーバーは mason-lspconfig が vim.lsp.enable() で自動起動する
require("mason-lspconfig").setup({
  ensure_installed = {
    "ts_ls", -- TypeScript
    "eslint", -- ESLint
    "html", -- HTML
    "cssls", -- CSS
    "jsonls", -- JSON
    "yamlls", -- YAML
    "stylelint_lsp", -- Stylelint (CSSリンター)
    "lua_ls", -- Lua
    "bashls", -- Bash
    "marksman", -- Markdown
    "ltex_plus", -- テキスト校正
  },

  -- stylua はフォーマッタとして mason-null-ls 経由で使うため、LSP としては自動起動しない
  -- ltex は ltex_plus に移行したため、旧パッケージが残っていても起動しない
  -- tailwindcss は Tailwind CSS v4 環境でハングするため起動しない（v4 対応版が出たら外す）
  automatic_enable = {
    exclude = { "stylua", "ltex", "tailwindcss" },
  },
})

require("mason-null-ls").setup({
  ensure_installed = {
    "prettier", -- 各種フォーマット
    "gitsigns", -- Gitの統合機能
  },
  automatic_installation = true,
  handlers = {},
})
