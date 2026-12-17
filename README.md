# Mark's Dotfiles

Reproducible macOS setup with **Nix**, **home-manager** and **devenv**, plus a **Brewfile** for the things Nix doesn't cover.

| Layer | Manages | Entry point |
|-------|---------|-------------|
| home-manager | shell, git, SSH aliases, Ghostty, Neovim, CLI tools, AI tool configs | `apply` |
| Homebrew | cloud CLIs, languages, GUI apps, fonts | `Brewfile` |
| post-install | native installers, uv/pipx/npm/dotnet tools, Claude MCP servers, keys | `scripts/post-install.sh` |

The clone always lives at **`~/code/dotfiles`**: the APM module and the work git identity rules rely on it.

## New Mac

### 1. On the old Mac

```bash
~/code/dotfiles/scripts/migration-check.sh
```

This lists repos with uncommitted, stashed or unpushed work (and gitignored `.env`/`.envrc` files), the files worth copying, and the credentials to recreate instead of copying. Push or save what matters. To copy `~/code` over the network later, enable **System Settings → General → Sharing → Remote Login**.

### 2. On the new Mac

Sign in and let IT/Company Portal finish first, and sign in to the App Store so `brew bundle` can install the App Store apps. You need admin rights (Nix and Homebrew use `sudo`). Keep the same user name as on the old Mac if you can: git worktrees, Claude Code project memory and direnv's allow list store full paths. Then:

```bash
xcode-select --install
```

```bash
git clone https://github.com/testdepth/dotfiles.git ~/code/dotfiles
```

```bash
~/code/dotfiles/scripts/bootstrap.sh
```

`bootstrap.sh` is safe to re-run. It:

1. installs Nix (official multi-user installer) and enables flakes
2. runs `apply` (home-manager), backing up conflicting files as `*.pre-dotfiles`
3. installs Homebrew, trusts the Brewfile's taps, runs `brew bundle`
4. runs `post-install.sh`: Claude Code, OpenCode, cursor-agent, poetry, uv/pipx/npm/dotnet tools, Claude MCP servers, the work git identity (asks for the email) and **new SSH keys** (`~/.ssh/github-{personal,apc,rb}`, public keys printed at the end)
5. sets fish as the login shell, switches this repo's remote to SSH once the personal key works, runs `direnv allow`

If `brew bundle` stops at "already an App at …" because IT installed that app first, run `brew install --cask --adopt <cask>`, or move the app to the Trash and run `brew bundle` again.

### 3. Finish by hand

