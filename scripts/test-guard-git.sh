#!/usr/bin/env bash
# Tests .claude/hooks/guard-git.sh through its stdin JSON, on a throwaway repo.
here="$(cd "$(dirname "$0")" && pwd)"
guard="$here/../.claude/hooks/guard-git.sh"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
git init -q -b main "$tmp/r" && git -C "$tmp/r" -c user.name=t -c user.email=t@t commit -q --allow-empty -m init
git -C "$tmp/r" remote add origin https://github.com/me/proj.git
# A gh that logs its calls: the pull request is reviewed and green, in any repository.
mkdir "$tmp/bin"
cat >"$tmp/bin/gh" <<'STUB'
#!/usr/bin/env bash
echo "$*" >>"$GH_LOG"
case "$*" in
  "repo view"*) echo false ;;
  *headRefOid*) echo abc1234 ;;
  "pr diff"*) echo a.md ;;
esac
STUB
chmod +x "$tmp/bin/gh"
export PATH="$tmp/bin:$PATH" GH_LOG="$tmp/gh.log"
fails=0

# run_guard <branch> <command>: runs the guard with the repo on <branch>
run_guard() {
  git -C "$tmp/r" switch -q "$1" 2>/dev/null || git -C "$tmp/r" switch -qc "$1"
  python3 -I -c 'import json,sys; print(json.dumps({"tool_input":{"command":sys.argv[1]},"cwd":sys.argv[2]}))' "$2" "$tmp/r" \
    | CLAUDE_PROJECT_DIR="$tmp/r" bash "$guard" >"$tmp/out" 2>/dev/null
}
# expect <label> <branch> <blocked|allowed|ask> <command>
expect() {
  local rc got=allowed; run_guard "$2" "$4"; rc=$?
  grep -q '"permissionDecision":"ask"' "$tmp/out" && got=ask
  [ "$rc" -eq 0 ] || got="exit $rc"
  [ "$rc" -eq 2 ] && got=blocked
  if [ "$got" = "$3" ]; then echo "ok   $1"; else echo "FAIL $1 ($got, wanted $3)"; fails=$((fails + 1)); fi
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

expect "own other repo: issue create"        feat ask     'gh issue create -R me/other --title t --body b'
expect "own other repo: other spellings"     feat ask     'gh issue comment 3 --repo=github.com/Me/other --body b'
expect "own other repo: by URL"              feat ask     'gh issue comment https://github.com/me/other/issues/3 --body b'
expect "own other repo: close"               feat ask     'gh pr close 3 -Rme/other'
expect "own other repo: read is free"        feat allowed 'gh issue list -R me/other'
expect "origin needs no approval"            feat allowed 'gh issue create -R me/proj --title t --body b'
expect "someone else's repo"                 feat blocked 'gh issue create -R them/proj --title t --body b'
expect "someone else's URL"                  feat blocked 'gh pr comment https://github.com/them/proj/pull/3 --body b'
expect "URL disagrees with -R"               feat blocked 'gh pr comment https://github.com/them/proj/pull/3 -R me/other --body b'
expect "other host"                          feat blocked 'gh issue create -R example.com/me/other --title t'
expect "ask does not outrank a block"        feat blocked 'gh issue create -R me/other --title t && git push --force'
expect "other repo: merge"                   feat ask     'gh pr merge 3 -R me/other --squash'
if grep -q "pr checks 3 -R me/other" "$tmp/gh.log"; then echo "ok   merge gate reads the target repo"; else echo "FAIL merge gate reads the target repo"; fails=$((fails + 1)); fi
expect "issue edit: second selector"         feat blocked 'gh issue edit 12 https://github.com/them/proj/issues/13 --add-label bug'
expect "issue edit: second selector, own"    feat ask     'gh issue edit 12 https://github.com/me/other/issues/13 --add-label bug'
expect "close --comment before the URL"      feat blocked 'gh issue close --comment Done https://github.com/them/proj/issues/1'
expect "close -c before the URL"             feat blocked 'gh issue close -c Done https://github.com/them/proj/issues/1'
expect "URL inside a comment"                feat allowed 'gh issue close 1 -c "see https://github.com/them/proj/issues/1"'
expect "slug only in the query"              feat blocked 'gh pr comment "https://github.com/them/proj/pull/1?x=/me/proj/" --body b'
expect "origin slug on another host"         feat blocked 'gh issue close https://example.com/me/proj/issues/1'
expect "--duplicate-of is not a selector"    feat allowed 'gh issue close 1 --duplicate-of https://github.com/them/proj/issues/2'
expect "--duplicate-of= is not a selector"   feat allowed 'gh issue close 1 --duplicate-of=https://github.com/them/proj/issues/2'
expect "two own repositories"                feat ask     'gh issue close 1 -R me/one && gh issue close 2 -R me/two'
if grep -q "to: me/one me/two" "$tmp/out"; then echo "ok   prompt lists both"; else echo "FAIL prompt lists both"; fails=$((fails + 1)); fi
expect "other repo: --admin"                 feat blocked 'gh pr merge 3 -R me/other --admin'

expect "pull --no-verify"                    feat blocked 'git pull --no-verify'
expect "pull --no-veri"                      feat blocked 'git pull --no-veri origin feat'
expect "pull --rebase --no-verify"           feat blocked 'git pull --rebase --no-verify'
expect "pull --no-verify after -C"           feat blocked 'git -C . pull --no-verify'
expect "merge --no-verify"                   feat blocked 'git merge --no-verify x'
expect "pull"                                feat allowed 'git pull'
expect "pull --no-verbose"                   feat allowed 'git pull --no-verbose'
expect "pull --no-verify-signatures"         feat allowed 'git pull --no-verify-signatures'
expect "merge --no-verify-signatures"        feat allowed 'git merge --no-verify-signatures x'

expect "am --no-verify"                      feat blocked 'git am --no-verify x.patch'
expect "am --no-veri"                        feat blocked 'git am --no-veri x.patch'
expect "am --no-v"                           feat blocked 'git am --no-v x.patch'
expect "am -n"                               feat blocked 'git am -n x.patch'
expect "am -3n"                              feat blocked 'git am -3n x.patch'
expect "am -n after -C"                      feat blocked 'git -C . am -n x.patch'
expect "am -n after a value"                 feat blocked 'git am --directory sub -n x.patch'
expect "am"                                  feat allowed 'git am x.patch'
expect "am --continue"                       feat allowed 'git am --continue'
expect "am --verify"                         feat allowed 'git am --verify x.patch'
expect "am -C1n is a value"                  feat allowed 'git am -C1n x.patch'
expect "am -Sn is a key id"                  feat allowed 'git am -Sn x.patch'
expect "am --exclude -n is a value"          feat allowed 'git am --exclude -n x.patch'
expect "am -- -n is a file"                  feat allowed 'git am -- -n'
expect "am on main"                          main blocked 'git am x.patch'
expect "am -C . on main"                     main blocked 'git -C . am x.patch'
expect "am --continue on main"               main blocked 'git am --continue'
expect "am --skip on main"                   main blocked 'git am --skip'
expect "am after switching to main"          feat blocked 'git switch -q main && git am x.patch'
expect "am --abort on main"                  main allowed 'git am --abort'
expect "am --quit on main"                   main allowed 'git am --quit'
expect "am --show-current-patch on main"     main allowed 'git am --show-current-patch'
expect "am --show-current-patch=diff on main" main allowed 'git am --show-current-patch=diff'
expect "am -- --abort is a file"             main blocked 'git am -- --abort'
expect "am --exclude --abort is a value"     main blocked 'git am --exclude --abort x.patch'

expect "switch -qf"                          feat blocked 'git switch -qf main'
expect "switch -fq"                          feat blocked 'git switch -fq main'
expect "switch -qfc"                         feat blocked 'git switch -qfc z1'
expect "switch -qc, f-name"                  feat allowed 'git switch -qc fix-1'
expect "switch glued f-name"                 feat allowed 'git switch -qcfix-2'
expect "switch glued -C f-name"              feat allowed 'git switch -Cfix-3'
expect "switch --disc"                       feat blocked 'git switch --disc main'
expect "switch --di, shortest form"          feat blocked 'git switch --di main'
expect "switch --discard-changes"            feat blocked 'git switch --discard-changes main'
expect "switch --force-create"               feat allowed 'git switch --force-create z2'
expect "switch --detach"                     feat allowed 'git switch --detach main'

for sub in cherry-pick revert; do
  expect "$sub on main"                      main blocked "git $sub abc"
  expect "$sub -C . on main"                 main blocked "git -C . $sub abc"
  expect "$sub --continue on main"           main blocked "git $sub --continue"
  expect "$sub --skip on main"               main blocked "git $sub --skip"
  expect "$sub on a feature branch"          feat allowed "git $sub abc"
  expect "$sub --abort on main"              main allowed "git $sub --abort"
  expect "$sub --quit on main"               main allowed "git $sub --quit"
  expect "$sub -n on main"                   main allowed "git $sub -n abc"
  expect "$sub grouped -n on main"           main allowed "git $sub -en abc"
  expect "$sub --no-commit on main"          main allowed "git $sub --no-commit abc"
  expect "$sub -Xn is a value"               main blocked "git $sub -Xn abc"
  expect "$sub --strategy-option -n value"   main blocked "git $sub --strategy-option -n abc"
  expect "$sub -s is signoff, -n counts"     main allowed "git $sub -s -n abc"
done
expect "cherry-pick after switching to main" feat blocked 'git switch -q main && git cherry-pick abc'

expect "merge on main"                       main blocked 'git merge feat'
expect "merge --no-ff on main"               main blocked 'git merge --no-ff feat'
expect "merge --continue on main"            main blocked 'git merge --continue'
expect "merge -n is --no-stat"               main blocked 'git merge -n feat'
expect "merge -m value is not a flag"        main blocked 'git merge -m --ff-only feat'
expect "merge on a feature branch"           feat allowed 'git merge main'
expect "merge --ff-only on main"             main allowed 'git merge --ff-only origin/main'
expect "merge --abort on main"               main allowed 'git merge --abort'
expect "merge --quit on main"                main allowed 'git merge --quit'
expect "merge --no-commit on main"           main allowed 'git merge --no-commit feat'
expect "merge --squash on main"              main allowed 'git merge --squash feat'
expect "pull on main"                        main allowed 'git pull'

[ "$fails" -eq 0 ] || { echo "$fails failed"; exit 1; }
