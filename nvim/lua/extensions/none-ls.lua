local ok, null_ls = pcall(require, "null-ls")
if not ok then
  return
end

-- 保存時のフォーマットに使うクライアント（許可リスト）
-- 言語ごとのフォーマッタは none-ls の sources（prettier / stylua 等）と biome に集約する
-- LSP を追加しても勝手にフォーマットに参加しないよう、除外リストではなく許可リストにする
local FORMATTERS = {
  ["null-ls"] = true,
  biome = true,
  stylelint_lsp = true, -- autoFixOnFormat で保存時に stylelint --fix を当てるため
}
local function isFormatter(client)
  return FORMATTERS[client.name] == true
end

-- フォーマット用の関数
local function lsp_formatting(bufnr, range)
  vim.lsp.buf.format({
    filter = isFormatter,
    bufnr = bufnr,
    range = range,
    timeout_ms = 5000, -- タイムアウトを5秒に設定
  })
end

-- 設定グループの作成
local augroup = vim.api.nvim_create_augroup("LspFormatting", {})

-- 保存時の自動フォーマット
-- wiki「Avoiding LSP formatting conflicts」の shared on_attach 方式を LspAttach で実装（none-ls 以外の biome 等も対象にするため）
-- wiki は attach 時に supports_method を判定するが、biome は formatting を attach 後に動的登録するため、判定は保存時に行う
vim.api.nvim_create_autocmd("LspAttach", {
  group = augroup,
  callback = function(ev)
    local bufnr = ev.buf
    vim.api.nvim_clear_autocmds({ group = augroup, buffer = bufnr })
    vim.api.nvim_create_autocmd("BufWritePre", {
      group = augroup,
      buffer = bufnr,
      callback = function()
        local clients = vim.lsp.get_clients({
          bufnr = bufnr,
          method = "textDocument/formatting",
        })
        if vim.iter(clients):any(isFormatter) then
          lsp_formatting(bufnr)
        end
      end,
    })
    vim.api.nvim_buf_create_user_command(bufnr, "Format", function(opts)
      local range = nil
      if opts.range > 0 then
        local last = vim.api.nvim_buf_get_lines(bufnr, opts.line2 - 1, opts.line2, false)[1] or ""
        -- vim.lsp.buf.format は end の列に +1 するため、V モードの選択と同じく行長 - 1 を渡す
        range = { start = { opts.line1, 0 }, ["end"] = { opts.line2, #last - 1 } }
      end
      lsp_formatting(bufnr, range)
    end, { desc = "Format current buffer (or range)", range = true })
  end,
})

local ormolu = {
  name = "ormolu",
  method = null_ls.methods.FORMATTING,
  filetypes = { "haskell" },
  generator = null_ls.formatter({
    command = "stack",
    args = { "exec", "--", "ormolu", "--stdin-input-file", "$FILENAME", "-" },
    to_stdin = true,
  }),
}

-- フォーマッターとリンター
local sources = {
  -- フォーマッター
  -- biome（LSP）が整形するバッファでは biome に任せる
  -- condition は none-ls 全体で 1 回しか評価されず、起動したプロジェクトの判定が他のプロジェクトにも効いてしまうため、
  -- 実行のたびにバッファごとに評価される runtime_condition を使う
  null_ls.builtins.formatting.prettier.with({
    runtime_condition = function(params)
      local biome = vim.lsp.get_clients({ bufnr = params.bufnr, name = "biome", method = "textDocument/formatting" })
      return #biome == 0
    end,
  }),
  null_ls.builtins.formatting.stylua, -- Lua フォーマッター

  -- Git統合
  null_ls.builtins.code_actions.gitsigns, -- Gitの変更に対するアクション

  ormolu,
}

null_ls.setup({
  debug = false,
  sources = sources,
})
