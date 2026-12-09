#!/usr/bin/env bash
# Tests .claude/hooks/guard-git.sh through its stdin JSON, on a throwaway repo.
here="$(cd "$(dirname "$0")" && pwd)"
guard="$here/../.claude/hooks/guard-git.sh"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
git init -q -b main "$tmp/r" && git -C "$tmp/r" -c user.name=t -c user.email=t@t commit -q --allow-empty -m init
fails=0

# run_guard <branch> <command>: exit code of the guard with the repo on <branch>
run_guard() {
  git -C "$tmp/r" switch -q "$1" 2>/dev/null || git -C "$tmp/r" switch -qc "$1"
  python3 -I -c 'import json,sys; print(json.dumps({"tool_input":{"command":sys.argv[1]},"cwd":sys.argv[2]}))' "$2" "$tmp/r" \
    | CLAUDE_PROJECT_DIR="$tmp/r" bash "$guard" >/dev/null 2>&1
}
# expect <label> <branch> <blocked|allowed> <command>
expect() {
  local rc want=0; run_guard "$2" "$4"; rc=$?
  [ "$3" = blocked ] && want=2
  if [ "$rc" -eq "$want" ]; then echo "ok   $1"; else echo "FAIL $1 (exit $rc, wanted $want)"; fails=$((fails + 1)); fi
}

expect "find -exec commit on main"       main blocked 'find . -maxdepth 0 -exec git commit -m x \;'
expect "find -execdir commit on main"    main blocked 'find . -maxdepth 0 -execdir git commit -m x \;'
expect "find -ok commit on main"         main blocked 'find . -ok git commit -m x \;'
expect "find -exec sh -c commit"         main blocked "find . -exec sh -c 'git commit -m x' \;"
expect "find -exec force push"           feat blocked 'find . -maxdepth 0 -exec git push --force \;'
expect "find -exec echo is fine"         main allowed 'find . -maxdepth 0 -exec echo hi \;'
expect "watch commit on main"            main blocked 'watch -n 5 git commit -m x'
expect "watch echo is fine"              main allowed 'watch -n 5 echo hi'
expect "parallel commit on main"         main blocked 'parallel -j2 git commit -m x ::: a b'
expect "parallel from stdin"             main blocked 'echo "git commit -m x" | parallel'
expect "parallel -l 2 commit"               main blocked 'parallel -l 2 git commit -m x ::: a'
expect "parallel --max-lines commit"        main blocked 'parallel --max-lines git commit -m x ::: a'
expect "parallel -M and -l commit"         main blocked 'parallel -M -l git commit -m x ::: a'
expect "parallel inline commands"          main blocked "parallel ::: 'git commit -m x'"
expect "watch -x sh -c commit"           main blocked "watch -x sh -c 'git commit -m x'"
expect "watch -x echo is fine"           main allowed 'watch -n 5 -x echo git commit'
expect "watch -s dir commit"              main blocked 'watch -s . git commit -m x'
expect "parallel echo is fine"           main allowed 'parallel echo ::: git commit'
expect "busybox sh -c commit on main"    main blocked "busybox sh -c 'git commit -m x'"
expect "busybox echo is fine"            main allowed 'busybox echo hi'
expect "ssh is another machine"          main allowed 'ssh host git commit -m x'

expect "switch -c then commit"           main allowed 'git switch -c x1 && git commit -m y'
expect "switch -qc, add, commit"         main allowed 'git switch -qc x2 && git add -A && git commit -qm "a message"'
expect "checkout -qb then commit"        main allowed 'git checkout -qb x3 && git commit -m y'
expect "heredoc message"                 main allowed $'git switch -c x4 && git commit -m "$(cat <<\'EOF\'\nit\'s; a || b\nEOF\n)"'
expect "single-quoted symbols"           main allowed "git switch -c x5 && git commit -m 'a && b; \$(c)'"
expect "switch -qc main then commit"     feat blocked 'git switch -qc main && git commit -m y'
expect "switch -q main then commit"      feat blocked 'git switch -q main && git commit -m y'
expect "switch ; commit"                 main blocked 'git switch -c x6; git commit -m y'
expect "switch || commit"                main blocked 'git switch -c x7 || git commit -m y'
expect "commit || commit"                main blocked 'git switch -c x8 && git commit -m a || git commit -m b'
expect "newline commit"                  main blocked $'git switch -c x9 && git commit -m a\ngit commit -m b'
expect "substitution in message"         main blocked 'git switch -c y1 && git commit -m "$(git switch -q @{-1})"'
expect "rebase in between"               main blocked 'git switch -c y2 && git rebase HEAD main && git commit -m y'
expect "parentheses"                     main blocked 'git switch -c y3 && (git switch -q @{-1}) && git commit -m y'
expect "text after the heredoc"          main blocked $'git switch -c y4 && git commit -m "$(cat <<\'EOF\'\nm\nEOF\n)"; git commit -m b'
expect "commit on main stays blocked"    main blocked 'git commit -m y'

[ "$fails" -eq 0 ] || { echo "$fails failed"; exit 1; }
