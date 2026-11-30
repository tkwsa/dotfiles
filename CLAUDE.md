# CLAUDE.md - dotfiles リポジトリ（~/.config）

開発環境のdotfiles管理リポジトリ（`~/.config`）。各種ツールの設定ファイルをGitで一元管理する。

## Directory Structure

```
~/.config/
├── claude/          # Claude Code 設定（hooks, agents, rules, skills, commands）
├── git/             # Git 設定（hooks, ignore）
├── mise/            # mise（runtime version manager）設定
├── nvim/            # Neovim 設定（Lua）
├── tmux/            # tmux 設定
├── wezterm/         # WezTerm 設定（Lua）
├── zsh/             # Zsh 設定（.zshrc, .zshenv）
├── starship.toml    # Starship prompt 設定
└── nodemon.json     # nodemon 設定
```

## 主要ツール

- **Terminal**: WezTerm
- **Shell**: Zsh + Antigen
- **Prompt**: Starship
- **Editor**: Neovim (lazy.nvim)
- **Version Manager**: mise
- **Git TUI**: lazygit
- **AI**: Claude Code

## Development Workflow

### Branch Strategy

- `main`: 安定版の設定
- mainブランチで直接作業しないこと
- 機能追加・変更時は新しいブランチを作成してから作業する

### 変更時の注意

- 設定変更後はツールを再起動して動作確認すること
- Claude Code の設定変更（`settings.json`, hooks）は再起動が必要
- Neovim の設定変更は `:source %` またはNvim再起動で反映
