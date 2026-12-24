#!/bin/sh
# Read the keyboard's west.yml on stdin. The ref filter excludes single
# quotes, so numeric and YAML-like refs can be quoted safely.
set -eu
rev=${1-}
if [ -z "$rev" ]; then
    cat
    exit 0
fi
scripts/check-zmk-rev.sh "$rev"
# Buffer the small manifest until we know the override is unambiguous.
awk -v revision="'$rev'" '
    $1 == "revision:" && $2 !~ /^#/ && $3 == "#" && $4 ~ /^zmk-revision\r?$/ {
        matches++
        sub(/revision:[[:blank:]]+[^[:space:]]+/, "revision: " revision)
    }
    { lines[NR] = $0 }
    END {
        if (matches != 1) {
            printf "Expected exactly one revision with # zmk-revision, found %d\n", matches > "/dev/stderr"
            exit 1
        }
        for (i = 1; i <= NR; i++) print lines[i]
    }
'
