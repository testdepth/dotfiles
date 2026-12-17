#!/usr/bin/env bash
# New machine setup. Clone first, then run from the clone:
#   git clone https://github.com/testdepth/dotfiles.git ~/code/dotfiles
#   ~/code/dotfiles/scripts/bootstrap.sh
# Re-runnable: each step skips what is already done.
set -euo pipefail

export DOTFILES="${DOTFILES:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
REPO_SSH="git@github.com-personal:testdepth/dotfiles.git"
NIX_PROFILE="$HOME/.nix-profile/bin"

step() { printf '\n==> %s\n' "$*"; }
have() { command -v "$1" >/dev/null 2>&1; }
is_mac() { [[ "$(uname -s)" == Darwin ]]; }

if [[ "$DOTFILES" != "$HOME/code/dotfiles" ]]; then
  echo "warning: clone is at $DOTFILES; the APM module expects ~/code/dotfiles" >&2
fi

if is_mac; then
  step "Xcode Command Line Tools"
  if xcode-select -p >/dev/null 2>&1; then
    echo "ok"
  else
    xcode-select --install
    echo "Finish the installer dialog, then re-run this script."
    exit 1
  fi
fi

step "Nix"
if have nix || [ -x /nix/var/nix/profiles/default/bin/nix ]; then
  echo "ok"
else
  sh <(curl --proto '=https' --tlsv1.2 -L https://nixos.org/nix/install) --daemon
fi
if [ -e /nix/var/nix/profiles/default/etc/profile.d/nix-daemon.sh ]; then
  # shellcheck disable=SC1091
  . /nix/var/nix/profiles/default/etc/profile.d/nix-daemon.sh
fi
mkdir -p "$HOME/.config/nix"
if ! grep -qs '^experimental-features' "$HOME/.config/nix/nix.conf"; then
  echo "experimental-features = nix-command flakes" >>"$HOME/.config/nix/nix.conf"
fi

step "Home Manager"
bash "$DOTFILES/scripts/apply.sh" -b pre-dotfiles
export PATH="$NIX_PROFILE:$PATH"

if is_mac; then
  step "Homebrew"
  if [ ! -x /opt/homebrew/bin/brew ]; then
    NONINTERACTIVE=1 /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
  fi
  eval "$(/opt/homebrew/bin/brew shellenv)"

  step "Brewfile taps (tapped and trusted so their formulae can load)"
  while read -r tap; do
    brew tap "$tap"
    brew trust --tap "$tap" || echo "warning: could not trust $tap" >&2
  done < <(sed -nE 's/^tap "([^"]+)".*/\1/p' "$DOTFILES/Brewfile")

  step "Brewfile"
  if ! brew bundle --file "$DOTFILES/Brewfile"; then
    echo "warning: some Brewfile entries failed; fix and re-run: brew bundle --file $DOTFILES/Brewfile" >&2
  fi

  step "Rebuild Home Manager now that Homebrew tools exist (APM step)"
  bash "$DOTFILES/scripts/apply.sh"
fi

step "Tools outside Nix and Homebrew"
bash "$DOTFILES/scripts/post-install.sh"

if is_mac; then
  step "Login shell"
  fish_path="$NIX_PROFILE/fish"
  if [[ "$(dscl . -read "/Users/$USER" UserShell 2>/dev/null)" == *"$fish_path" ]]; then
    echo "ok"
  else
    # Managed Macs may refuse sudo for programs outside the system folders (Nix, Homebrew),
    # so use the system tee. Ghostty starts fish either way.
    if { grep -qxF "$fish_path" /etc/shells || echo "$fish_path" | sudo /usr/bin/tee -a /etc/shells >/dev/null; } &&
      chsh -s "$fish_path"; then
      echo "login shell → $fish_path"
    else
      echo "warning: could not make fish the login shell; add $fish_path to /etc/shells, then: chsh -s $fish_path" >&2
    fi
  fi
fi

step "Dotfiles remote"
if ssh -T -o BatchMode=yes -o ConnectTimeout=5 git@github.com-personal 2>&1 | grep -q 'successfully authenticated'; then
  git -C "$DOTFILES" remote set-url origin "$REPO_SSH"
  echo "origin → $REPO_SSH"
else
  echo "After adding the github-personal key to GitHub:"
  echo "  git -C $DOTFILES remote set-url origin $REPO_SSH"
fi

step "direnv"
(cd "$DOTFILES" && "$NIX_PROFILE/direnv" allow)

cat <<EOF

Done. Next:
  1. Copy files from the old Mac (run scripts/migration-check.sh there for the list)
  2. Sign in to the CLIs listed above and set the OpenCode MCP tokens
  3. Open Ghostty, run nvim once to install plugins
  4. Check everything: $DOTFILES/scripts/migration-check.sh --verify
EOF
