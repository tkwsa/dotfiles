local wezterm = require('wezterm')
local colors = require('theme').colors

-- left status
local DEFAULT_FG = { Color = colors.tab_bar.inactive_tab.fg_color }
local DEFAULT_BG = { Color = colors.tab_bar.background }

local SPACE_1 = ' '
local SPACE_3 = '   '

local HEADER_KEY_NORMAL = { Foreground = DEFAULT_FG, Text = '' }
local HEADER_LEADER = { Foreground = { Color = colors.foreground }, Text = '' }
local HEADER_IME = { Foreground = DEFAULT_FG, Text = 'あ' }

local function AddIcon(elems, icon)
  table.insert(elems, { Foreground= icon.Foreground })
  table.insert(elems, { Background= DEFAULT_BG })
  table.insert(elems, { Text = SPACE_1 .. icon.Text .. SPACE_3 })
end

local function GetKeyboard(elems, window)
  if window:leader_is_active() then
    AddIcon(elems, HEADER_LEADER)
    return
  end

  AddIcon(elems, window:composition_status() and HEADER_IME or HEADER_KEY_NORMAL)
end

local function LeftUpdate(window, pane)
  local elems = {}

  GetKeyboard(elems, window)

  window:set_left_status(wezterm.format(elems))
end


-- right status
local HEADER_HOST = { Foreground = { Color = colors.ansi[7] }, Text = '' }
local HEADER_CWD = { Foreground = { Color = colors.ansi[5] }, Text = '' }
local HEADER_DATE = { Foreground = { Color = colors.ansi[4] }, Text = '󱪺' }
local HEADER_TIME = { Foreground = { Color = colors.ansi[6] }, Text = '' }
local HEADER_BATTERY = { Foreground = { Color = colors.ansi[3] }, Text = '' }

local function AddElement(elems, header, str)
  table.insert(elems, { Foreground = header.Foreground })
  table.insert(elems, { Background = DEFAULT_BG })
  table.insert(elems, { Text = header.Text .. SPACE_1 })

  table.insert(elems, { Foreground = DEFAULT_FG })
  table.insert(elems, { Background = DEFAULT_BG })
  table.insert(elems, { Text = str .. SPACE_3 })
end

local function GetHostAndCwd(elems, pane)
  local uri = pane:get_current_working_dir()

  if not uri then
    return
  end

  local host, cwd

  if type(uri) == 'userdata' then
    -- 20240127 以降の WezTerm は Url オブジェクトを返す
    host = uri.host or ''
    cwd = uri.file_path
  else
    -- 古い WezTerm は "file://host/path" 形式の文字列を返す
    local cwd_uri = uri:sub(8)
    local slash = cwd_uri:find('/')

    if not slash then
      return
    end

    host = cwd_uri:sub(1, slash - 1)
    cwd = cwd_uri:sub(slash)
  end

  if not cwd then
    return
  end

  local dot = host:find('[.]')

  AddElement(elems, HEADER_HOST, dot and host:sub(1, dot - 1) or host)
  AddElement(elems, HEADER_CWD, cwd)
end

local function GetDate(elems)
  AddElement(elems, HEADER_DATE, wezterm.strftime('%a %b %-d'))
end

local function GetTime(elems)
  AddElement(elems, HEADER_TIME, wezterm.strftime('%H:%M'))
end

local function GetBattery(elems, window)
  if not window:get_dimensions().is_full_screen then
    return
  end

  for _, b in ipairs(wezterm.battery_info()) do
    AddElement(elems, HEADER_BATTERY, string.format('%.0f%%', b.state_of_charge * 100))
  end
end

local function RightUpdate(window, pane)
  local elems = {}

  GetHostAndCwd(elems, pane)
  GetDate(elems)
  GetBattery(elems, window)
  GetTime(elems)

  window:set_right_status(wezterm.format(elems))
end

-- update-status
wezterm.on('update-status', function(window, pane)
  LeftUpdate(window, pane)
  RightUpdate(window, pane)
end)
