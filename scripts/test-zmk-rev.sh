#!/bin/sh
# A rejected override must not start Docker or touch the west workspace.
set -eu
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cp Makefile "$tmp"
cp -R scripts "$tmp"
cd "$tmp"
mkdir -p bin mriya46-mx/config
echo 'revision: pinned # zmk-revision' > mriya46-mx/config/west.yml
export PATH="$PWD/bin:$PATH" INVOKED="$PWD/invoked"
for cmd in docker sudo west; do
    cat > "bin/$cmd" <<'STUB'
#!/bin/sh
echo "$0" >> "$INVOKED"
exit 1
STUB
    chmod +x "bin/$cmd"
done

reject() {
    if make mriya46-mx-left BUILD_DIR=build FIRMWARE_DIR=firmware \
        DOCKER="$1" ZMK_REV="$2" >log 2>&1; then
        echo "Unexpectedly accepted ZMK_REV=$2" >&2
        exit 1
    fi
    grep -q 'Invalid ZMK revision' log || { cat log >&2; exit 1; }
    test ! -e invoked || { cat invoked >&2; exit 1; }
}

reject 1 release@dev
reject 0 a\$b
test ! -e build
test ! -e firmware
mkdir -p build/manifest
echo original > build/manifest/west.yml
reject 0 bad..ref
test ! -e firmware
test "$(cat build/manifest/west.yml)" = original

reject_manifest() {
    for mode in 0 1; do
        if make mriya46-mx-left BUILD_DIR=build FIRMWARE_DIR=firmware \
            DOCKER="$mode" ZMK_REV=main >log 2>&1; then
            echo 'Unexpectedly accepted a malformed revision marker' >&2
            exit 1
        fi
        grep -q 'exactly one.*# zmk-revision' log || { cat log >&2; exit 1; }
        test ! -e invoked || { cat invoked >&2; exit 1; }
        test "$(cat build/manifest/west.yml)" = original
        test -z "$(find build/manifest -name 'west.yml.*')"
    done
}

# No override copies the original even without a marker or final newline.
manifest=mriya46-mx/config/west.yml
printf 'revision: pinned' > "$manifest"
scripts/render-manifest.sh '' < "$manifest" > rendered
cmp "$manifest" rendered
reject_manifest

# Only an exact marker on an active revision line counts.
cat > "$manifest" <<'YAML'
# revision: commented # zmk-revision
projects:
- name: other
  revision: other # zmk-revision-old
- name: zmk
YAML
reject_manifest
echo '  revision: pinned  # zmk-revision (managed)' >> "$manifest"
scripts/render-manifest.sh main < "$manifest" > rendered
sed "s/revision: pinned/revision: 'main'/" "$manifest" > expected
cmp expected rendered
printf '%s\n' '- name: extra' '  revision: duplicate # zmk-revision' >> "$manifest"
reject_manifest

# Exercise the real target graph with a stand-in for the shared west workspace.
cat > probe.mk <<'MAKE'
define zmk_build
	@mkdir busy && sleep 0.05 && echo $@ >> calls && rmdir busy
endef
MAKE
unset MAKEFLAGS
make -j8 -f Makefile -f probe.mk ZMK_REV=
test "$(wc -l < calls)" -eq 17
: > calls
make -j8 -f Makefile -f probe.mk ZMK_REV= mriya46-mx-left revxlp42-choc-xiao-ble
test "$(wc -l < calls)" -eq 2
