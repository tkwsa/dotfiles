local wezterm = require('wezterm')
local act = wezterm.action

local is_windows = wezterm.target_triple:find('windows') ~= nil

-- Windows では左クリックの上書きで選択開始が奪われ、さらに config override の
-- 再読み込みで選択が解除されるため、デフォルトのマウス操作（選択・リンクを開く）を使う
if is_windows then
  return { mouse_bindings = {} }
end

return {
  mouse_bindings = {
    {
      event = { Down = { streak = 1, button = 'Left' } },
      mods = 'NONE',
      action = act.EmitEvent 'show-title-bar',
    }
  }
}

