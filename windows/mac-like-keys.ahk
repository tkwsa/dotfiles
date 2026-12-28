; Mac-like keys for Windows (US keyboard)
;
; - Both Alt keys act as Command
; - Right Alt acts as Option only with the arrows and Backspace / Delete: it works by word
; - Ctrl + A, E, F, B, N, P, H, D and K move the cursor and delete as on macOS, except
;   in WezTerm, Windows Terminal and the console. D and K are also
;   left alone in Explorer, file dialogs, Excel and Outlook (see NoKill)
; - Other Ctrl shortcuts, such as Ctrl+V, keep their Windows behavior
; - Ctrl + Left / Right switches the virtual desktop
; - Tapping left Alt turns the IME off, and tapping right Alt turns it on
; - Alt+Tab is left as it is
;
; Limits: Alt+drag becomes a Ctrl+click, and nothing here works while a window
; running as administrator is active.
;
; This replaces alt-ime-ahk. Do not run both: a key handled here is hidden from
; alt-ime-ahk, which would then see Alt+C as a tap and switch the IME.
;
; Run with /check to register every hotkey and exit without staying resident.

#Requires AutoHotkey v1.1.33+
#NoEnv
#SingleInstance Force
#UseHook
#MaxHotkeysPerInterval 350
SendMode Input

GroupAdd, WindowsConsoles, ahk_exe WindowsTerminal.exe
GroupAdd, WindowsConsoles, ahk_class ConsoleWindowClass

; Windows that keep their own keys: terminals use Ctrl + letter themselves and have
; separate Command bindings below, and the Alt+Tab switcher needs the arrows and clicks
GroupAdd, NoCtrl, ahk_exe wezterm-gui.exe
GroupAdd, NoCtrl, ahk_group WindowsConsoles
GroupAdd, NoCtrl, ahk_class XamlExplorerHostIslandWindow
GroupAdd, NoCtrl, ahk_class MultitaskingViewFrame
GroupAdd, NoCtrl, ahk_class TaskSwitcherWnd

; Selecting to the end of the line and deleting would remove files, mails or cells here
GroupAdd, NoKill, ahk_group NoCtrl
GroupAdd, NoKill, ahk_exe explorer.exe
GroupAdd, NoKill, ahk_class #32770
GroupAdd, NoKill, ahk_exe EXCEL.EXE
GroupAdd, NoKill, ahk_exe OUTLOOK.EXE
GroupAdd, NoKill, ahk_exe olk.exe

; h, m and q are defined below because Windows has no matching Ctrl shortcut
Hotkey, IfWinNotActive, ahk_group NoCtrl
for _, key in StrSplit("abcdefgijklnoprstuvwxyz1234567890-=,./") {
  Hotkey, !%key%, SendCtrl
}
for _, key in StrSplit("abcdefgijklnoprstuvwxyz") {
  Hotkey, !+%key%, SendCtrl
}
Hotkey, IfWinNotActive

if (A_Args[1] = "/check")
  ExitApp
return

SendCtrl:
  SendCmd((InStr(A_ThisHotkey, "+") ? "^+" : "^") . "{" . SubStr(A_ThisHotkey, 0) . "}")
return

; --- IME: tap Alt ---

; The unassigned key vkE8 keeps an Alt tap from opening the menu bar
~*LAlt::Send {Blind}{vkE8}
~*RAlt::Send {Blind}{vkE8}

~*LAlt up::
  if (A_PriorKey = "LAlt")
    SetIme(false)
return

~*RAlt up::
  if (A_PriorKey = "RAlt")
    SetIme(true)
return

; --- All apps ---

; KeyWait stops key repeat from also hitting the windows behind
!q::
  SendCmd("!{F4}")
  KeyWait, q
return

!m::
  WinMinimize, A
  KeyWait, m
return

!h::
  WinMinimize, A
  KeyWait, h
return

