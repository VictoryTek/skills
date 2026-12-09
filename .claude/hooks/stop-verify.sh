#!/usr/bin/env bash
# Stop hook: run the fast verify command; a failure blocks the stop (exit 2).
input=$(cat)
# Already continuing because of this hook: do not loop.
if printf '%s' "$input" | grep -Eq '"stop_hook_active"[[:space:]]*:[[:space:]]*true'; then
  exit 0
fi
cd "${CLAUDE_PROJECT_DIR:-.}" || exit 0
if ! out=$(timeout 5m bash -c 'bash scripts/test-check-skills.sh && bash scripts/check-skills.sh' 2>&1); then
  printf 'Fast verify failed:\n%s\n' "$out" >&2
  exit 2
fi