- Add each new public key to its GitHub account
- Copy from the old Mac: the `rsync` command and file list that `migration-check.sh` printed (`~/code`, `~/.agents/skills`, `~/.claude/projects`, `~/.config/git/work.gitconfig`, `~/.dbt/profiles.yml`, `~/.kube/config`, fish history, direnv's allow list, fonts installed by hand, …). Skip Desktop and Documents if iCloud syncs them
- Sign in: `gh auth login`, `gcloud auth login`, `gcloud auth application-default login`, `az login`, `aws configure sso`, `docker login`, `opencode auth login`
- OpenCode MCP tokens: create new ones, then `set -Ux GITHUB_IT_MCP_TOKEN …` and `set -Ux GITHUB_APC_MCP_TOKEN …`
- Apps outside the Brewfile: Docker Desktop and Chrome (Self Service), fp (Fiberplane), Pages (App Store). Intel-only apps need Rosetta: `softwareupdate --install-rosetta`
- Open Ghostty, run `nvim` once to install plugins

Then check:

```bash
~/code/dotfiles/scripts/migration-check.sh --verify
```

### 4. Before wiping the old Mac

Give it a couple of weeks of use on the new Mac first. Then, on the old one:

- Export what rsync doesn't carry: Homebrew databases (e.g. `pg_dumpall`), Docker volumes, launchd jobs you still need. `migration-check.sh` lists them under "Not carried by rsync"
- Revoke the old Mac's SSH keys on each GitHub account, and any tokens it stored
- Sign out of iCloud and turn off Find My, so Activation Lock doesn't block whoever reuses the Mac

## Daily use

```bash
apply                 # home-manager switch; picks the config by hostname, then $USER, else macbook
apply shark           # a specific config
apply -b backup       # back up files that are in the way
brew bundle --file ~/code/dotfiles/Brewfile
```

Inside the repo (devenv shell): `update` (flake inputs), `fmt` (nixfmt). `apply-nvim` is the same as `apply`.

## Adding dotfiles

Files in `~/.config`:

```nix
xdg.configFile."app/config.toml".source = ./config/app/config.toml;
```

Files in `~`:

```nix
home.file.".somerc".source = ./.somerc;
```

Then `git add` the new files (flakes only see tracked files) and run `apply`.

Configs that tools rewrite themselves (Claude, Cursor, pi, OpenCode settings) are **copied when missing** instead of symlinked, so local edits survive `apply`. Update the repo copy when you want a change to reach new machines.

**This repo is public.** Keep tokens, work emails and internal details out of it: use `{env:VAR}` placeholders or local files like `~/.config/git/work.gitconfig`.

## Structure

```
~/code/dotfiles/
├── flake.nix              # home-manager configs + devenv shell
├── home.nix               # base config shared by all hosts
├── devenv.nix             # repo dev shell (apply, update, fmt)
├── Brewfile               # Homebrew taps, formulae, casks
├── hosts/                 # per-machine overrides
├── modules/
│   ├── shell/fish.nix     # fish, direnv, fzf, zoxide
│   ├── git/               # git, delta, gh, lazygit, work identity rules
│   ├── ssh/               # GitHub identity aliases
│   ├── terminal/ghostty.nix
│   └── cli/               # claude, cursor, pi, opencode, apm, pr-agent
├── config/                # files linked or copied by the modules
│   ├── nvim/              # LazyVim
│   ├── claude/            # global settings, nvim-coach MCP server
│   ├── opencode/  pi/  cursor/
├── agent-config/          # APM package: skills and agents for all AI tools
└── scripts/
    ├── bootstrap.sh       # new machine
    ├── post-install.sh    # tools outside Nix and Homebrew
    ├── migration-check.sh # old Mac audit / new Mac verify
    └── apply.sh           # the apply command
```

## Configurations

| Configuration | Machine |
|---------------|---------|
| `macbook` | Apple Silicon Mac, user `matkins1` (default) |
| `shark` | Apple Silicon Mac, user `shark` |
| `gerald` | Apple Silicon Mac, user `gerald` |
| `openclaw` | Apple Silicon Mac, service user `geraldbot` |
| `linux` | Linux x86_64 |

Intel Macs are not supported: nixpkgs 26.11 dropped `x86_64-darwin`.

## Workflow: Claude Code + Neovim + Ghostty

Based on the [Claude Code + Neovim workflow](https://danielmiessler.com/blog/replacing-cursor-with-neovim-claude-code).

```
+------------------+------------------+
|   Claude Code    |     Neovim       |
+------------------+------------------+
|              Shell                  |
+-------------------------------------+
```

| Ghostty | Action |
|---------|--------|
| `Cmd+D` | split right |
| `Cmd+Shift+D` | split down |
| `Cmd+Option+Arrows` | move between panes |
| `Cmd+Ctrl+H/J/K/L` | resize |
| `Cmd+=` | equalize |
| `Cmd+W` | close pane |

Inside Neovim, `Ctrl+H/J/K/L` moves between splits. See [cheatsheet.md](cheatsheet.md).

## Credits

- [LazyVim](https://www.lazyvim.org/)
- [Daniel Miessler's workflow](https://danielmiessler.com/blog/replacing-cursor-with-neovim-claude-code)
- [dejanr/dotfiles](https://github.com/dejanr/dotfiles) for structure ideas
