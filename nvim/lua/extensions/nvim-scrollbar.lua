-- 色は colorscheme のハイライトグループ名で指定する(Error/Warn/Info/Hint はプラグイン既定の Diagnostic 系を使う)
require("scrollbar").setup({
  marks = {
    Search = { highlight = "CursorLineNr" },
    Misc = { highlight = "Type" },
  },
  providers = {
    gitsigns = true,
  },
  scrollbar = {
    thumb = {
      highlight = "Visual",
    },
  },
})
