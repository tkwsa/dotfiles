local wezterm = require('wezterm')
local colors = require('theme').colors
local tab_bar = colors.tab_bar

local function BaseName(s)
  return string.gsub(s, '(.*[/\\])(.*)', '%2')
end

wezterm.on(
  'format-window-title', 
  function(tab)
    return BaseName(tab.active_pane.foreground_process_name)
  end
)

local HEADER =''


wezterm.on(
  'format-tab-title', 
  function(tab, tabs, panes, config, hover, max_width)
    local style = tab.is_active and tab_bar.active_tab or (hover and tab_bar.inactive_tab_hover or tab_bar.inactive_tab)
    local symbol = tab.is_active and colors.cursor_bg or style.fg_color
    local bg = style.bg_color
    local zoomed = tab.active_pane.is_zoomed and '🔎 ' or ' '

    return {
      { Foreground = { Color = symbol } },
      { Background = { Color = bg }},
      { Text = HEADER .. zoomed },

      { Foreground = { Color = style.fg_color } },
      { Background = { Color = bg }},
      { Text = BaseName(tab.active_pane.title) },
    }
  end
)


