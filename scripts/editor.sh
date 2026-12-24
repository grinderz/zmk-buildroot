#!/bin/sh
# Runs inside nginx Alpine. Only the published web app belongs in this volume.
set -eu

# nickcoutsos/keymap-editor publishes its current bundles on the pages branch.
revision=62ec4d9b529bf377aa711128825b84f354292eed
sha256=194f0b6db3d69d1d1ee7d3ece54def9aa5c9ff84fc62415324a92b2775c13131

cd /srv/editor
# Serialize installs so cleanup cannot remove another download in progress.
exec 9<.
flock 9
tmp=$(mktemp -d .install.XXXXXX)
trap 'rm -rf "$tmp"' EXIT

check_site() {
    if [ -L "$1" ] || [ ! -s "$1/index.html" ] || [ ! -s "$1/app.css" ]; then
        echo "Invalid Keymap Editor site in $1" >&2
        exit 1
    fi
}

if [ -d "$revision" ]; then
    check_site "$revision"
else
    curl -fsSL --max-time 45 -o "$tmp/editor.tar.gz" \
        "https://codeload.github.com/nickcoutsos/keymap-editor/tar.gz/$revision"
    echo "$sha256  $tmp/editor.tar.gz" | sha256sum -c -
    mkdir "$tmp/site"
    tar -xzf "$tmp/editor.tar.gz" -C "$tmp/site" --strip-components=1 --no-same-owner
    # Use the bundled assets and system fonts even when offline.
    sed -i -e 's|https://nickcoutsos.github.io/keymap-editor/|./|g' \
        -e 's|<link[^>]*href="https://fonts\.[^>]*>||g' "$tmp/site/index.html"
    check_site "$tmp/site"
    mv "$tmp/site" "$revision"
fi

# Switch atomically before pruning, leaving the previous site intact on failure.
ln -s "$revision" "$tmp/current"
mv -Tf "$tmp/current" current

# Only remove old commit directories and abandoned mktemp directories.
find . -maxdepth 1 -type d ! -name "$revision" ! -name "$tmp" \
    \( -regex './[0-9a-f]\{40\}' -o -regex './\.install\.[A-Za-z0-9]\{6\}' \) \
    -exec rm -rf {} +
