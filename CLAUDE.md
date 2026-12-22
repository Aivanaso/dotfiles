# CLAUDE.md

Guidance for Claude Code when working in this repository.

## What this is

Personal dotfiles: shell configuration, machine setup and the AI assistant's configuration.
The repository is public: personal data, machine-specific paths and secrets stay out of it.

- **scripts/** — installers, one per area
- **shell/** — the runtime shell configuration; these files are sourced, never executed
- **claude/** — Claude Code configuration: global instructions, permissions, output style and the personal assistant's skills
- **git/** — global git configuration
- **config/** — application configs (Starship, Kitty, Plymouth)
- **Makefile** — one target per installer
- **docs/arquitectura.md** — the detail of every file: what it does, why, and its edge cases

## Commands

```bash
# Install everything (packages, tools, configs, symlinks)
make all

# Or run individual targets
make packages    # System packages + Docker + Starship
make fonts       # JetBrains Mono Nerd Font
make source      # FZF + FNM + Kitty from source (FNM/Kitty opt-in)
make claude      # Claude Code config
make recovery    # OOM protection: zram, earlyoom, sysrq, swappiness
make git         # Symlink .gitconfig + gitignore.global
make starship    # Symlink starship.toml
make shell       # Install the single shell/index.sh source line in ~/.bashrc
make kitty       # Symlink Kitty config (opt-in — install the binary first via `make source`)
make plymouth    # Install the puerta-enana Plymouth boot theme (opt-in, needs sudo, does not activate it)
make local       # Create ~/.dotfiles.local from the template (never overwrites an existing one)
make help        # List all targets
```

`kitty`, `plymouth` and `recovery` are opt-in: `make all` leaves them out.

## Before changing a file

Read its section in `docs/arquitectura.md`: it holds the decisions and edge cases the code alone
does not explain. When the change alters what that section says, update it in the same commit.

## Conventions

- Bash, not POSIX sh: `[[ ]]` and `set -e` are expected
- Installers are idempotent, and take a timestamped backup before overwriting a file of the user's
- User-facing output uses the colour variables (`$GREEN`, `$YELLOW`, `$RED`, `$NC`) and emojis
- Comments in Spanish or English
- A new shell function goes in `shell/functions.sh`: validation → action → cleanup, a descriptive
  error message, exit code 1 on error and 0 on success
- There is no test suite. Check a change with `bash -n <file>` and by running the installer
  against a throwaway `HOME` or its own override variable (`DOTFILES_RC`, `DOTFILES_LOCAL`)

## Boundaries

- Per-machine values are never versioned. Shell ones go in `~/.dotfiles.local`; the Brain's path
  is the `- Brain:` line of `~/.claude/CLAUDE.md`
- `claude/` holds how the assistant behaves. The user's notes live in the Brain, outside this repo
- ai-team lives in its own repository and installs its own skills; `install_skills` here touches
  only the skill directories this repository ships

## Git

- Main branch: `main`. Remote: `git@github.com:Aivanaso/dotfiles.git`
- Conventional Commits (`feat:`, `fix:`, `refactor:`, `docs:`, `test:`, `chore:`), with the area as
  scope (`claude`, `shell`, `kitty`, `fonts`, `docs`…), written in Spanish like the rest of the history
