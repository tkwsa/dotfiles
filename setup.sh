#!/usr/bin/env bash
#
# dotfiles のセットアップ
#
# ~/.config に clone したこのリポを前提に、次を行う。何度実行してもよい。
#   1. ホームへのシンボリックリンク（~/.zshenv, ~/.zshrc, ~/.claude）
#   2. antigen を ~/.local/bin/antigen.zsh に配置
#   3. mise で config.toml のツールを入れる（mise がある場合のみ）
#   4. WSL のみ: Windows 側の %USERPROFILE%\.wezterm.lua（WSL 上の設定を読むローダー）を作る
#
# 既存のファイルがリンク先と違う場合は <name>.bak.<日時> に退避してから置き換える。
#
# Usage: ./setup.sh [--dry-run]

set -euo pipefail

readonly DOTFILES_DIR="${HOME}/.config"
readonly ANTIGEN_PATH="${HOME}/.local/bin/antigen.zsh"
readonly ANTIGEN_URL="https://raw.githubusercontent.com/zsh-users/antigen/master/bin/antigen.zsh"
TIMESTAMP="$(date +%Y%m%d%H%M%S)"
readonly TIMESTAMP

dry_run=false

log() { printf '[setup] %s\n' "$*"; }
warn() { printf '[setup] WARN: %s\n' "$*" >&2; }

run() {
  if [[ "${dry_run}" == true ]]; then
    printf '[dry-run] %s\n' "$*"
  else
    "$@"
  fi
}

backup() {
  local target="$1"
  log "退避: ${target} -> ${target}.bak.${TIMESTAMP}"
  run mv "${target}" "${target}.bak.${TIMESTAMP}"
}

# link <リポ内のパス> <リンクを置くパス>
link() {
  local src="$1" dest="$2"

  if [[ ! -e "${src}" ]]; then
    warn "リンク元がない: ${src}"
    return
  fi

  if [[ -L "${dest}" && "${dest}" -ef "${src}" ]]; then
    log "作成済み: ${dest}"
    return
  fi
  if [[ -e "${dest}" || -L "${dest}" ]]; then
    backup "${dest}"
  fi

  log "リンク: ${dest} -> ${src}"
  run ln -s "${src}" "${dest}"
}

setup_links() {
  link "${DOTFILES_DIR}/zsh/.zshenv" "${HOME}/.zshenv"
  link "${DOTFILES_DIR}/zsh/.zshrc" "${HOME}/.zshrc"
  link "${DOTFILES_DIR}/claude" "${HOME}/.claude"
}

setup_antigen() {
  if [[ -f "${ANTIGEN_PATH}" ]]; then
    log "作成済み: ${ANTIGEN_PATH}"
    return
  fi
  log "antigen を取得: ${ANTIGEN_PATH}"
  run mkdir -p "$(dirname "${ANTIGEN_PATH}")"
  run curl -fsSL "${ANTIGEN_URL}" -o "${ANTIGEN_PATH}"
}

setup_mise() {
  if ! command -v mise >/dev/null 2>&1; then
    warn "mise がないので、ツールの導入を飛ばす（README の前提ツールを参照）"
    return
  fi
  log "mise install"
  run mise install
}

# Windows の WezTerm から WSL 上の ~/.config/wezterm を読み込むローダーを作る
setup_wezterm_windows() {
  [[ -n "${WSL_DISTRO_NAME:-}" ]] || return 0

  local win_profile win_home loader expected
  win_profile="$(cmd.exe /c 'echo %USERPROFILE%' 2>/dev/null | tr -d '\r')" || true
  if [[ -z "${win_profile}" ]]; then
    warn "Windows のユーザーフォルダがわからないので、WezTerm のローダー作成を飛ばす"
    return
  fi
  win_home="$(wslpath "${win_profile}")"
  loader="${win_home}/.wezterm.lua"

  expected="$(cat <<EOF
local wezterm = require 'wezterm'

local config_dir = [[\\\\wsl.localhost\\${WSL_DISTRO_NAME}${DOTFILES_DIR//\//\\}\\wezterm]]

package.path = config_dir .. '/?.lua;'
  .. config_dir .. '/?/init.lua;'
  .. package.path

local config = dofile(config_dir .. '/wezterm.lua')

return config
EOF
)"

  # Windows 側で編集されると CRLF になるので、改行コードの違いは無視して比べる
  if [[ -f "${loader}" && "$(tr -d '\r' <"${loader}")" == "${expected}" ]]; then
    log "作成済み: ${loader}"
    return
  fi
  [[ -e "${loader}" ]] && backup "${loader}"

  log "WezTerm のローダーを作成: ${loader}"
  [[ "${dry_run}" == true ]] || printf '%s\n' "${expected}" >"${loader}"
}

main() {
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --dry-run) dry_run=true ;;
      -h | --help)
        # 先頭のコメントブロック（shebang の次から最初の非コメント行まで）を表示する
        sed -n '2,${/^#/!q;s/^# \{0,1\}//p;}' "$0"
        exit 0
        ;;
      *)
        warn "不明な引数: $1"
        exit 1
        ;;
    esac
    shift
  done

  # リンクは常に ~/.config を指すので、別の場所（worktree など）からの実行は dry-run だけ許す
  local here want
  here="$(cd "$(dirname "$0")" && pwd -P)"
  want="$(cd "${DOTFILES_DIR}" 2>/dev/null && pwd -P)" || true
  if [[ "${here}" != "${want}" ]]; then
    [[ "${dry_run}" == true ]] || { warn "このリポは ${DOTFILES_DIR} に clone して使う前提"; exit 1; }
    warn "${DOTFILES_DIR} 以外から実行している。内容は ${DOTFILES_DIR} を対象に表示する"
  fi

  setup_links
  setup_antigen
  setup_mise
  setup_wezterm_windows

  log "完了。新しいシェルを開くと反映される"
}

main "$@"
