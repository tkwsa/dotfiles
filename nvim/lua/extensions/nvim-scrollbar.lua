local colors = require("onenord.colors").load()

require("scrollbar").setup({
  marks = {
    Search = { highlight = { fg = colors.orange } },
    Error = { highlight = { fg = colors.error } },
    Warn = { highlight = { fg = colors.warn } },
    Info = { highlight = { fg = colors.info } },
    Hint = { highlight = { fg = colors.hint } },
    Misc = { highlight = { fg = colors.purple } },
  },
  providers = {
    gitsigns = true,
  },
  scrollbar = {
    thumb = {
      highlight = { bg = colors.highlight },
    },
  },
})
