#!/usr/bin/env bash
# Old Mac:  migration-check.sh [code-dir]   → work that is not on a remote, files to copy
# New Mac:  migration-check.sh --verify      → tools, sign-ins and copied files
# Prints names, counts and sizes only, never file contents.
# shellcheck disable=SC2088 # "~/…" is display text, not a path to expand
set -euo pipefail

CODE_DIR="$HOME/code"
DOTFILES="$(cd "$(dirname "$0")/.." && pwd)"
MODE=audit
for arg in "$@"; do
  case "$arg" in
    --verify) MODE=verify ;;
    -h | --help)
      sed -n '2,4p' "$0"
      exit 0
      ;;
    *) CODE_DIR="$arg" ;;
  esac
done

COPY_PATHS=(
  .config/git/work.gitconfig
  .agents/skills
  .claude/projects
  .config/nvim/lazy-lock.json
  .local/share/fish/fish_history
  .local/share/direnv/allow
  .dbt/profiles.yml
  .kube/config
  .snowflake
  .bigqueryrc
  .boto
  .aws/config
  Library/DBeaverData/workspace6/General/Scripts
  Library/DBeaverData/workspace6/General/.dbeaver/data-sources.json
  Desktop
  Documents
  data
)
REAUTH_PATHS=(
  .ssh/github-personal
  .ssh/github-apc
  .ssh/github-rb
  .ssh/infra_modules_deploy_key
  .config/gh/hosts.yml
  .config/gcloud
  .azure
  .aws/credentials
  .docker/config.json
  .npmrc
  .mcp-auth
  .local/share/opencode/auth.json
  Library/DBeaverData/workspace6/General/.dbeaver/credentials-config.json
)

section() { printf '\n== %s ==\n' "$*"; }
size_of() { du -sh "$1" 2>/dev/null | cut -f1; }

audit_repos() {
  section "Repos in $CODE_DIR with work not on a remote"
  printf '%-60s %7s %6s %6s %5s  %s\n' REPO LOCAL STASH DIRTY ENV REMOTE
  local at_risk=0 total=0 gitpath repo dirty stash local_commits env_files remote
  while IFS= read -r gitpath; do
    repo="${gitpath%/.git}"
    total=$((total + 1))
    dirty=$(git -C "$repo" status --porcelain 2>/dev/null | wc -l | tr -d ' ')
    env_files=$(git -C "$repo" ls-files --others --ignored --exclude-standard -- '.env*' '*/.env*' '.envrc' 2>/dev/null | wc -l | tr -d ' ')
    if [ -d "$gitpath" ]; then
      stash=$(git -C "$repo" stash list 2>/dev/null | wc -l | tr -d ' ')
      local_commits=$(git -C "$repo" rev-list --count --branches --not --remotes 2>/dev/null || echo "?")
      remote=$(git -C "$repo" remote | head -1)
      remote="${remote:-NONE}"
    else
      stash=- local_commits=- remote=worktree
    fi
    if [ "$dirty" != 0 ] || [ "$env_files" != 0 ] || { [ "$stash" != - ] && [ "$stash" != 0 ]; } ||
      { [ "$local_commits" != - ] && [ "$local_commits" != 0 ]; } || [ "$remote" = NONE ]; then
      at_risk=$((at_risk + 1))
      printf '%-60s %7s %6s %6s %5s  %s\n' "${repo#"$CODE_DIR"/}" "$local_commits" "$stash" "$dirty" "$env_files" "$remote"
    fi
  done < <(find "$CODE_DIR" -maxdepth 5 -name .git \( -type d -o -type f \) \
    -not -path '*/node_modules/*' -not -path '*/.devenv/*' -not -path '*/.venv/*' 2>/dev/null | sort)
  echo
  echo "$at_risk of $total repos need attention."
  echo "LOCAL = commits on local branches that no remote has (squash-merged branches show up here too)"
  echo "ENV   = gitignored .env/.envrc files: lost on re-clone, kept by the rsync below"
}

