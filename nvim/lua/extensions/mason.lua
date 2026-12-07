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
-- lspconfig の ts_ls / tsc の root_markers と同じもの（lsp/ts_ls.lua, lsp/tsc.lua）
local TS_ROOT_MARKERS = {
  {
    "pnpm-lock.yaml",
    "package-lock.json",
    "yarn.lock",
    "bun.lock",
    "bun.lockb",
  },
  ".git",
}

-- root（lockfile のある場所）の node_modules/typescript だけを見る。
-- モノレポでサブパッケージだけ TS 7 のような構成は判定できない
local function isTs7Project(root)
  local pkg = vim.fs.joinpath(root, "node_modules/typescript/package.json")
  local ok, data = pcall(function()
    return vim.json.decode(table.concat(vim.fn.readfile(pkg), "\n"))
  end)
  local version = ok and type(data) == "table" and vim.version.parse(tostring(data.version))
  return version and version.major >= 7 or false
end
-- TS のバージョンで ts_ls / tsc を振り分ける（同じプロジェクトで両方起動して補完が重複しないように）
local function gateByTsVersion(defaultRootDir, wantTs7)
  return function(bufnr, on_dir)
    local root = vim.fs.root(bufnr, TS_ROOT_MARKERS)
    if (root ~= nil and isTs7Project(root)) == wantTs7 then
      defaultRootDir(bufnr, on_dir)
    end
  end
end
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
  root_dir = gateByTsVersion(vim.lsp.config.ts_ls.root_dir, false),
  settings = {
    typescript = { inlayHints = ts_inlay_hints },
    javascript = { inlayHints = ts_inlay_hints },
    completions = {
      completeFunctionCalls = true,
    },
  },
})
-- TS 7 は tsserver.js を同梱しないため、TS 7+ のプロジェクトは ts_ls ではなく tsc --lsp を使う
-- バイナリは lspconfig の tsc がプロジェクトの node_modules/.bin/tsc を優先し、無ければ PATH（mason）の tsc を使う
-- lspconfig の tsc は root_dir で選んだバイナリを lsp/tsc.lua 内のキャッシュ経由で cmd に渡す。
-- vim.lsp.config.tsc は読むたびに lsp/tsc.lua を読み直すので、1 回だけ読んで root_dir と cmd を同じものから使う
local tsc_default = vim.lsp.config.tsc
vim.lsp.config("tsc", {
  root_dir = gateByTsVersion(tsc_default.root_dir, true),
  cmd = tsc_default.cmd,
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
    -- :lsp restart で再アタッチしても autocmd が重複しないよう、バッファ単位のグループで作り直す
    vim.api.nvim_create_autocmd("BufWritePre", {
      group = vim.api.nvim_create_augroup("EslintFixAll_" .. bufnr, { clear = true }),
      buffer = bufnr,
      command = "LspEslintFixAll",
    })
  end,
  settings = {
    format = true, -- 保存時は LspEslintFixAll で fix する（フォーマットは none-ls.lua の許可リスト外）
  },
})

-- Biome
-- 保存時に source.fixAll.biome を当てる（安全な修正のみ。import の並び替えも含まれる）
-- biome は edit を付けずに code action を返すため、codeAction/resolve で edit を取ってから適用する
local function biomeFixAll(client, bufnr)
  local params = {
    textDocument = vim.lsp.util.make_text_document_params(bufnr),
    range = {
      start = { line = 0, character = 0 },
      ["end"] = { line = vim.api.nvim_buf_line_count(bufnr), character = 0 },
    },
    context = { only = { "source.fixAll.biome" }, diagnostics = {} },
  }
  local res = client:request_sync("textDocument/codeAction", params, 3000, bufnr)
  for _, action in ipairs(res and res.result or {}) do
    if not action.edit and client:supports_method("codeAction/resolve", bufnr) then
      local resolved = client:request_sync("codeAction/resolve", action, 3000, bufnr)
      action = resolved and resolved.result or action
    end
    if action.edit then
      vim.lsp.util.apply_workspace_edit(action.edit, client.offset_encoding)
    end
  end
end
vim.lsp.config("biome", {
  on_attach = function(client, bufnr)
    -- :lsp restart で再アタッチしても autocmd が重複しないよう、バッファ単位のグループで作り直す
    vim.api.nvim_create_autocmd("BufWritePre", {
      group = vim.api.nvim_create_augroup("BiomeFixAll_" .. bufnr, { clear = true }),
      buffer = bufnr,
      callback = function()
        biomeFixAll(client, bufnr)
      end,
    })
  end,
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
    "tsc", -- TypeScript 7+ (tsc --lsp)
    "biome", -- Biome
    "ts_ls", -- TypeScript 7 未満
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
    -- astro-ls は tsdk をプロジェクトの node_modules/typescript から取るため、TS 7 のプロジェクトや未インストールでは起動しない
    "astro", -- Astro
  },

  -- stylua はフォーマッタとして none-ls（none-ls.lua の sources）経由で使うため、LSP としては自動起動しない
  -- ltex は ltex_plus に移行したため、旧パッケージが残っていても起動しない
  -- tailwindcss は Tailwind CSS v4 環境でハングするため起動しない（v4 対応版が出たら外す）
  automatic_enable = {
    exclude = { "stylua", "ltex", "tailwindcss" },
  },
})

-- none-ls のソースは none-ls.lua の sources に明示的に書く（mason-null-ls はインストールだけ担当）
-- handlers を書くと mason で入れたツールが none-ls に自動登録され、sources と二重になるため書かない
require("mason-null-ls").setup({
  ensure_installed = {
    "prettier", -- 各種フォーマット
    "stylua", -- Lua フォーマット
    "gitsigns", -- Gitの統合機能
  },
  automatic_installation = true,
})
