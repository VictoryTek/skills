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

expect "find -exec commit on main"      main blocked 'find . -maxdepth 0 -exec git commit -m x \;'
expect "find -execdir commit on main"   main blocked 'find . -maxdepth 0 -execdir git commit -m x +'
expect "find -exec force push"          feat blocked 'find . -maxdepth 0 -exec git push --force \;'
expect "find -exec echo is fine"        main allowed 'find . -maxdepth 0 -exec echo hi \;'
expect "watch commit on main"           main blocked 'watch -n 5 git commit -m x'
expect "watch echo is fine"             main allowed 'watch -n 5 echo hi'
expect "parallel commit on main"        main blocked 'parallel -j2 git commit -m x ::: a b'
expect "parallel echo is fine"          main allowed 'parallel echo ::: git commit'
expect "ssh commit on main"             main blocked 'ssh -p 22 host git commit -m x'
expect "ssh force push"                 feat blocked 'ssh host "git push --force"'
expect "ssh plain is fine"              main allowed 'ssh host ls'
expect "busybox sh -c commit on main"   main blocked "busybox sh -c 'git commit -m x'"
expect "busybox echo is fine"           main allowed 'busybox echo hi'
expect "switch -qc then commit"         main allowed 'git switch -qc x1 && git commit -m y'
expect "switch -qcx then commit"        main allowed 'git switch -qcx2 && git commit -m y'
expect "switch -q main then commit"     feat blocked 'git switch -q main && git commit -m y'
expect "checkout -qb then commit"       main allowed 'git checkout -qb x3 && git commit -m y'
expect "plain switch -c then commit"   main allowed 'git switch -c x4 && git commit -m y'
expect "switch, && heredoc message"      main allowed $'git switch -qc x5 && git commit -m "$(cat <<\'EOF\'\nmsg\nEOF\n)"'
expect "switch, && add, && commit"      main allowed 'git switch -c x6 && git add . && git commit -m y'
expect "switch || commit"               main blocked 'git switch -qc x7 || git commit -m y'
expect "switch ; commit"                main blocked 'git switch -qc x8; git commit -m y'
expect "switch || true && commit"       main blocked 'git switch -qc x9 || true && git commit -m y'
expect "true || switch && commit"       main blocked 'true || git switch -qc y1 && git commit -m y'
expect "! switch && commit"             main blocked '! git switch -qc y2 && git commit -m y'
expect "switch | true && commit"        main blocked 'git switch -qc y3 | true && git commit -m y'
expect "ssh switch && commit"           main blocked 'ssh h git switch -qc y4 && git commit -m y'
expect "find switch && commit"          main blocked 'find . -exec git switch -qc y5 \; && git commit -m y'
expect "bash -c switch;true && commit"  main blocked 'bash -c "git switch -qc y6; true" && git commit -m y'
expect "find -ok commit on main"        main blocked 'find . -ok git commit -m x \;'
expect "find -exec sh -c commit"        main blocked "find . -exec sh -c 'git commit -m x' \\;"
expect "parallel from stdin"            main blocked 'echo "git commit -m x" | parallel'
expect "switch -qc, separate name"      main allowed 'git switch -q -c y7 && git commit -m y'
expect "switch && (x); commit"            main blocked 'git switch -qc y8 && (true); git commit -m y'
expect "switch && substitution; commit"         main blocked 'git switch -qc y9 && echo $(date); git commit -m y'
expect "switch && (commit)"               main allowed 'git switch -qc z1 && (git commit -m y)'
expect "|| { switch; } && commit"        main blocked 'true || { true && git switch -qc x; } && git commit -m y'
expect "function body switch"           main blocked 'f() { git switch -qc x; } && git commit -m y'
expect "switch --help"                  main blocked 'git switch --help && git commit -m y'
expect "git --help switch"              main blocked 'git --help switch -c x && git commit -m y'
expect "checkout -p"                    main blocked 'git checkout -p feat && git commit -m y'
expect "checkout --pathspec-from-file"  main blocked 'git checkout --pathspec-from-file=l feat && git commit -m y'
expect "xargs switch"                   main blocked "printf '' | xargs -r git switch -qc x && git commit -m y"
expect "env --help switch"              main blocked 'env --help git switch -c x && git commit -m y'
expect "bash -n switch"                 main blocked 'bash -n -c "git switch -qc x" && git commit -m y'
expect "switch, rebase, commit"         main blocked 'git switch -qc x && git rebase -q HEAD main && git commit -m y'
expect "switch, symbolic-ref, commit"   main blocked 'git switch -qc x && git symbolic-ref HEAD refs/heads/main && git commit -m y'
expect "ssh host -- commit"             main blocked 'ssh user@host -- git commit -m y'
expect "ssh host -p commit"             main blocked 'ssh host -p 22 git commit -m y'
expect "|| switch with substitution"     main blocked 'true || git switch -qc x $(true) && git commit -m y'
expect "|| switch with backticks"        main blocked 'true || git switch -qc x `true` && git commit -m y'
expect "switch, then @{-1}"              main blocked 'git switch -qc x && git switch -q @{-1} && git commit -m y'
expect "switch, then checkout @{-1}"     main blocked 'git switch -qc x && git checkout -q @{-1} && git commit -m y'
expect "switch, then checkout heads/"    main blocked 'git switch -qc x && git checkout -q heads/main && git commit -m y'
expect "switch, then checkout in subst"  main blocked 'git switch -qc x && echo $(git checkout -q heads/main) && git commit -m y'
expect "switch to existing branch"       main allowed 'git switch -q feat && git commit -m y'
expect "switch, restore -- path, commit" main allowed 'git switch -qc z2 && git checkout -- a.txt && git commit -m y'
expect "commit on main stays blocked"   main blocked 'git commit -m y'

[ "$fails" -eq 0 ] || { echo "$fails failed"; exit 1; }