audit_files() {
  section "Copy to the new Mac (not in git)"
  local p note icloud=""
  [ -d "$HOME/Library/Mobile Documents/com~apple~CloudDocs/Desktop" ] && icloud="  (iCloud syncs it: comes back by itself, don't copy)"
  for p in "${COPY_PATHS[@]}"; do
    [ -e "$HOME/$p" ] || continue
    case "$p" in Desktop | Documents) note="$icloud" ;; *) note="" ;; esac
    printf '  %-40s %s%s\n' "~/$p" "$(size_of "$HOME/$p")" "$note"
  done
  # Fonts installed by hand: skip Home Manager's subfolder and the Brewfile's font casks
  local f fam casks cask hand=""
  casks=$(sed -n 's/^cask "font-\([^"]*\)".*/\1/p' "$DOTFILES/Brewfile" 2>/dev/null | tr -d '-')
  for f in "$HOME"/Library/Fonts/*.ttf "$HOME"/Library/Fonts/*.otf "$HOME"/Library/Fonts/*.ttc; do
    [ -f "$f" ] || continue
    fam=$(basename "$f")
    fam=${fam%%[-_.]*}
    for cask in $casks; do
      case "$(printf '%s' "$fam" | tr '[:upper:]' '[:lower:]')" in "$cask"*) continue 2 ;; esac
    done
    case " $hand " in *" $fam "*) ;; *) hand="$hand $fam" ;; esac
  done
  [ -n "$hand" ] && printf '  %-40s%s  (fonts installed by hand)\n' "~/Library/Fonts" "$hand"

  section "Not carried by rsync: export first if you need it"
  for p in /opt/homebrew/var/postgres* /opt/homebrew/var/mysql /opt/homebrew/var/redis /opt/homebrew/var/mongodb; do
    [ -d "$p" ] && printf '  %-40s %s  (Homebrew database: dump it)\n' "$p" "$(size_of "$p")"
  done
  p="$HOME/Library/Containers/com.docker.docker"
  [ -d "$p" ] && printf '  %-40s %s  (Docker Desktop images and volumes)\n' "Docker Desktop" "$(size_of "$p")"
  local agents
  agents=$(find "$HOME/Library/LaunchAgents" -maxdepth 1 -name '*.plist' 2>/dev/null | sed 's|.*/|    |' | sort)
  if [ -n "$agents" ]; then
    echo "  ~/Library/LaunchAgents: apps add their own again, recreate the rest if you still need them"
    echo "$agents"
  fi
  section "Do not copy: sign in again or generate new"
  for p in "${REAUTH_PATHS[@]}"; do
    [ -e "$HOME/$p" ] && printf '  %s\n' "~/$p"
  done
  local host
  host="$(scutil --get LocalHostName 2>/dev/null || hostname -s).local"
  section "Copy $CODE_DIR: enable Remote Login here, then run this on the new Mac"
  echo "  rsync -aH --progress --exclude node_modules --exclude .venv --exclude .devenv \\"
  echo "    --exclude .direnv --exclude __pycache__ --exclude target --exclude dist \\"
  echo "    $USER@$host:code/ ~/code/"
}

verify() {
  local failures=0 tool alias out
  ok() { printf '  ok    %s\n' "$*"; }
  bad() {
    printf '  MISS  %s\n' "$*"
    failures=$((failures + 1))
  }

  section "Tools"
  for tool in nix brew fish nvim git gh direnv apm claude opencode cursor-agent uv node \
    gcloud az aws kubectl terraform tofu; do
    if command -v "$tool" >/dev/null 2>&1; then ok "$tool"; else bad "$tool"; fi
  done

  section "GitHub SSH identities"
  for alias in github.com-personal github.com-apc github.com github.com-rb; do
    out=$(ssh -T -o BatchMode=yes -o ConnectTimeout=5 "git@$alias" 2>&1 || true)
    if [[ "$out" == *"successfully authenticated"* ]]; then ok "$alias"; else bad "$alias"; fi
  done

  section "Sign-ins"
  if gh auth status >/dev/null 2>&1; then ok gh; else bad "gh (gh auth login)"; fi
  if [ -n "$(gcloud auth list --filter=status:ACTIVE --format='value(account)' 2>/dev/null)" ]; then ok gcloud; else bad "gcloud (gcloud auth login)"; fi
  if gcloud auth application-default print-access-token >/dev/null 2>&1; then ok "gcloud ADC"; else bad "gcloud ADC (gcloud auth application-default login)"; fi
  if az account show >/dev/null 2>&1; then ok az; else bad "az (az login)"; fi

  section "Config and files"
  if [ -f "$HOME/.config/git/work.gitconfig" ]; then ok work.gitconfig; else bad "~/.config/git/work.gitconfig"; fi
  if [ -n "${GITHUB_IT_MCP_TOKEN:-}" ] && [ -n "${GITHUB_APC_MCP_TOKEN:-}" ]; then ok "OpenCode MCP tokens"; else bad "OpenCode MCP tokens (set -Ux GITHUB_IT_MCP_TOKEN / GITHUB_APC_MCP_TOKEN)"; fi
  if [ -d "$HOME/.agents/skills" ]; then ok "~/.agents/skills ($(find "$HOME/.agents/skills" -mindepth 1 -maxdepth 1 -type d | wc -l | tr -d ' '))"; else bad "~/.agents/skills (copy from old Mac)"; fi
  if [[ "$(dscl . -read "/Users/$USER" UserShell 2>/dev/null)" == *fish ]]; then ok "login shell is fish"; else bad "login shell (chsh -s \$(which fish))"; fi
  if [[ "$(git -C "$HOME/code/dotfiles" remote get-url origin 2>/dev/null)" == git@* ]]; then ok "dotfiles remote uses SSH"; else bad "dotfiles remote (git remote set-url origin git@github.com-personal:testdepth/dotfiles.git)"; fi
  if [ -d "$CODE_DIR" ]; then ok "$CODE_DIR ($(find "$CODE_DIR" -maxdepth 5 -name .git -type d 2>/dev/null | wc -l | tr -d ' ') repos)"; else bad "$CODE_DIR"; fi

  echo
  if ((failures)); then echo "$failures item(s) left."; else echo "All checks passed."; fi
}

if [ "$MODE" = verify ]; then
  verify
else
  audit_repos
  audit_files
fi
