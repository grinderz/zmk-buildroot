#!/bin/sh
# Exercise the real Make targets in an empty directory. Git is always a stub.
set -eu
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir "$tmp/bin" "$tmp/scripts"
cp Makefile "$tmp"
cp scripts/push.sh "$tmp/scripts"
cd "$tmp"
export PATH="$PWD/bin:$PATH"

cat > bin/git <<'STUB'
#!/bin/sh
set -eu
echo "$*" >> calls
repo=root
if [ "$1" = -C ]; then repo=$2; shift 2; fi
case "$1" in
    checkout|add|commit|push) echo "$repo $*" >> writes ;;
esac
case "$repo $*" in
    'first --git-dir=.git ls-files --others --exclude-standard') ;;
    'last --git-dir=.git ls-files --others --exclude-standard')
        case "$CASE" in
            error) exit 1 ;;
            untracked) echo 'config/new board.conf' ;;
        esac ;;
    '. --git-dir=.git ls-files --others --exclude-standard')
        case "$CASE" in
            root-error) exit 1 ;;
            root-file) echo 'scripts/new file.sh' ;;
        esac ;;
    'root diff --cached --quiet -- . :(exclude,literal)first :(exclude,literal)last')
        case "$CASE" in
            staged) exit 1 ;;
            index-error) exit 128 ;;
        esac ;;
    'root config -f .gitmodules submodule.'*'.branch') echo custom ;;
    *' rev-parse --verify -q refs/heads/custom')
        if [ "$CASE" = fresh ]; then exit 1; fi
        echo old ;;
    *' rev-parse --verify refs/remotes/origin/custom') echo old ;;
    *' rev-parse --verify HEAD')
        if [ -f "$repo.commit" ]; then echo new
        elif [ "$repo:$CASE" = last:detached ]; then echo other
        else echo old; fi ;;
    *' ls-remote --exit-code --refs origin refs/heads/custom')
        tip=old
        case "$repo:$CASE" in
            last:offline) exit 2 ;;
            last:mismatch|last:dirty-ahead) tip=other ;;
        esac
        if [ -f "$repo.pushed" ] && [ "$CASE" != stale ]; then tip=new; fi
        printf '%s\trefs/heads/custom\n' "$tip" ;;
    *' checkout -q custom') ;;
    *' status --porcelain --untracked-files=no')
        case "$repo:$CASE" in
            first:dirty|first:stale|first:failed-push|first:mismatch|last:dirty-ahead) echo ' M tracked' ;;
        esac ;;
    'first add -u') ;;
    'first commit -q -m '*)
        test "$#" -eq 4
        printf '%s\n' "$4" > first.commit
        cmp message first.commit ;;
    'first push -q origin custom')
        if [ "$CASE" = failed-push ]; then exit 1; fi
        touch first.pushed ;;
    'first rev-parse --short HEAD') echo new ;;
    'root add -- first last') ;;
    'root diff --cached --quiet -- first last')
        case "$CASE" in
            unchanged) exit 0 ;;
            diff-error) exit 128 ;;
            *) exit 1 ;;
        esac ;;
    'root commit -q --only -m '*' -- first last')
        test "$#" -eq 8
        printf '%s\n' "$5" | cmp message - ;;
    'root push -q') ;;
    *) echo "$repo $*" >> unexpected; exit 99 ;;
esac
STUB
chmod +x bin/git

run() {
    export CASE="$1"
    shift
    rm -f calls writes unexpected first.commit first.pushed
    case "$CASE" in
        empty) msg='' ;;
        dirty)
            # Both commits must receive this literal string as a single argument.
            # shellcheck disable=SC2016
            msg='fix: keep $(subst x,y,x) $x $$y "quotes" intact' ;;
        *) msg='test' ;;
    esac
    printf '%s\n' "$msg" > message
    result=0
    make "$@" SUBMODULES='first last' "MSG=$msg" >log 2>&1 || result=$?
    test ! -e unexpected || { cat unexpected >&2; exit 1; }
}

reject() {
    scenario=$1
    message=$2
    shift 2
    run "$scenario" "$@"
    if [ "$result" = 0 ] || [ -e writes ] || ! grep -Fq "$message" log; then
        echo "Expected $* to reject $scenario before checkout" >&2
        cat log calls >&2
        exit 1
    fi
}

for target in push push-all; do
    reject empty "usage: make $target MSG=" "$target"
    reject untracked 'config/new board.conf' "$target"
    reject error 'last: cannot check' "$target"
done
reject root-file 'scripts/new file.sh' push-all
reject root-error 'cannot check' push-all
reject staged 'root:' push-all
reject index-error 'root:' push-all
reject staged 'root:' push push-all
reject detached 'last:' push-all
reject mismatch 'last: local tip differs' push-all
reject dirty-ahead 'last: local tip differs' push-all
reject offline 'last: cannot verify' push-all

# A diff error must stop publication before the parent commit.
run diff-error push-all
test "$result" != 0
grep -Fq 'root: cannot inspect staged pointers' log
if grep -Eq '^root (commit|push) ' writes; then cat writes >&2; exit 1; fi

for scenario in failed-push stale; do
    run "$scenario" push-all
    test "$result" != 0
    grep -q '^first push ' writes
    if grep -q '^root ' writes; then cat writes >&2; exit 1; fi
done

# An already published commit can change the parent pointer without a
# submodule push. A fresh clone can have just a remote-tracking branch.
for scenario in clean fresh dirty unchanged; do
    run "$scenario" push-all
    test "$result" = 0 || { cat log calls >&2; exit 1; }
    if [ "$scenario" = dirty ]; then
        grep -q '^first commit ' writes
        grep -q '^first push ' writes
    elif grep -Eq '^(first|last) (add|commit|push) ' writes; then
        cat writes >&2
        exit 1
    fi
    if [ "$scenario" = unchanged ]; then
        if grep -Eq '^root (commit|push) ' writes; then exit 1; fi
    else
        grep -q '^root commit ' writes
        grep -q '^root push ' writes
    fi
done

run dirty push
test "$result" = 0
grep -q '^first push ' writes
if grep -q '^root ' writes || grep -q 'ls-remote' calls; then exit 1; fi

run failed-push push
test "$result" != 0
grep -q '^first push ' writes
