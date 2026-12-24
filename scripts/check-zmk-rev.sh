#!/bin/sh
# Check the dispatch input before Make or the manifest renderer uses it.
set -eu
rev=${1-}
case "$rev" in
    '') exit 0 ;;
    -*|*[!A-Za-z0-9._+/-]*) ;;
    *) if git check-ref-format "refs/heads/$rev"; then exit 0; fi ;;
esac
echo 'Invalid ZMK revision. Use a simple tag, branch, commit SHA or an empty value.' >&2
exit 1
