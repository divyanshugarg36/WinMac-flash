#!/bin/bash
# Keep the game path relative to the caller. Each invocation is a fresh experiment.
set -eu
if [ "$#" -ne 2 ]; then
    echo "usage: $0 baseline|fast|tiled /path/to/game.exe" >&2
    exit 2
fi
export RAYS=0 WINMAC_AMBIENT=estimate WINMAC_METAL_FPS_OVERLAY=1
export WINMAC_METALFX_FG=0 WINMAC_APPLE78=0
case "$1" in
    baseline) ;;
    fast|tiled)
        export WINMAC_APPLE78=fast
        export WINMAC_METAL_AMBIENT_FAST=1
        export WINMAC_METAL_AMBIENT_SIMD_MEAN="${WINMAC_METAL_AMBIENT_SIMD_MEAN:-1}"
        if [ "$1" = tiled ]; then
            export WINMAC_METALFX_FG=1 WINMAC_METALFX_FG_CLEAN=1 WINMAC_METALFX_FG_TILED=1
        fi ;;
    *) echo "Unknown profile: $1" >&2; exit 2 ;;
esac
exec "$(dirname "$0")/repro-native.sh" "$2"
