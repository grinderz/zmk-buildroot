#!/bin/sh
# Publish keyboard changes. Only push-all may update the parent repository.
set -eu

fail() {
    echo "$*" >&2
    exit 1
}

mode=$1
shift
case "$mode" in
    push|push-all) ;;
    *) fail "unknown publish target: $mode" ;;
esac
[ "$#" -gt 0 ] || fail "no submodules selected"
[ -n "${MSG:-}" ] || fail "usage: make $mode MSG='commit message'"

# git add -u misses new files. An explicit .git prevents Git from falling
# back to the parent repository in an uninitialized submodule.
check_files() {
    files=$(git -C "$1" --git-dir=.git ls-files --others --exclude-standard) ||
        fail "$1: cannot check for untracked files"
    [ -z "$files" ] || fail "$1: resolve untracked files before pushing
$files"
}

check_root() {
    check_files .
    # Exclude only the requested gitlinks from the staged diff.
    for name do
        shift
        set -- "$@" ":(exclude,literal)$name"
    done
    git diff --cached --quiet -- . "$@" ||
        fail "root: check the index and commit unrelated staged files separately"
}

branch_for() {
    name=$(git config -f .gitmodules "submodule.$1.branch") || fail "$1: missing branch in .gitmodules"
    [ -n "$name" ] || fail "$1: empty branch in .gitmodules"
    echo "$name"
}

# Query the actual remote. A cached origin/<branch> may be stale, and
# a clean working tree can still contain commits that were never pushed.
check_remote() {
    remote=$(git -C "$1" ls-remote --exit-code --refs origin "refs/heads/$2") ||
        fail "$1: cannot verify origin/$2"
    [ "$remote" = "$(printf '%s\trefs/heads/%s' "$3" "$2")" ] ||
        fail "$1: local tip differs from origin/$2, synchronize the branch first"
}

# Finish all local checks before contacting origin or switching any branch.
for s do check_files "$s"; done
if [ "$mode" = push-all ]; then
    check_root "$@"
    for s do
        branch=$(branch_for "$s")
        # A fresh submodule checkout may have only the remote-tracking ref.
        tip=$(git -C "$s" rev-parse --verify -q "refs/heads/$branch" ||
              git -C "$s" rev-parse --verify "refs/remotes/origin/$branch")
        head=$(git -C "$s" rev-parse --verify HEAD)
        [ "$head" = "$tip" ] || fail "$s: check out and synchronize $branch first"
        check_remote "$s" "$branch" "$tip"
    done
fi

for s do
    branch=$(branch_for "$s")
    git -C "$s" checkout -q "$branch"
    changes=$(git -C "$s" status --porcelain --untracked-files=no)
    if [ -z "$changes" ]; then
        echo "$s: clean, skipping"
        continue
    fi
    git -C "$s" add -u
    git -C "$s" commit -q -m "$MSG"
    git -C "$s" push -q origin "$branch"
    if [ "$mode" = push-all ]; then
        head=$(git -C "$s" rev-parse --verify HEAD)
        check_remote "$s" "$branch" "$head"
    fi
    echo "$s: pushed $(git -C "$s" rev-parse --short HEAD) to $branch"
done

[ "$mode" = push-all ] || exit 0
git add -- "$@"
if git diff --cached --quiet -- "$@"; then
    echo "root: nothing to commit"
else
    [ "$?" -eq 1 ] || fail "root: cannot inspect staged pointers"
    git commit -q --only -m "$MSG" -- "$@"
    git push -q
    echo "root: pushed"
fi
