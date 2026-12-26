#!/bin/sh
# Checks ./task in a temporary folder: sh rex/task_test.sh
set -eu
task=$(cd "$(dirname "$0")" && pwd)/task
top=$(cd "$(mktemp -d)" && pwd -P)
trap 'rm -rf "$top"' EXIT
export TASK_PROJECTS="$top/ws" XDG_STATE_HOME="$top/state" XDG_CONFIG_HOME="$top/config"
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
tab=$(printf '\t')

is() {
	[ "$2" = "$3" ] || { printf 'FAIL %s\n  expected: %s\n  got:      %s\n' "$1" "$2" "$3"; exit 1; }
	echo "ok $1"
}
fails() {
	name=$1 text=$2
	shift 2
	if out=$("$@" 2>&1); then echo "FAIL $name: it succeeded"; exit 1; fi
	case $out in *"$text"*) echo "ok $name" ;; *) echo "FAIL $name: $out"; exit 1 ;; esac
}

mkdir -p "$top/ws/plain" "$top/ws/group" "$top/out/my notes" "$top/ws/empty"
git init -q "$top/ws/empty"
git init -q --bare "$top/remote.git"
for repo in "$top/ws/group/app" "$top/out/some repo"; do
	git init -q -b main "$repo"
	echo .env >"$repo/.gitignore"
	git -C "$repo" add .
	git -C "$repo" commit -qm first
done
app=$top/ws/group/app
git -C "$app" remote add origin "$top/remote.git"
git -C "$app" push -q origin main

is "root of a repository" "$app${tab}git${tab}group/app" "$("$task" root "$app")"
is "root without git" "$top/out/my notes${tab}none${tab}$top/out/my notes" "$("$task" root "$top/out/my notes")"
is "root without commits" "$top/ws/empty${tab}none${tab}empty" "$("$task" root "$top/ws/empty")"
fails "missing folder" "No folder" "$task" root "$top/nope"
fails "new without git" "no git commits" "$task" new "$top/ws/plain" x
fails "new without commits" "no git commits" "$task" new "$top/ws/empty" x

"$task" remember "$top/out/my notes"
"$task" remember "$top/out/my notes"
"$task" remember "$app"
is "projects" "$(printf '%s\n' "$top/ws/empty" "$top/ws/group" "$app" "$top/ws/plain" "$top/out/my notes")" "$("$task" projects)"

mkdir -p "$top/config/rex" "$top/more/one" "$top/more/two"
printf '%s\n\n%s' "$top/nope" "$top/more" >"$top/config/rex/folders"
is "projects in other folders" "$(printf '%s\n' "$top/ws/empty" "$top/ws/group" "$app" "$top/ws/plain" "$top/more/one" "$top/more/two" "$top/out/my notes")" "$("$task" projects)"

one=$app-worktrees/fix-the-login
is "new" "$one${tab}fix-the-login" "$("$task" new "$app" 'Fix the login!')"
is "new with a taken name" "$one-2${tab}fix-the-login-2" "$(cd "$one" && "$task" new 'fix the login')"
is "list" "$(printf '%s\tmain\n%s\tfix-the-login\n%s-2\tfix-the-login-2\n' "$app" "$one" "$one")" "$("$task" list "$one")"

echo x >"$one/new"
fails "uncommitted" "Uncommitted files: 1" "$task" finish "$one" delete
git -C "$one" add new
git -C "$one" commit -qm new
echo secret >"$one/.env"
is "check" "$(printf 'path\t%s\nstate\tunmerged\nbranch\tfix-the-login\nunpushed\t1\nignored\t.env' "$one")" "$("$task" check "$one")"
fails "delete unmerged" "Can't delete" "$task" finish "$one" delete
"$task" finish "$one" push
is "pushed and removed" "no fix-the-login" "$([ -d "$one" ] || echo no) $(git -C "$top/remote.git" branch --format='%(refname:short)' | head -1)"
is "branch kept" "fix-the-login" "$(git -C "$app" branch --list --format='%(refname:short)' fix-the-login)"
"$task" finish "$one-2" delete
is "branch deleted" "" "$(git -C "$app" branch --list fix-the-login-2)"

"$task" new "$app" loose >/dev/null
git -C "$app-worktrees/loose" checkout -q --detach
git -C "$app-worktrees/loose" commit -q --allow-empty -m loose
fails "commits without a branch" "would be lost" "$task" finish "$app-worktrees/loose"

fails "finish the project itself" "nothing to remove" "$task" finish "$app"
is "check a folder" "$(printf 'path\t%s\nstate\tfolder\nbranch\t' "$top/ws/plain")" "$("$task" check "$top/ws/plain")"
is "spaces, outside projects" "$top/out/some repo-worktrees/a${tab}a" "$("$task" new "$top/out/some repo" a)"
"$task" finish "$top/out/some repo-worktrees/a"
echo "All passed"
