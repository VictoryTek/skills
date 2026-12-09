#!/usr/bin/env bash
# Checks the frontmatter of every skills/<name>/SKILL.md.
# Usage: check-skills.sh [repo root]. Exit 1 if any skill is wrong.
root="${1:-$(cd "$(dirname "$0")/.." && pwd)}"
[ -d "$root/skills" ] || { echo "$root: no skills/ directory"; exit 1; }
fails=0
fail() { echo "$1: $2"; fails=$((fails + 1)); }

# The lines between the opening "---" (line 1) and the closing one. Fails without both.
frontmatter() {
  awk '{ sub(/\r$/, "") }
       NR == 1 { if ($0 != "---") exit 1; next }
       $0 == "---" { closed = 1; exit }
       { print }
       END { exit !closed }' "$1"
}

# value <key>: the key's value from frontmatter on stdin, without quotes or comments.
# With nothing, ">" or "|" after the key, it is the indented text below it.
value() {
  awk -v key="$1" '
    block { if ($0 !~ /^([ \t]|$)/) exit; sub(/^[ \t]+/, ""); v = v $0; next }
    index($0, key ":") == 1 {
      v = substr($0, length(key) + 2); sub(/^[ \t]+/, "", v); sub(/[ \t]+$/, "", v)
      q = substr(v, 1, 1)
      if ((q == "\"" || q == "\047") && (end = index(substr(v, 2), q))) { v = substr(v, 2, end - 1); exit }
      sub(/(^|[ \t]+)#.*$/, "", v)
      if (v == "" || v ~ /^[>|][-+0-9]*$/) { v = ""; block = 1; next }
      exit
    }
    END { print v }'
}

for file in "$root"/skills/*/SKILL.md; do
  [ -e "$file" ] || continue
  folder="$(basename "$(dirname "$file")")"
  path="skills/$folder/SKILL.md"
  meta="$(frontmatter "$file")" || { fail "$path" "no frontmatter between '---' lines"; continue; }
  name="$(value name <<<"$meta")"
  [ "$name" = "$folder" ] || fail "$path" "name '$name' does not match folder '$folder'"
  [ -n "$(value description <<<"$meta")" ] || fail "$path" "empty description"
done

[ "$fails" -eq 0 ]
