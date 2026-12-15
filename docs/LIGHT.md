# Reproduce WinMac Light on Apple Silicon

Use `fork` for the combined features. No branch switching or cherry-picking is needed.
The [original benchmark](REPRODUCE.md) uses different settings on an M5 Pro.

**Start with baseline.** The M1/M2 profile is experimental. A 16 GB M2 Pro run with
frame generation hit a GPU address fault and fell to 3.6 FPS. The cause remains
unknown. Save progress before testing. Stop on a fault, corruption or sustained
slowdown. No single set of switches has been measured fastest across Macs.

## 1. Prepare a clean checkout

Use macOS 15+ on Apple Silicon with at least 16 GB of memory, Rosetta, Homebrew
and Xcode command line tools. Allow about 15 GB and an hour for setup.
Download Apple's [Game Porting Toolkit](https://developer.apple.com/games/game-porting-toolkit/)
disk image to Downloads. Keep your own console dump outside this checkout.
Agents should read [AGENTS.md](../AGENTS.md), confirm install permission and
leave Apple sign-in to the owner.

```bash
git clone --branch fork https://github.com/froziiik/winmac-light.git
cd winmac-light
git rev-parse HEAD
./setup.sh
```

Record the commit. To repeat someone else's run, use `git switch --detach SHA`
with their recorded hash before setup. Set `game_dir` in the generated
`winmac.toml` to the game folder. In a fresh terminal in the checkout, run

```bash
tools/macos/winmac.sh config
tools/macos/winmac.sh --version
target/metal/gpu-family
GAME="/absolute/path/to/your/title.exe"
test -f "$GAME" || echo "Correct GAME before continuing"
# On a 16 GB Mac only, uncomment the next line
# export WINMAC_SET=16gb
mkdir -p bench-logs
set -o pipefail
```

Use the same shell throughout. Record any F10 settings and existing WINMAC_ overrides.
For an updated checkout rerun setup and rebuild the bridge as described in AGENTS.md.

## 2. Compare real frames first

```bash
run_light() {
    tools/macos/repro-light.sh "$1" "$GAME" 2>&1 | tee "bench-logs/$1-$2.log"
}
run_light baseline warm
run_light baseline 1
run_light fast warm
run_light fast 1
```

Close the game between commands. Allow automatic shader preparation to finish,
enter the world and discard each cold run. Use the same save, camera, weather
and 60-second route each time. Repeat with labels 2 and 3. Compare median real
FPS, stalls, memory pressure and visible errors. Keep the fastest stable result.
Use `WINMAC_PREWARM=only tools/macos/repro-light.sh fast "$GAME"` to prepare
the gameplay cache separately.

| Mode | What to verify |
| --- | --- |
| baseline | Native launcher with stand-in lighting, estimated ambient light, FPS HUD and frame generation off. Look for `selected lighting: stand-in`. |
| fast | Same lighting with runtime spiral unrolling and SIMD mean. On GPU family 1007 or 1008 look for `M1/M2 profile enabled`. This requests 720p, 50% render scale, ultralow, 0.4 draw distance, 0.25 crowd and traffic, and non-Retina output. M2 also batches indirect reads in mode 4. Expect blur and pop-in. |
| tiled | Fast plus MetalFX generation and tiled motion repair. On macOS 26+ with supported hardware, run `run_light tiled 1` separately and check for `MetalFX Frame Generation active` in gameplay. Report displayed FPS separately from real FPS. |

Other GPU families still get the lighting experiment. A missing probe skips the
family preset. To test the same quality tradeoff explicitly on another family, run

```bash
WINMAC_OUTPUT=1280x720 WINMAC_RENDER_SCALE=0.50 WINMAC_GRAPHICS_PRESET=ultralow \
WINMAC_DRAW_SCALE=0.4 WINMAC_CROWD_DENSITY=0.25 WINMAC_TRAFFIC_DENSITY=0.25 \
WINMAC_METAL_RETINA=0 tools/macos/repro-light.sh fast "$GAME"
```

## 3. Test the remaining modifications

Change one item per run. Prefix `tools/macos/repro-light.sh fast "$GAME"` with
the assignments below. Combine only changes that improve your measurements.

| Experiment | Assignment and check |
| --- | --- |
| Cached occlusion instead of runtime spiral | `WINMAC_METAL_AMBIENT_UNROLL_AO=0 WINMAC_METAL_AMBIENT_OCCLUSION_UNROLL=1`. Runtime spiral takes precedence when both are on. Compare shading around edges. |
| Ambient dispatch | `WINMAC_METAL_AMBIENT_CACHED_GROUPS=1`. Reciprocal math, depth caching and gather unrolling already default on. Use `WINMAC_METAL_AMBIENT_SIMD_MEAN=0` to isolate rounding changes. |
| Indirect dispatch | Compare `WINMAC_METAL_DIRECT_INDIRECT_COMPUTE=1` with M2 mode 4. See [fence modes](tuning.md) before trying 2 or 3. |
| Texture uploads | Try `WINMAC_METAL_BLIT_SCRATCH=1` and check for corrupt textures. The x86-64 SSE2 scan and zero-page scan are automatic. |
| Streamed textures | Try `WINMAC_MIPS_DRAIN_MS=4` for recording spikes, then separately `WINMAC_MIPS_ON_CARD=1 WINMAC_MIPS_REUSE=1`. Watch delayed detail, deferred operations, reused textures and rising memory. |
| Memory pressure | Try `WINMAC_METAL_TEX_MIP_DROP=1` through 3. Higher values sacrifice texture detail. See [memory tuning](macos.md). |
| Diagnostics | `WINMAC_METAL_GPU_TIMES=2 WINMAC_METAL_ERROR_ENCODERS=1` for compute timings and encoder faults. Empty shadow scans back off automatically. Remove instrumentation before timing. |
| HUD and presence | `WINMAC_METAL_HUD_SCALE=2` changes HUD size. Discord Rich Presence defaults on with desktop Discord running. Set `WINMAC_DISCORD_RPC=0` for privacy before launching. |

The WinMac title, native title alignment and contextual confirm prompts are built in.
Check the window, menus and map. For alternative lighting use
`RAYS=compute tools/macos/repro-native.sh "$GAME"` directly. The comparison
wrapper fixes RAYS to zero. The launcher Advanced option `WINMAC_SKIP_CPU_CHECK`
only bypasses a capability check and grants no speedup. See [tuning](tuning.md).

## 4. Verify and report

```bash
bash tools/macos/tests/repro-light.sh
bash tools/macos/tests/apple78.sh
bash tools/macos/tests/shadow-backoff.sh
for mode in profile ao-cached occlusion mean; do
    sh tools/metal/ambient/run.sh "$mode" || break
done
WINMAC_AUDIO_DIAG=1 tools/macos/repro-light.sh baseline "$GAME" >bench-logs/audio.log 2>&1
python3 tools/macos/mixer-summary.py <bench-logs/audio.log
python3 tools/macos/underrun-summary.py <bench-logs/audio.log
```

Agents should report the commit, macOS version, chip, RAM, settings, route,
three results per mode, activation messages, failures and skipped tests. Keep
logs private. To audit integration in a full clone, run `git fetch origin` then
`git branch -r --no-merged origin/fork`. Investigate any listed feature tips.
For rollback, open a clean shell and use the original native launcher with
`WINMAC_METALFX_FG=0`. Restore any F10 changes separately.
