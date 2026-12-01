#!/bin/bash

# Play notification sound when Claude Code needs user input
# Triggered on Stop event (when Claude finishes and waits for input)

if command -v afplay >/dev/null 2>&1; then
  # macOS
  afplay /System/Library/Sounds/Glass.aiff >/dev/null 2>&1 &
elif command -v powershell.exe >/dev/null 2>&1; then
  # WSL: Windows 側の通知音を鳴らす
  powershell.exe -NoProfile -NonInteractive -Command '[System.Media.SystemSounds]::Asterisk.Play(); Start-Sleep -Milliseconds 500' >/dev/null 2>&1 &
elif command -v paplay >/dev/null 2>&1 && [ -f /usr/share/sounds/freedesktop/stereo/complete.oga ]; then
  # Linux (PulseAudio)
  paplay /usr/share/sounds/freedesktop/stereo/complete.oga >/dev/null 2>&1 &
fi

exit 0
