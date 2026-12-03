# Enable Powerlevel10k instant prompt. Should stay close to the top of ~/.config/zsh/.zshrc.
# Initialization code that may require console input (password prompts, [y/n]
# confirmations, etc.) must go above this block; everything else may go below.
# if [[ -r "${XDG_CACHE_HOME:-$HOME/.cache}/p10k-instant-prompt-${(%):-%n}.zsh" ]]; then
  # source "${XDG_CACHE_HOME:-$HOME/.cache}/p10k-instant-prompt-${(%):-%n}.zsh"
# fi

# setting
umask 022
limit coredumpsize 0
bindkey -d
bindkey -e

# homebrew (macOS: /opt/homebrew, Linux/WSL: /home/linuxbrew。未インストールならスキップ)
for _brew in /opt/homebrew/bin/brew /home/linuxbrew/.linuxbrew/bin/brew; do
  if [[ -x "$_brew" ]]; then
    eval "$("$_brew" shellenv)"
    FPATH="${HOMEBREW_PREFIX}/share/zsh/site-functions:${FPATH}"
    break
  fi
done
unset _brew

# antigen
source $HOME/.local/bin/antigen.zsh

# Load the oh-my-zsh's library
antigen use oh-my-zsh

antigen bundles <<EOBUNDLES
    # Bundles from the default repo (robbyrussell's oh-my-zsh)
    git

    # Syntax highlighting bundle.
    zsh-users/zsh-syntax-highlighting

    # Fish-like auto suggestions
    zsh-users/zsh-autosuggestions

    # Extra zsh completions
    zsh-users/zsh-completions

    # prowpt
    # alpaca-honke/prowpt --branch=main

    # z
    rupa/z z.sh

    # abbr
    olets/zsh-abbr@main
EOBUNDLES

# Load the theme (starshipを使うのでantigenのテーマは無効化)
# antigen theme robbyrussell
# antigen theme romkatv/powerlevel10k

# Tell antigen that you're done
antigen apply

# To customize prompt, run `p10k configure` or edit ~/.config/zsh/.p10k.zsh.
# [[ ! -f ~/.config/zsh/.p10k.zsh ]] || source ~/.config/zsh/.p10k.zsh

# haskell (ghcup)
[ -f "$HOME/.ghcup/env" ] && source "$HOME/.ghcup/env"

# alias
# BSD ls (macOS) は -G、GNU ls (Linux/WSL) は --color でカラー表示
if [[ "$OSTYPE" == darwin* ]]; then
  alias ls='ls -FG'
else
  alias ls='ls -F --color=auto'
fi
alias vim='nvim'

# Claude Code を Headroom 経由で起動 (既定は OFF, HEADROOM_ENABLE=1 で有効化)
# - subagent 多用による usage limit 到達を回避するため 2026-07-02 に既定 OFF 化
# - HEADROOM_ENABLE=1 かつ headroom が PATH にある場合のみ wrap する
# - HEADROOM_TELEMETRY=off で匿名テレメトリ送信を停止 (既定 ON のため明示 OFF)
# - 詳細: ~/.config/claude/notes/headroom-investigation.md
claude() {
  if [[ -z "$HEADROOM_ENABLE" ]] || ! command -v headroom >/dev/null 2>&1; then
    command claude "$@"
    return
  fi
  HEADROOM_OUTPUT_SHAPER="${HEADROOM_OUTPUT_SHAPER:-1}" \
  HEADROOM_TELEMETRY="${HEADROOM_TELEMETRY:-off}" \
    headroom wrap claude --no-mcp --no-serena "$@"
}

abbr -S ll='ls -l' >>/dev/null
abbr -S la='ls -A' >>/dev/null
abbr -S lla='ls -l -A' >>/dev/null
abbr -S v='vim' >>/dev/null
abbr -S g='git' >>/dev/null
abbr -S gst='git status' >>/dev/null
abbr -S gsw='git switch' >>/dev/null
abbr -S gbr='git branch' >>/dev/null
abbr -S gfe='git fetch' >>/dev/null
abbr -S gpl='git pull' >>/dev/null
abbr -S gad='git add' >>/dev/null
abbr -S gcm='git commit' >>/dev/null
abbr -S gmg='git merge' >>/dev/null
abbr -S gpsh='git push' >>/dev/null
# lazygit: worktree切り替え後にシェルのカレントディレクトリも追従させる
lg() {
  export LAZYGIT_NEW_DIR_FILE=~/.lazygit/newdir
  lazygit "$@"
  if [ -f "$LAZYGIT_NEW_DIR_FILE" ]; then
    cd "$(cat "$LAZYGIT_NEW_DIR_FILE")"
    rm -f "$LAZYGIT_NEW_DIR_FILE"
  fi
}

# mise
eval "$(mise activate zsh)"

# fzf (key bindings and completion; installed by mise. Older fzf without --zsh loads nothing)
command -v fzf >/dev/null && source <(fzf --zsh 2>/dev/null)

# starship (installed by mise; skip if mise install has not run yet)
command -v starship >/dev/null && eval "$(starship init zsh)"

# tmux
# if [ $SHLVL = 1 ]; then
    # tmux
# fi

# work-logs: terminal command logging
work_logs_preexec() {
  local LOG_DIR="$HOME/.work-logs"
  local LOG_FILE="$LOG_DIR/$(date +'%Y-%m-%d').log"
  local TIMESTAMP=$(date +'%Y-%m-%d %H:%M:%S')
  echo "$TIMESTAMP [TERM] [$PWD] $1" >> "$LOG_FILE"
}
autoload -Uz add-zsh-hook
add-zsh-hook preexec work_logs_preexec
