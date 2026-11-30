require("blink.cmp").setup({
  keymap = {
    -- <CR> で選んだ候補を確定（未選択なら通常の改行）
    preset = "enter",
    -- 補完メニューの選択 → スニペットの展開・ジャンプ（LuaSnip）の順に試す
    ["<Tab>"] = { "select_next", "snippet_forward", "fallback" },
    ["<S-Tab>"] = { "select_prev", "snippet_backward", "fallback" },
  },

  snippets = { preset = "luasnip" },

  completion = {
    list = {
      selection = { preselect = false, auto_insert = false },
    },
    menu = {
      winhighlight = "Normal:Pmenu,FloatBorder:Pmenu,CursorLine:PmenuSel,Search:None",
      draw = {
        columns = {
          { "kind_icon" },
          { "label", "label_description", gap = 1 },
          { "kind" },
        },
      },
    },
    documentation = {
      auto_show = true,
      window = {
        border = "rounded",
        winhighlight = "Normal:Pmenu,FloatBorder:Pmenu,Search:None",
      },
    },
  },

  -- 関数の引数のシグネチャを表示（cmp-nvim-lsp-signature-help の代わり）
  signature = { enabled = true },

  sources = {
    default = { "lsp", "snippets", "copilot", "buffer", "path" },
    providers = {
      copilot = {
        name = "copilot",
        module = "blink-copilot",
        async = true,
      },
    },
  },

  cmdline = {
    -- メニューが常に出るため、左右キーはカーソル移動に残す
    keymap = { preset = "cmdline", ["<Left>"] = false, ["<Right>"] = false },
    completion = { menu = { auto_show = true } },
  },

  appearance = {
    kind_icons = {
      Copilot = "",
    },
  },
})
