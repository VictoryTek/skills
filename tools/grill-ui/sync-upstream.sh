#!/usr/bin/env bash
# Refresh skills/grill-ui/ui/ from jasonku09/grill-with-ui (MIT), then re-apply the overlay.
# usage: tools/grill-ui/sync-upstream.sh [git-ref]      (default: main)
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
ui="$here/../../skills/grill-ui/ui"
ref="${1:-main}"
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
git clone --quiet https://github.com/jasonku09/grill-with-ui.git "$tmp/up"
git -C "$tmp/up" checkout --quiet "$ref"
# A symlink upstream would make cp pull in a file from this machine.
for f in server.mjs page.html markdown.mjs LICENSE; do
  [ -f "$tmp/up/$f" ] && [ ! -L "$tmp/up/$f" ] || { echo "upstream $f is not a regular file" >&2; exit 1; }
done
mkdir -p "$tmp/new"
cp "$tmp/up/server.mjs" "$tmp/up/page.html" "$tmp/up/markdown.mjs" "$tmp/new/"
node "$here/apply-overlay.mjs" "$tmp/new"      # fails loudly if upstream moved a patch point
cp "$tmp/new/"* "$ui/"
cp "$tmp/up/LICENSE" "$ui/LICENSE.grill-with-ui"
git -C "$tmp/up" rev-parse HEAD > "$ui/UPSTREAM_COMMIT"
echo "ui/ now at upstream $(cat "$ui/UPSTREAM_COMMIT")"