!+3::SendCmd("#{PrintScreen}")
!+4::SendCmd("#+s")
!Space::SendCmd("#s")
; sc029 is the ` key
!sc029::NextWindowOfApp()

^Left::
  Send ^#{Left}
  KeyWait, Left
return

^Right::
  Send ^#{Right}
  KeyWait, Right
return

; --- WezTerm: use its Ctrl+Shift bindings, since plain Ctrl belongs to the shell ---

#IfWinActive ahk_exe wezterm-gui.exe
!c::SendCmd("^+c")
!v::SendCmd("^+v")
!f::SendCmd("^+f")
!k::SendCmd("^+k")
!n::SendCmd("^+n")
!r::SendCmd("^+r")
!t::SendCmd("^+t")
!w::SendCmd("^+w")
!1::SendCmd("^+1")
!2::SendCmd("^+2")
!3::SendCmd("^+3")
!4::SendCmd("^+4")
!5::SendCmd("^+5")
!6::SendCmd("^+6")
!7::SendCmd("^+7")
!8::SendCmd("^+8")
!9::SendCmd("^+9")
!0::SendCmd("^0")
!-::SendCmd("^-")
!=::SendCmd("^=")
!+[::SendCmd("^{PgUp}")
!+]::SendCmd("^{PgDn}")

; --- Windows Terminal and the console ---

#IfWinActive ahk_group WindowsConsoles
!c::SendCmd("^+c")
!v::SendCmd("^+v")
!f::SendCmd("^+f")
!n::SendCmd("^+n")
!t::SendCmd("^+t")
!w::SendCmd("^+w")

; --- Other apps ---

#IfWinNotActive ahk_group NoCtrl
<!Left::SendCmd("{Home}")
<!Right::SendCmd("{End}")
<!Up::SendCmd("^{Home}")
<!Down::SendCmd("^{End}")
<!+Left::SendCmd("+{Home}")
<!+Right::SendCmd("+{End}")
<!+Up::SendCmd("^+{Home}")
<!+Down::SendCmd("^+{End}")
!Enter::SendCmd("^{Enter}")
![::SendCmd("!{Left}")
!]::SendCmd("!{Right}")
!+[::SendCmd("^+{Tab}")
!+]::SendCmd("^{Tab}")
!LButton::SendCmd("^{LButton}")

>!Left::SendCmd("^{Left}")
>!Right::SendCmd("^{Right}")
>!+Left::SendCmd("^+{Left}")
>!+Right::SendCmd("^+{Right}")
>!Backspace::SendCmd("^{Backspace}")
>!Delete::SendCmd("^{Delete}")

; Cursor keys with Ctrl
^a::Send {Home}
^e::Send {End}
^f::Send {Right}
^b::Send {Left}
^n::Send {Down}
^p::Send {Up}
^h::Send {Backspace}

#IfWinNotActive ahk_group NoKill
^d::Send {Delete}
^k::Send +{End}{Delete}
<!Backspace::SendCmd("+{Home}{Backspace}")
#IfWinNotActive

; Alt is still held here and Send presses it again, so mask it once more.
; Otherwise releasing Alt would open the menu bar
SendCmd(keys) {
  Send %keys%
  Send {Blind}{vkE8}
}

; Activate the rearmost window of the same app, so that repeating it cycles through them.
; Store apps share ApplicationFrameHost.exe, so they count as one app
NextWindowOfApp() {
  WinGet, exe, ProcessName, A
  target := "ahk_exe " . exe
  ; Keep the desktop and taskbar out
  if (exe = "explorer.exe")
    target := "ahk_class CabinetWClass " . target
  WinGet, id, List, %target%
  Loop, %id% {
    i := id - A_Index + 1
    if (IsSwitchable(id%i%)) {
      WinActivate, % "ahk_id " . id%i%
      break
    }
  }
  Send {Blind}{vkE8}
}

IsSwitchable(hwnd) {
  WinGet, state, MinMax, ahk_id %hwnd%
  WinGet, style, Style, ahk_id %hwnd%
  WinGet, exStyle, ExStyle, ahk_id %hwnd%
  ; DWMWA_CLOAKED is set for windows on another virtual desktop
  cloaked := 0
  DllCall("dwmapi\DwmGetWindowAttribute", "Ptr", hwnd, "UInt", 14, "UInt*", cloaked, "UInt", 4)
  owner := DllCall("GetWindow", "Ptr", hwnd, "UInt", 4, "Ptr")
  ; WS_DISABLED, then WS_EX_NOACTIVATE | WS_EX_TOOLWINDOW
  return state != -1 && !cloaked && !owner && !(style & 0x8000000) && !(exStyle & 0x8000080)
}

SetIme(open) {
  WinGet, hwnd, ID, A
  thread := DllCall("GetWindowThreadProcessId", "Ptr", hwnd, "Ptr", 0, "UInt")
  ; GUITHREADINFO: 8 bytes of cbSize and flags, 6 handles, then a 16-byte RECT
  size := 8 + A_PtrSize * 6 + 16
  VarSetCapacity(info, size, 0)
  NumPut(size, info, 0, "UInt")
  if (DllCall("GetGUIThreadInfo", "UInt", thread, "Ptr", &info) && focus := NumGet(info, 8 + A_PtrSize, "Ptr"))
    hwnd := focus
  ime := DllCall("imm32\ImmGetDefaultIMEWnd", "Ptr", hwnd, "Ptr")
  ; WM_IME_CONTROL, IMC_SETOPENSTATUS. The timeout keeps a hung app from blocking the keyboard
  DllCall("SendMessageTimeout", "Ptr", ime, "UInt", 0x283, "Ptr", 0x6, "Ptr", open, "UInt", 0x2, "UInt", 200, "Ptr*", 0)
}
