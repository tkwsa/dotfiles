# CLAUDE.md - dotfiles repository (~/.config)

Dotfiles for my development environment, cloned as `~/.config`. Each tool's config is managed in this one Git repo.

## Directory Structure

```
~/.config/
├── claude/          # Claude Code config (settings, hooks, agents, rules, skills)
├── git/             # Git config (hooks, ignore)
├── homebrew/        # Homebrew trusted taps
├── mise/            # mise (runtime version manager) config
├── nvim/            # Neovim config (Lua)
├── tmux/            # tmux config
├── wezterm/         # WezTerm config (Lua)
├── zsh/             # Zsh config (.zshrc, .zshenv)
├── starship.toml    # Starship prompt config
├── nodemon.json     # nodemon config
└── setup.sh         # Setup script (symlinks, antigen, mise, WezTerm loader on WSL)
```

## Main Tools

- **Terminal**: WezTerm
- **Shell**: Zsh + Antigen
- **Prompt**: Starship
- **Editor**: Neovim (lazy.nvim)
- **Version Manager**: mise
- **Git TUI**: lazygit
- **AI**: Claude Code

## Language

- Write in English by default: code comments, script messages, docs, commit messages, and PRs
- Exception: Claude's instruction files under `claude/` (`AGENTS.md`, `rules/`, `skills/`, `agents/`) keep their current language
- Existing files are not translated retroactively; switch them to English when you edit them for other reasons
- `README.md` is the English source and `README.ja.md` is its Japanese translation. Update both together

## Development Workflow

### Branch Strategy

- `main`: stable config
- Do not work directly on the main branch
- Create a new branch before adding or changing anything

### Notes on Changes

- Restart the tool after changing its config to check that it works
- Claude Code config changes (`settings.json`, hooks) need a restart
- Neovim config changes take effect with `:source %` or by restarting Nvim
