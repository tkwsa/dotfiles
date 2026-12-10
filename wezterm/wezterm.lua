require("format")
require("status")
require("event")

local wezterm = require("wezterm")

local config = {}

if wezterm.config_builder then
  config = wezterm.config_builder()
end

-- keybinds
config.disable_default_key_bindings = true
config.keys = require("keybinds").keys
config.key_tables = require("keybinds").key_tables
config.leader = { key = ",", mods = "CTRL", timeout_milliseconds = 2000 }

local is_windows = wezterm.target_triple:find("windows") ~= nil

-- 日本語入力（IME）を有効化
config.use_ime = true

-- キーボードプロトコルの最新化
-- Windows では kitty keyboard protocol が IME の確定入力と干渉することがあるため無効化
config.enable_kitty_keyboard = not is_windows

-- colors
local theme = require("theme")
config.color_schemes = { [theme.name] = theme.colors }
config.color_scheme = theme.name
config.window_background_opacity = 0.93

-- font
config.font = wezterm.font_with_fallback({
  "Firge35Nerd Console",
  "Symbols Nerd Font Mono",
})
config.font_size = 13.0
config.line_height = 1.0
config.window_frame = {
  font = wezterm.font({ family = "Roboto", weight = "Bold" }),
  font_size = 11.0,
  -- fancy tab bar のタイトルバーは color scheme では塗られないため、タブバーの背景色に合わせる
  active_titlebar_bg = theme.colors.tab_bar.background,
  inactive_titlebar_bg = theme.colors.tab_bar.background,
}

-- パフォーマンス設定
config.max_fps = 120
config.animation_fps = 60
config.front_end = "WebGpu"

-- UI設定
config.hide_tab_bar_if_only_one_tab = false
config.enable_tab_bar = true
config.use_fancy_tab_bar = true
config.tab_bar_at_bottom = false

-- カーソル設定
config.default_cursor_style = "BlinkingBlock"
config.cursor_blink_rate = 700
config.cursor_blink_ease_in = "Constant"
config.cursor_blink_ease_out = "Constant"

-- スクロールバック
config.scrollback_lines = 10000

-- tmux自動起動（新規ウィンドウごとに新しいセッションを作成）
-- -u: ロケール未設定でも UTF-8 扱いにする（日本語が _ で表示されるのを防ぐ）
local tmux_cmd = { "tmux", "-u", "new-session" }
if is_windows then
  -- Windows: WSL ドメインで tmux を起動
  -- WSL ドメインでは config.default_prog は使われないため、各ドメインの default_prog に指定する
  local wsl_domains = wezterm.default_wsl_domains()
  for _, domain in ipairs(wsl_domains) do
    domain.default_prog = tmux_cmd
    domain.default_cwd = "~"
  end
  config.wsl_domains = wsl_domains
  config.default_domain = "WSL:Ubuntu-24.04"
elseif wezterm.target_triple:find("darwin") then
  tmux_cmd[1] = "/opt/homebrew/bin/tmux"
  config.default_prog = tmux_cmd
else
  config.default_prog = tmux_cmd
end

-- status
config.status_update_interval = 1000

-- window decorations
-- config.window_decorations = "RESIZE"

-- mouse binds
config.mouse_bindings = require("mousebinds").mouse_bindings

return config
