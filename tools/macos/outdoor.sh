#!/bin/bash
# Compare the fork's low preset with one change at a time on 16 GB.
# Usage: outdoor.sh [low|scale|distance|memory|profile|prewarm] [game.exe] [seconds]
set -eu
cd "$(dirname "$0")/../.."
mode=${1:-low}
exe=${2:-${WINMAC_GAME_EXE:-}}
if [ -z "$exe" ]; then
    dir=$(sed -n "s|^game_dir = 'Z:\(.*\)'$|\1|p" winmac.toml)
    exe="$dir/game_scarlett_master.exe"
fi
[ -f "$exe" ] || { echo "Pass an absolute macOS game executable path as argument 2" >&2; exit 2; }
export PATH="/opt/homebrew/bin:$PATH"
export WINMAC_LOG="${WINMAC_LOG:-warn,winmac_gpu::metal=info,winmac_gpu::mips=info,winmac_gpu::list::metal=info,winmac_game=info,winmac::hooks=info}"
export WINMAC_METAL_CACHE="${WINMAC_METAL_CACHE:-$PWD/target/metal-cache}"
export WINMAC_SET=16gb WINMAC_OUTPUT_SIZE=1280x720 WINMAC_METALFX_FG=0
export WINMAC_SKIP_PROBE_RESOLVE=1 WINMAC_GRAPHICS_PRESET=low WINMAC_RENDER_SCALE=0.7
case "$mode" in
    low) ;;
    prewarm) export WINMAC_PREWARM=only ;;
    scale) export WINMAC_RENDER_SCALE=0.6 ;;
    distance) export WINMAC_GRAPHICS_PRESET=ultralow ;;
    memory) export WINMAC_METAL_GOVERNOR=1 ;;
    profile) export WINMAC_LOG="$WINMAC_LOG,winmac_gpu::pipeline::metal=info" WINMAC_METAL_GPU_TIMES=2 WINMAC_METAL_GPU_TIMES_ROWS=12 ;;
    *) echo "Choose low, scale, distance, memory, profile or prewarm" >&2; exit 2 ;;
esac
# Keep the progress and cache counters visible. Never start a timer for a cache-only run.
if [ "${WINMAC_PREWARM:-0}" = only ]; then
    exec tools/macos/repro-native.sh "$exe"
fi
tag="outdoor-$mode-$(date +%Y%m%d-%H%M%S)"
if [ -n "${3:-}" ]; then
    [[ $3 =~ ^[1-9][0-9]*$ ]] || exit 2
    exec tools/macos/bench-native.sh "$exe" "$tag" "$3"
fi
export WINMAC_GAME_EXE="$exe"
exec tools/macos/play-logged.sh "$tag"
