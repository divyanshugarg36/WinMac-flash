#!/bin/bash
# Run the actual launcher with a stub device and capture its exported defaults.
set -eu
cd "$(dirname "$0")/../../.."
root=$(mktemp -d)
trap 'rm -rf "$root"' EXIT
mkdir -p "$root/tools/macos" "$root/target/metal"
cp tools/macos/repro-native.sh "$root/tools/macos/"
cat > "$root/target/metal/gpu-family" <<'END'
#!/bin/sh
echo "$FAMILY"
END
chmod +x "$root/target/metal/gpu-family"
cat > "$root/tools/macos/play-main-mac.sh" <<'END'
test "${WINMAC_METAL_DIRECT_INDIRECT_COMPUTE:-_}" = "${EXPECT_INDIRECT:-_}" || exit 1
test "${WINMAC_DRAW_SCALE:-_}/${WINMAC_CROWD_DENSITY:-_}/${WINMAC_TRAFFIC_DENSITY:-_}" = "${EXPECT_WORLD:-_/_/_}" || exit 1
echo "${WINMAC_OUTPUT:-_} ${WINMAC_RENDER_SCALE:-_} ${WINMAC_GRAPHICS_PRESET:-_} ${WINMAC_METAL_RETINA:-_}"
END
launch() {
    env -i PATH="$PATH" "$@" bash "$root/tools/macos/repro-native.sh" test.exe
}
for f in 1007 1008; do
    indirect=_
    if [ "$f" = 1008 ]; then indirect=4; fi
    test "$(launch FAMILY=$f WINMAC_APPLE78=fast EXPECT_INDIRECT=$indirect EXPECT_WORLD=0.4/0.25/0.25)" = '1280x720 0.50 ultralow 0'
    test "$(launch FAMILY=$f WINMAC_APPLE78=fast EXPECT_INDIRECT=$indirect WINMAC_DRAW_SCALE=1 WINMAC_CROWD_DENSITY=0 WINMAC_TRAFFIC_DENSITY=1 EXPECT_WORLD=1/0/1 WINMAC_RENDER_SCALE=0.8 WINMAC_GRAPHICS_PRESET=low)" = '1280x720 0.8 low 0'
    test "$(launch FAMILY=$f)" = '_ _ _ _'
    test "$(launch FAMILY=$f EXPECT_INDIRECT=$indirect WINMAC_APPLE78=1)" = '1280x720 0.60 low 0'
    test "$(launch FAMILY=$f EXPECT_INDIRECT=3 WINMAC_METAL_DIRECT_INDIRECT_COMPUTE=3 WINMAC_APPLE78=1)" = '1280x720 0.60 low 0'
    test "$(launch FAMILY=$f EXPECT_INDIRECT=2 WINMAC_METAL_DIRECT_INDIRECT_COMPUTE=2 WINMAC_APPLE78=1)" = '1280x720 0.60 low 0'
    test "$(launch FAMILY=$f EXPECT_INDIRECT=$indirect WINMAC_APPLE78=1 WINMAC_OUTPUT_SIZE=1920x1080)" = '_ 0.60 low 0'
    test "$(launch FAMILY=$f EXPECT_INDIRECT=1 WINMAC_METAL_DIRECT_INDIRECT_COMPUTE=1 WINMAC_APPLE78=1 WINMAC_OUTPUT=1664x936 WINMAC_RENDER_SCALE=0.8 WINMAC_GRAPHICS_PRESET=ultralow WINMAC_METAL_RETINA=1)" = '1664x936 0.8 ultralow 1'
done
for f in 0 1006 1009 1010 1011; do
    test "$(launch FAMILY=$f WINMAC_APPLE78=fast)" = '_ _ _ _'
    test "$(launch FAMILY=$f WINMAC_APPLE78=1)" = '_ _ _ _'
done
test "$(launch FAMILY=1008 WINMAC_APPLE78=1 WINMAC_GPU=other)" = '_ _ _ _'
