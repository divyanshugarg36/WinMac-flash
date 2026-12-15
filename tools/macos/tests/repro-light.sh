#!/bin/bash
set -eu
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cp "$(dirname "$0")/../repro-light.sh" "$tmp/"
cat > "$tmp/repro-native.sh" <<'STUB'
#!/bin/bash
set -eu
test "$#" = 1 && test "$1" = "game folder/title.exe" || exit 1
echo "$WINMAC_APPLE78 $WINMAC_METALFX_FG ${WINMAC_METALFX_FG_TILED:-0} ${WINMAC_METAL_AMBIENT_SIMD_MEAN:-0}"
STUB
chmod +x "$tmp/repro-native.sh"
launch() { env -i PATH="$PATH" "$tmp/repro-light.sh" "$1" "game folder/title.exe"; }
test "$(launch baseline)" = "0 0 0 0"
test "$(launch fast)" = "fast 0 0 1"
test "$(launch tiled)" = "fast 1 1 1"
if launch invalid 2>/dev/null; then exit 1; fi
