# dotfiles

[![Last commit](https://img.shields.io/github/last-commit/tkwsa/dotfiles)](https://github.com/tkwsa/dotfiles/commits/main)
![macOS](https://img.shields.io/badge/macOS-000000?logo=apple&logoColor=white)
![WSL](https://img.shields.io/badge/WSL-0078D4)
[![Zsh](https://img.shields.io/badge/Zsh-F15A24?logo=zsh&logoColor=white)](zsh/)
[![Neovim](https://img.shields.io/badge/Neovim-57A143?logo=neovim&logoColor=white)](nvim/)
[![tmux](https://img.shields.io/badge/tmux-1BB91F?logo=tmux&logoColor=white)](tmux/)
[![WezTerm](https://img.shields.io/badge/WezTerm-4E49EE)](wezterm/)
[![tkwsa.dev](https://img.shields.io/website?url=https%3A%2F%2Ftkwsa.dev&label=tkwsa.dev)](https://tkwsa.dev)

English | [日本語](README.ja.md)

My development environment config, managed as `~/.config`. The same config is used on macOS and on Windows (WezTerm + WSL).

## Contents

| Directory / File | Description |
|---|---|
| `claude/` | Claude Code (settings, hooks, agents, rules, skills). Linked from `~/.claude` |
| `git/` | Global Git hooks and ignore (hooks need `core.hooksPath`; see [Local-only settings](#4-local-only-settings)) |
| `homebrew/` | Trusted Homebrew taps |
| `mise/` | Runtimes and CLI tools installed with mise |
| `nvim/` | Neovim (lazy.nvim) |
| `tmux/` | tmux |
| `wezterm/` | WezTerm |
| `windows/` | Mac-like keys for Windows (AutoHotkey v1.1) |
| `zsh/` | zsh (`.zshenv`, `.zshrc`). Linked from `~/.zshenv` and `~/.zshrc` |
| `starship.toml` | starship prompt |
| `nodemon.json` | nodemon |
| `setup.sh` | Setup script |

## Setup

### 1. Clone

This repo is used as `~/.config` itself. If `~/.config` already exists, move it aside before cloning, then copy back what you need.

```sh
mv ~/.config ~/.config.bak  # only if ~/.config exists
git clone https://github.com/tkwsa/dotfiles.git ~/.config
```

### 2. Install prerequisites

Install the tools listed under "Required" in [Requirements](#requirements) first.

### 3. Run setup.sh

```sh
~/.config/setup.sh --dry-run  # show what would be done
~/.config/setup.sh
```

`setup.sh` does the following. It is safe to run more than once.

- Creates symlinks for `~/.zshenv`, `~/.zshrc`, and `~/.claude`
- Places [antigen](https://github.com/zsh-users/antigen) at `~/.local/bin/antigen.zsh`
- Runs `mise install` to install the tools in `mise/config.toml` (only if mise is installed)
- WSL only: creates `%USERPROFILE%\.wezterm.lua` on the Windows side, a loader that reads `~/.config/wezterm` from WSL

Existing files are moved to `<name>.bak.<timestamp>` before being replaced.

If you have already started Claude Code, `~/.claude` is a real directory and the whole directory is moved to `~/.claude.bak.<timestamp>`.
Login credentials and history are not tracked by git, so copy back what you need (`.credentials.json`, `projects/`, `settings.local.json`, etc.) into `~/.config/claude/`.

### 4. Local-only settings

The following files are not tracked by git. Create them by hand as needed.

| File | Purpose |
|---|---|
| `zsh/.env.local` | Machine-specific values such as tokens (loaded from `.zshenv`) |
| `claude/settings.local.json` | Machine-specific Claude Code settings |
| `pnpm/auth.ini` | pnpm credentials |

To use the global hooks in `git/hooks` (e.g. copying `.env` when a worktree is created), also run:

```sh
git config --global core.hooksPath ~/.config/git/hooks
```

## Windows + WSL

- Install WezTerm natively on Windows. On startup it opens tmux in WSL (default: `Ubuntu-24.04`)
- Install the fonts on the Windows side
- Run `setup.sh` inside WSL. WezTerm reads the config files directly from WSL, so nothing needs to be copied to Windows
- If you use a different WSL distribution name, update `config.default_domain` in `wezterm/wezterm.lua` as well
- For Mac-like keys (Alt as Command, right Alt + arrows as Option, Ctrl for cursor movement), install AutoHotkey v1.1 and copy `windows/mac-like-keys.ahk` to the Startup folder (`shell:startup`). It includes the IME switching of alt-ime-ahk, so do not run both

## Requirements

### Required

| Tool | Purpose |
|---|---|
| zsh | Shell |
| Git | |
| curl | Downloads antigen in `setup.sh` |
| [mise](https://mise.jdx.dev/) | Installs the tools in [Installed by mise](#installed-by-mise) |
| [tmux](https://github.com/tmux/tmux) | Started automatically by WezTerm. On macOS, `/opt/homebrew/bin/tmux` is used |
| [WezTerm](https://wezfurlong.org/wezterm/) | Terminal |
| [Nerd Font](https://www.nerdfonts.com/) | Icons in WezTerm, starship, and Neovim. The main font is [Firge35Nerd Console](https://github.com/yuru7/Firge). Also install Symbols Nerd Font Mono (`NerdFontsSymbolsOnly`) as a fallback for newer icons Firge lacks |
| [Roboto](https://fonts.google.com/specimen/Roboto) | WezTerm window frame |

### Installed by mise

`mise install` (run by `setup.sh`) installs these from `mise/config.toml`. Do not install them with apt or brew as well.

| Tool | Purpose |
|---|---|
| Node.js, Python, Terraform | Runtimes |
| Neovim, tree-sitter | Editor |
| [starship](https://starship.rs/) | Prompt |
| [lazygit](https://github.com/jesseduffield/lazygit) | Git TUI (`lg`, tmux popup) |
| [fzf](https://github.com/junegunn/fzf) | Fuzzy finder. Shell integration is loaded with `fzf --zsh` |
| [ripgrep](https://github.com/BurntSushi/ripgrep) | Default command for fzf, telescope |
| [fd](https://github.com/sharkdp/fd) | telescope |
| [gh](https://cli.github.com/) | gh.nvim, Claude Code skills |
| [jq](https://jqlang.org/) | Claude Code hooks (the review gate blocks `git push` without it) |
| [shellcheck](https://www.shellcheck.net/), [actionlint](https://github.com/rhysd/actionlint) | Claude Code review preflight |

### Optional

| Tool | Purpose |
|---|---|
| [Homebrew](https://brew.sh/) | Package manager on macOS. On Linux, loaded if present under `/home/linuxbrew` |
| [ghcup](https://www.haskell.org/ghcup/) | Haskell |
| libpq | `psql`, etc. (macOS: `brew install libpq`) |
| [Google Cloud SDK](https://cloud.google.com/sdk) | Loaded if placed at `~/.local/bin/google-cloud-sdk` |
| [Claude Code](https://docs.claude.com/en/docs/claude-code) | AI assistant. Config lives in `claude/` |

### Neovim

- Neovim >= 0.12 (pinned in `mise/config.toml`)
- C compiler (gcc / clang): treesitter
- Node.js + yarn: markdown-preview.nvim
- [GitHub Copilot](https://github.com/features/copilot) subscription (optional)

## Development

- `main` is protected. Create a branch and merge through a PR
- After changing a config, restart the tool to check it (Claude Code also needs a restart for `settings.json` and hooks)
