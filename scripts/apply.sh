#!/usr/bin/env bash
set -euo pipefail

REPO="${DOTFILES:-$HOME/code/dotfiles}"
if [[ ! -f "$REPO/flake.nix" ]]; then
  echo "error: no flake at $REPO — set DOTFILES to your dotfiles clone" >&2
  exit 1
fi
cd "$REPO"

resolve_config() {
  local configs candidate
  configs="$(nix eval --json .#homeConfigurations --apply builtins.attrNames)"
  for candidate in "$(hostname -s)" "$USER"; do
    if [[ "$configs" == *"\"$candidate\""* ]]; then
      echo "$candidate"
      return
    fi
  done
  echo macbook
}

CONFIG="${1:-$(resolve_config)}"
shift || true
echo "Applying home-manager configuration '$CONFIG' from $REPO..."
exec nix run home-manager -- switch --flake ".#$CONFIG" "$@"
