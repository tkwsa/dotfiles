#!/usr/bin/env bash
#
# Set up the dotfiles.
#
# Assumes this repo is cloned to ~/.config. Safe to run more than once.
#   1. Creates symlinks in the home directory (~/.zshenv, ~/.zshrc, ~/.claude)
#   2. Places antigen at ~/.local/bin/antigen.zsh
#   3. Installs the tools in mise/config.toml with mise (only if mise is installed)
#   4. WSL only: creates %USERPROFILE%\.wezterm.lua on Windows (a loader that reads the config from WSL)
#
# Existing files that differ from the target are moved to <name>.bak.<timestamp> first.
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
  log "Backing up: ${target} -> ${target}.bak.${TIMESTAMP}"
  run mv "${target}" "${target}.bak.${TIMESTAMP}"
}

# link <path in repo> <link path>
link() {
  local src="$1" dest="$2"

  if [[ ! -e "${src}" ]]; then
    warn "Source not found: ${src}"
    return
  fi

  if [[ -L "${dest}" && "${dest}" -ef "${src}" ]]; then
    log "Already set up: ${dest}"
    return
  fi
  if [[ -e "${dest}" || -L "${dest}" ]]; then
    backup "${dest}"
  fi

  log "Linking: ${dest} -> ${src}"
  run ln -s "${src}" "${dest}"
}

setup_links() {
  link "${DOTFILES_DIR}/zsh/.zshenv" "${HOME}/.zshenv"
  link "${DOTFILES_DIR}/zsh/.zshrc" "${HOME}/.zshrc"
  link "${DOTFILES_DIR}/claude" "${HOME}/.claude"
}

setup_antigen() {
  if [[ -f "${ANTIGEN_PATH}" ]]; then
    log "Already set up: ${ANTIGEN_PATH}"
    return
  fi
  log "Downloading antigen: ${ANTIGEN_PATH}"
  run mkdir -p "$(dirname "${ANTIGEN_PATH}")"
  # Download to a temp file so an interrupted download is not left behind as "already set up"
  run curl -fsSL "${ANTIGEN_URL}" -o "${ANTIGEN_PATH}.tmp"
  run mv "${ANTIGEN_PATH}.tmp" "${ANTIGEN_PATH}"
}

setup_mise() {
  if ! command -v mise >/dev/null 2>&1; then
    warn "mise not found, skipping tool installation (see Requirements in README)"
    return
  fi
  # Run in the dotfiles dir so a mise.toml in the current directory is not picked up
  log "mise install"
  run mise -C "${DOTFILES_DIR}" install
}

# Create a loader so WezTerm on Windows reads ~/.config/wezterm from WSL
setup_wezterm_windows() {
  [[ -n "${WSL_DISTRO_NAME:-}" ]] || return 0

  local win_profile win_home loader config_dir expected
  # cmd.exe output is garbled when the user name has non-ASCII characters, so use PowerShell with UTF-8
  # shellcheck disable=SC2016 # $env:USERPROFILE is expanded by PowerShell
  win_profile="$(powershell.exe -NoProfile -Command \
    '[Console]::OutputEncoding=[Text.Encoding]::UTF8; $env:USERPROFILE' 2>/dev/null | tr -d '\r')" || true
  win_home="$(wslpath "${win_profile}" 2>/dev/null)" || true
  if [[ -z "${win_profile}" || ! -d "${win_home}" ]]; then
    warn "Windows user folder not found, skipping the WezTerm loader"
    return
  fi
  loader="${win_home}/.wezterm.lua"

  # e.g. \\wsl.localhost\Ubuntu-24.04\home\me\.config\wezterm
  # shellcheck disable=SC1003 # '\\' is a single backslash passed to tr
  config_dir="\\\\wsl.localhost\\${WSL_DISTRO_NAME}$(tr '/' '\\' <<<"${DOTFILES_DIR}")\\wezterm"

  expected="$(cat <<EOF
local wezterm = require 'wezterm'

local config_dir = [[${config_dir}]]

package.path = config_dir .. '/?.lua;'
  .. config_dir .. '/?/init.lua;'
  .. package.path

local config = dofile(config_dir .. '/wezterm.lua')

return config
EOF
)"

  # Files edited on Windows may have CRLF line endings, so ignore them when comparing
  if [[ -f "${loader}" && "$(tr -d '\r' <"${loader}")" == "${expected}" ]]; then
    log "Already set up: ${loader}"
    return
  fi
  [[ -e "${loader}" ]] && backup "${loader}"

  log "Creating WezTerm loader: ${loader}"
  if [[ "${dry_run}" == true ]]; then
    printf '%s\n' "${expected}"
  else
    printf '%s\n' "${expected}" >"${loader}"
  fi
}

main() {
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --dry-run) dry_run=true ;;
      -h | --help)
        # Print the header comment block (from after the shebang to the first non-comment line)
        sed -n '2,${/^#/!q;s/^# \{0,1\}//p;}' "$0"
        exit 0
        ;;
      *)
        warn "Unknown argument: $1"
        exit 1
        ;;
    esac
    shift
  done

  # Links always point to ~/.config, so running from elsewhere (e.g. a worktree) is allowed only with --dry-run
  local here want
  here="$(cd "$(dirname "$0")" && pwd -P)"
  want="$(cd "${DOTFILES_DIR}" 2>/dev/null && pwd -P)" || true
  if [[ "${here}" != "${want}" ]]; then
    [[ "${dry_run}" == true ]] || { warn "Run this from ${DOTFILES_DIR} (or use --dry-run)"; exit 1; }
    warn "Running from outside ${DOTFILES_DIR}. Showing what would be done for ${DOTFILES_DIR}"
  fi

  setup_links
  setup_antigen
  setup_mise
  setup_wezterm_windows

  log "Done. Open a new shell to apply the changes"
}

main "$@"
