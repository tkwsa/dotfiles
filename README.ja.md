# dotfiles

[![Last commit](https://img.shields.io/github/last-commit/tkwsa/dotfiles)](https://github.com/tkwsa/dotfiles/commits/main)
![macOS](https://img.shields.io/badge/macOS-000000?logo=apple&logoColor=white)
![WSL](https://img.shields.io/badge/WSL-0078D4)
[![Zsh](https://img.shields.io/badge/Zsh-F15A24?logo=zsh&logoColor=white)](zsh/)
[![Neovim](https://img.shields.io/badge/Neovim-57A143?logo=neovim&logoColor=white)](nvim/)
[![tmux](https://img.shields.io/badge/tmux-1BB91F?logo=tmux&logoColor=white)](tmux/)
[![WezTerm](https://img.shields.io/badge/WezTerm-4E49EE)](wezterm/)
[![tkwsa.dev](https://img.shields.io/website?url=https%3A%2F%2Ftkwsa.dev&label=tkwsa.dev)](https://tkwsa.dev)

[English](README.md) | 日本語

`~/.config` で管理している開発環境の設定一式。macOS と Windows（WezTerm + WSL）で同じ設定を使う。

## Contents

| ディレクトリ / ファイル | 内容 |
|---|---|
| `claude/` | Claude Code（settings, hooks, agents, rules, skills）。`~/.claude` からリンク |
| `git/` | Git のグローバル hooks・ignore（hooks は `core.hooksPath` の設定が必要。[手元だけの設定](#4-手元だけの設定)を参照） |
| `homebrew/` | Homebrew の信頼する tap |
| `mise/` | mise で入れるランタイムと CLI ツール |
| `nvim/` | Neovim（lazy.nvim） |
| `tmux/` | tmux |
| `wezterm/` | WezTerm |
| `windows/` | Windows を Mac 風のキー操作にする（AutoHotkey v1.1） |
| `zsh/` | zsh（`.zshenv`, `.zshrc`）。`~/.zshenv` `~/.zshrc` からリンク |
| `starship.toml` | starship のプロンプト |
| `nodemon.json` | nodemon |
| `setup.sh` | セットアップスクリプト |

## Setup

### 1. clone

このリポは `~/.config` そのものとして使う。`~/.config` がすでにある場合は退避してから clone し、必要なものを戻す。

```sh
mv ~/.config ~/.config.bak  # ~/.config がある場合のみ
git clone https://github.com/tkwsa/dotfiles.git ~/.config
```

### 2. 前提ツールを入れる

[Requirements](#requirements) の「必須」を先に入れておく。

### 3. setup.sh を実行

```sh
~/.config/setup.sh --dry-run  # 何をするかだけ表示
~/.config/setup.sh
```

`setup.sh` は次を行う。何度実行してもよい。

- `~/.zshenv` `~/.zshrc` `~/.claude` のシンボリックリンクを作る
- [antigen](https://github.com/zsh-users/antigen) を `~/.local/bin/antigen.zsh` に置く
- `mise install` で `mise/config.toml` のツールを入れる（mise がある場合のみ）
- WSL のみ: Windows 側に `%USERPROFILE%\.wezterm.lua` を作る。WSL 上の `~/.config/wezterm` を読み込むローダー

既存のファイルがあれば `<name>.bak.<日時>` に退避してから置き換える。

先に Claude Code を起動していて `~/.claude` が実ディレクトリになっている場合は、丸ごと `~/.claude.bak.<日時>` に退避される。
ログイン情報や履歴は git 管理外なので、必要なもの（`.credentials.json`、`projects/`、`settings.local.json` など）を `~/.config/claude/` に戻す。

### 4. 手元だけの設定

次のファイルは git 管理外。必要に応じて手で作る。

| ファイル | 用途 |
|---|---|
| `zsh/.env.local` | トークンなど環境固有の値（`.zshenv` から読み込む） |
| `claude/settings.local.json` | Claude Code のマシン固有の設定 |
| `pnpm/auth.ini` | pnpm の認証情報 |

`git/hooks` のグローバル hooks（worktree 作成時に `.env` をコピーするなど）を使う場合は、次も設定する。

```sh
git config --global core.hooksPath ~/.config/git/hooks
```

## Windows + WSL

- WezTerm は Windows にネイティブで入れ、起動時に WSL（既定は `Ubuntu-24.04`）の tmux を開く
- フォントは Windows 側に入れる
- `setup.sh` は WSL 内で実行する。WezTerm の設定は WSL 上のファイルを直接読むので、Windows 側にコピーは要らない
- WSL のディストリビューション名を変えた場合は `wezterm/wezterm.lua` の `config.default_domain` も合わせる
- Mac 風のキー操作（Alt を Command、右 Alt + 矢印を Option 代わりにし、Ctrl でカーソルを動かす）を使うには、AutoHotkey v1.1 を入れて `windows/mac-like-keys.ahk` をスタートアップフォルダ（`shell:startup`）にコピーする。alt-ime-ahk の IME 切り替えも含むので、同時には動かさない

## Requirements

### 必須

| ツール | 用途 |
|---|---|
| zsh | シェル |
| Git | |
| curl | `setup.sh` で antigen を取得 |
| [mise](https://mise.jdx.dev/) | [mise で入るもの](#mise-で入るもの)を入れる |
| [tmux](https://github.com/tmux/tmux) | WezTerm から自動で起動する。macOS では `/opt/homebrew/bin/tmux` を使う |
| [WezTerm](https://wezfurlong.org/wezterm/) | ターミナル |
| [Nerd Font](https://www.nerdfonts.com/) | WezTerm / starship / Neovim のアイコン。メインは [Firge35Nerd Console](https://github.com/yuru7/Firge)。Firge に無い新しいアイコン用に Symbols Nerd Font Mono（`NerdFontsSymbolsOnly`）もフォールバックとして入れる |
| [Roboto](https://fonts.google.com/specimen/Roboto) | WezTerm のウィンドウフレーム |

### mise で入るもの

`setup.sh` が実行する `mise install` で `mise/config.toml` から入る。apt や brew で二重に入れない。

| ツール | 用途 |
|---|---|
| Node.js / Python / Terraform | ランタイム |
| Neovim / tree-sitter | エディタ |
| [starship](https://starship.rs/) | プロンプト |
| [lazygit](https://github.com/jesseduffield/lazygit) | Git の TUI（`lg`、tmux のポップアップ） |
| [fzf](https://github.com/junegunn/fzf) | ファジーファインダー。シェル連携は `fzf --zsh` で読み込む |
| [ripgrep](https://github.com/BurntSushi/ripgrep) | fzf のデフォルトコマンド、telescope |
| [fd](https://github.com/sharkdp/fd) | telescope |
| [gh](https://cli.github.com/) | gh.nvim、Claude Code のスキル |
| [jq](https://jqlang.org/) | Claude Code の hooks（無いとレビューゲートが `git push` を止める） |
| [shellcheck](https://www.shellcheck.net/) / [actionlint](https://github.com/rhysd/actionlint) | Claude Code のレビュー前チェック |

### 任意

| ツール | 用途 |
|---|---|
| [Homebrew](https://brew.sh/) | macOS のパッケージ管理。Linux では `/home/linuxbrew` にあれば読み込む |
| [ghcup](https://www.haskell.org/ghcup/) | Haskell |
| libpq | `psql` など（macOS: `brew install libpq`） |
| [Google Cloud SDK](https://cloud.google.com/sdk) | `~/.local/bin/google-cloud-sdk` に置くと読み込む |
| [Claude Code](https://docs.claude.com/en/docs/claude-code) | AI。設定は `claude/` |

### Neovim

- Neovim >= 0.12（`mise/config.toml` で固定）
- C コンパイラ（gcc / clang）: treesitter
- Node.js + yarn: markdown-preview.nvim
- [GitHub Copilot](https://github.com/features/copilot) のサブスクリプション（任意）

## Development

- `main` は保護されている。ブランチを切って PR でマージする
- 設定を変えたらツールを再起動して確かめる（Claude Code の `settings.json` や hooks も再起動が必要）
