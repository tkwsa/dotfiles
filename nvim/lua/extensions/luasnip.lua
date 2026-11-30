-- LuaSnipの設定
local luasnip = require("luasnip")
local types = require("luasnip.util.types")

-- スニペット設定
luasnip.config.set_config({
  history = true,
  updateevents = "TextChanged,TextChangedI",
  enable_autosnippets = true,
  ext_opts = {
    [types.choiceNode] = {
      active = {
        virt_text = { { "●", "DiagnosticWarn" } },
      },
    },
    [types.insertNode] = {
      active = {
        virt_text = { { "●", "DiagnosticInfo" } },
      },
    },
  },
})

-- スニペットの読み込み (friendly-snippets)
require("luasnip.loaders.from_vscode").lazy_load()

-- カスタムスニペットの読み込み
require("luasnip.loaders.from_vscode").lazy_load({ paths = { vim.fn.stdpath("config") .. "/snippets" } })

-- Tab / Shift-Tab での展開・ジャンプは blink.cmp のキーマップ（extensions/blink-cmp.lua）で行う
