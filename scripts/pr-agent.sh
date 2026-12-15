#!/usr/bin/env bash
set -euo pipefail

PR_AGENT_VERSION="${PR_AGENT_VERSION:-0.50.0}"
VENV="${PR_AGENT_VENV:-$HOME/.local/share/pr-agent-venv}"
VERSION_FILE="$VENV/.pr-agent-version"

pr_agent_default() {
  if [ -z "${!1:-}" ]; then
    export "$1=$2"
  fi
}

ensure_venv() {
  local installed=""
  if [ -f "$VERSION_FILE" ]; then
    installed="$(cat "$VERSION_FILE" 2>/dev/null || true)"
  fi
  if [ "$installed" = "$PR_AGENT_VERSION" ] && [ -x "$VENV/bin/pr-agent" ]; then
    return 0
  fi

  if ! command -v uv >/dev/null 2>&1; then
    echo "error: uv is required to install pr-agent into $VENV" >&2
    exit 1
  fi

  echo "Installing pr-agent[github]==${PR_AGENT_VERSION} into ${VENV}..." >&2
  local staging="${VENV}.new"
  rm -rf "$staging"
  uv venv --python ">=3.12,<3.14" --relocatable "$staging" >&2
  uv pip install --python "$staging/bin/python" "pr-agent[github]==${PR_AGENT_VERSION}" >&2

  if ! "$staging/bin/pr-agent" --help >/dev/null 2>&1; then
    rm -rf "$staging"
    echo "error: staged pr-agent failed smoke check" >&2
    exit 1
  fi

  printf '%s\n' "$PR_AGENT_VERSION" > "$staging/.pr-agent-version"
  rm -rf "$VENV"
  mv "$staging" "$VENV"
}

resolve_copilot_token() {
  if [ -n "${GITHUB_COPILOT_TOKEN:-}" ]; then
    printf '%s' "$GITHUB_COPILOT_TOKEN"
    return 0
  fi

  local auth_file="${XDG_DATA_HOME:-$HOME/.local/share}/opencode/auth.json"
  if [ -f "$auth_file" ]; then
    "$VENV/bin/python" - "$auth_file" <<'PY' 2>/dev/null || true
import json, sys
data = json.load(open(sys.argv[1]))
token = (data.get("github-copilot") or {}).get("access") or ""
if token:
    sys.stdout.write(token)
PY
  fi
}

ensure_venv

pr_url_value=""
prev=""
for arg in "$@"; do
  case "$arg" in
    --pr_url) prev="pr_url" ;;
    --pr_url=*) pr_url_value="${arg#--pr_url=}"; prev="" ;;
    *)
      if [ "$prev" = "pr_url" ]; then
        pr_url_value="$arg"
      fi
      prev=""
      ;;
  esac
done

if [ -z "${GITHUB__USER_TOKEN:-}" ]; then
  github_token=""
  case "$pr_url_value" in
    *github.com/pro-cycling/*)
      if [ -n "${PROCYCLING_GITHUB_TOKEN:-}" ]; then
        github_token="$PROCYCLING_GITHUB_TOKEN"
      else
        echo "warning: PROCYCLING_GITHUB_TOKEN is not set - falling back to default GitHub token" >&2
      fi
      ;;
  esac
  if [ -z "$github_token" ]; then
    github_token="${GITHUB_TOKEN:-}"
  fi
  if [ -z "$github_token" ] && command -v gh >/dev/null 2>&1; then
    github_token="$(gh auth token 2>/dev/null || true)"
  fi
  if [ -n "$github_token" ]; then
    export GITHUB__USER_TOKEN="$github_token"
  else
    echo "warning: no GitHub token resolved - GitHub-backed commands (--pr_url) will fail" >&2
  fi
fi

if [ -z "${OPENAI__KEY:-}" ]; then
  copilot_token="$(resolve_copilot_token)"
  if [ -n "$copilot_token" ]; then
    export OPENAI__KEY="$copilot_token"
  else
    echo "warning: no GitHub Copilot token found (checked GITHUB_COPILOT_TOKEN and ~/.local/share/opencode/auth.json)" >&2
  fi
fi

pr_agent_default OPENAI__API_BASE "https://api.githubcopilot.com"
pr_agent_default CONFIG__MODEL "openai/claude-sonnet-5.5"
pr_agent_default CONFIG__FALLBACK_MODELS '["openai/gemini-4-neon"]'
pr_agent_default CONFIG__AI_TIMEOUT "120"
pr_agent_default CONFIG__RETRY_SAME_MODEL_ON_TIMEOUT "false"
pr_agent_default CONFIG__MAX_MODEL_TOKENS "128000"
pr_agent_default CONFIG__CUSTOM_MODEL_MAX_TOKENS "128000"

case "${OPENAI__API_BASE:-}" in
  *githubcopilot.com*)
    pr_agent_default LITELLM__EXTRA_HEADERS '{"Copilot-Integration-Id":"vscode-chat","Editor-Version":"vscode/1.95.0","Editor-Plugin-Version":"copilot-chat/0.26.7","Openai-Intent":"conversation-panel","X-Initiator":"user"}'
    ;;
esac

pr_agent_default LITELLM_LOCAL_MODEL_COST_MAP "True"

exec "$VENV/bin/pr-agent" "$@"
