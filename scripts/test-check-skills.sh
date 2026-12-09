#!/usr/bin/env bash
# Tests check-skills.sh through its command line, on throwaway fixture repos.
here="$(cd "$(dirname "$0")" && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
fails=0
n=0

# fixture: a new empty repo root in $root
fixture() { n=$((n + 1)); root="$tmp/$n"; mkdir -p "$root/skills"; }
# skill <folder> <SKILL.md text, with \n escapes>
skill() { mkdir -p "$root/skills/$1"; printf '%b' "$2" >"$root/skills/$1/SKILL.md"; }
# expect <label> <exit code> [text the output must contain]
expect() {
  local out rc
  out="$(bash "$here/check-skills.sh" "$root" 2>&1)"; rc=$?
  if [ "$rc" -eq "$2" ] && [[ $out == *"${3-}"* ]]; then
    echo "ok   $1"
  else
    echo "FAIL $1 (exit $rc, wanted $2 and '${3-}')"; printf '%s\n' "$out"; fails=$((fails + 1))
  fi
}

fixture; skill demo '---\nname: demo\ndescription: Does a thing.\n---\n\n# demo\n'
expect "valid skill passes" 0

fixture; skill demo '---\nname: other\ndescription: x\n---\n'
expect "name differs from folder" 1 "skills/demo/SKILL.md: name 'other' does not match folder 'demo'"

fixture; skill demo '# demo\nname: demo\ndescription: x\n'
expect "no frontmatter" 1 "no frontmatter"

fixture; skill demo '---\nname: demo\ndescription: x\n'
expect "frontmatter never closed" 1 "no frontmatter"

fixture; skill demo '---\ndescription: x\n---\n\nname: demo\n'
expect "name only in the body" 1 "name '' does not match"

fixture; skill demo '---\nname: demo\n---\n\ndescription: x\n'
expect "missing description" 1 "empty description"

fixture; skill demo '---\nname: demo\ndescription:   \n---\n'
expect "blank description" 1 "empty description"

fixture; skill demo '---\nname: demo\ndescription: ""\n---\n'
expect "empty quoted description" 1 "empty description"

fixture; skill demo '---\nname: demo\ndescription: >-\n  Folded over\n  two lines.\n---\n'
expect "block description passes" 0

fixture; skill demo '---\nname: demo\ndescription: >-\n---\n'
expect "block description with no text" 1 "empty description"

fixture; skill demo '---\nname: "demo"\ndescription: x\n---\n'
expect "double-quoted name passes" 0

fixture; skill demo "---\nname: 'demo'\ndescription: x\n---\n"
expect "single-quoted name passes" 0

fixture; skill demo '---\nname: demo # the folder\ndescription: x\n---\n'
expect "comment after name passes" 0

fixture; skill demo '---\nname: demo\ndescription: # TODO\n---\n'
expect "comment-only description" 1 "empty description"

fixture; skill demo '---\nname: "demo" # the folder\ndescription: x\n---\n'
expect "comment after quoted name passes" 0

fixture; skill demo '---\nname: demo\ndescription: "" # TODO\n---\n'
expect "comment after empty quoted description" 1 "empty description"

fixture; skill demo '---\nname: demo\ndescription:\n  Wrapped below\n  its key.\n---\n'
expect "description on the following lines passes" 0

fixture; skill demo '---\r\nname: demo\r\ndescription: x\r\n---\r\n'
expect "CRLF line endings pass" 0

fixture; mkdir -p "$root/skills/notes"; echo hi >"$root/skills/notes/README.md"
expect "folder without SKILL.md is ignored" 0

fixture; skill one '---\nname: x\ndescription: x\n---\n'; skill two '---\nname: two\n---\n'
expect "reports every failing skill (first)" 1 "skills/one/SKILL.md"
expect "reports every failing skill (second)" 1 "skills/two/SKILL.md"

fixture; rmdir "$root/skills"
expect "no skills directory" 1 "no skills/ directory"

[ "$fails" -eq 0 ] || { echo "$fails failed"; exit 1; }
