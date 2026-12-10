local wezterm = require("wezterm")

-- 配色は https://github.com/tkwsa/wanoiro の extras/wezterm をそのまま取り込んだ colors/ にある
-- (取り込み元: tkwsa/wanoiro@856b172)。name を変えれば5テーマを切り替えられる
local M = {}

M.name = "wanoiro-sumi"

-- Windows では %USERPROFILE%\.wezterm.lua から読み込まれ、wezterm.config_dir が WSL 側を指さないため、
-- require と同じ探し方でこのファイルの場所を求め、そこから colors/ を読む（WezTerm の Lua には debug が無い）
local dir = package.searchpath("theme", package.path):match("^(.*)[/\\]")
M.colors = wezterm.color.load_scheme(dir .. "/colors/" .. M.name .. ".toml")

return M
