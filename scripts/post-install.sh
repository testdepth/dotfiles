#!/usr/bin/env bash
# Installs the tools that neither home-manager nor the Brewfile manage.
# Safe to re-run: every step skips what is already present.
set -euo pipefail

DOTFILES="${DOTFILES:-$HOME/code/dotfiles}"
export NPM_CONFIG_PREFIX="$HOME/.npm-global"
export PATH="$HOME/.local/bin:$NPM_CONFIG_PREFIX/bin:$HOME/.opencode/bin:$HOME/.dotnet/tools:$HOME/.nix-profile/bin:/opt/homebrew/bin:$PATH"

step() { printf '\n==> %s\n' "$*"; }
have() { command -v "$1" >/dev/null 2>&1; }
ensure() {
  local bin="$1"
  shift
  if have "$bin"; then
    echo "ok       $bin"
  else
    echo "install  $bin"
    "$@"
  fi
}
interactive() { [ -t 0 ] && [ -t 1 ]; }

step "Native installers"
ensure claude bash -c 'curl -fsSL https://claude.ai/install.sh | bash'
ensure opencode bash -c 'curl -fsSL https://opencode.ai/install | bash'
ensure cursor-agent bash -c 'curl -fsS https://cursor.com/install | bash'
ensure poetry bash -c 'curl -sSL https://install.python-poetry.org | python3 -'

step "uv and pipx tools"
ensure keyring uv tool install keyring --with keyrings-google-artifactregistry-auth
ensure omnigent uv tool install 'omnigent[copilot]'
if have pipx; then
  ensure whisper pipx install openai-whisper
else
  echo "skip     pipx missing (run brew bundle first)"
fi

step "npm globals"
mkdir -p "$NPM_CONFIG_PREFIX"
npm_globals=(
  @fission-ai/openspec
  @microsoft/teams.cli
  @microsoft/m365agentsplayground
  pptxgenjs
  react
  react-dom
  react-icons
  sharp
)
missing=()
for pkg in "${npm_globals[@]}"; do
  [ -d "$NPM_CONFIG_PREFIX/lib/node_modules/$pkg" ] || missing+=("$pkg")
done
if ((${#missing[@]})); then
  npm install -g "${missing[@]}"
else
  echo "ok       ${#npm_globals[@]} packages"
fi

step "dotnet tools"
if have dotnet; then
  ensure a365 dotnet tool install -g microsoft.agents.a365.devtools.cli
else
  echo "skip     dotnet missing (run brew bundle first)"
fi

step "Claude Code MCP servers"
if have claude; then
  if claude mcp get nvim-coach >/dev/null 2>&1; then
    echo "ok       nvim-coach"
  else
    (cd "$DOTFILES/config/claude/nvim-coach" && npm install --silent --no-audit --no-fund)
    claude mcp add --scope user nvim-coach -- node "$DOTFILES/config/claude/nvim-coach/index.js"
  fi
  if claude mcp get chrome-devtools >/dev/null 2>&1; then
    echo "ok       chrome-devtools"
  else
    claude mcp add --scope user chrome-devtools -- npx chrome-devtools-mcp@latest
  fi
else
  echo "skip     claude missing"
fi

step "Work git identity"
work_config="$HOME/.config/git/work.gitconfig"
if [ -f "$work_config" ]; then
  echo "ok       $work_config"
elif interactive; then
  read -rp "Work git email (blank to skip): " work_email
  if [ -n "$work_email" ]; then
    git config --file "$work_config" user.name "$(git config --global user.name)"
    git config --file "$work_config" user.email "$work_email"
    echo "created  $work_config"
  fi
else
  echo "todo     create $work_config with [user] name/email"
fi

step "SSH keys"
new_keys=()
for key in github-personal github-apc github-rb; do
  if [ -f "$HOME/.ssh/$key" ]; then
    echo "ok       ~/.ssh/$key"
  elif interactive; then
    mkdir -p "$HOME/.ssh" && chmod 700 "$HOME/.ssh"
    ssh-keygen -t ed25519 -f "$HOME/.ssh/$key" -C "$key@$(hostname -s)"
    new_keys+=("$key")
  else
    echo "todo     generate ~/.ssh/$key"
  fi
done
if ((${#new_keys[@]})); then
  echo
  echo "Add each new public key to its GitHub account (Settings → SSH keys):"
  for key in "${new_keys[@]}"; do
    echo "  $key: $(cat "$HOME/.ssh/$key.pub")"
  done
fi

step "Still manual"
cat <<'EOF'
  - OpenCode MCP tokens:  set -Ux GITHUB_IT_MCP_TOKEN …; set -Ux GITHUB_APC_MCP_TOKEN …
  - Sign in:  gh auth login · gcloud auth login && gcloud auth application-default login
              az login · aws configure sso · docker login · opencode auth login
  - Apps not in the Brewfile: Docker Desktop, Chrome (Self Service), fp (Fiberplane),
    App Store apps (MiniPlay, Pages, Microsoft To Do, Windows App)
  - Then run: scripts/migration-check.sh --verify
EOF
