# 16 GB Metal comparisons

From the checkout, run `tools/macos/outdoor.sh low`. It reads a single-quoted
`game_dir = 'Z:/...'` in winmac.toml. Alternatively pass an absolute macOS
executable path as argument two. All gameplay modes write a dated log under
`bench-logs/`. Close the game to finish. An optional third argument runs
bench-native.sh for that many seconds, including startup.

| Mode | Change from low |
| --- | --- |
| low | Fork example with Series S, 16gb, 720p, 0.70 scale, probe resolve skipped and frame generation off |
| scale | 0.60 scale, 768×432 instead of 896×496. Check fine detail and shimmer |
| distance | ultralow preset. Check object pop-in and grass |
| memory | Enable the Metal governor to evict unused textures earlier near the working set limit |
| profile | Split compute encoders at pipeline changes for timing. Use only for diagnosis |

Run the same save, route and camera with a warm cache. Alternate low and
one variant twice, allowing at least 25 seconds between runs. Check the
shader counter, missing effects and texture stability. If the counter is
still moving, let it reach zero and restart before comparing. Keep the
same display and power settings. Exclude menus and loading.

Find the frame summaries for the scene by timestamp, then select those
one-based inclusive window numbers, for example

```sh
grep 'metal frame summary' "$log" | cat -n
python3 tools/macos/outdoor-report.py "$log" --first 20 --last 31
```

The FPS percentiles describe windows, not individual frames. Memory and
encoder samples are grouped by log order between frame summaries and may
straddle scene boundaries. Encoder times can overlap. Only the top reported
pipelines and render sizes are listed, and the same size may cover several
passes. The bridge FNV identifiers describe translated DXIL. They are not
the shader prefixes accepted by WINMAC_SKIP_COMPUTE_HASHES. Do not infer
that an expensive pass is safe to omit.

The report lists up to six pipelines by total reported time and adds the
three most frequently dispatched pipelines if absent. The `shader=` field
comes from the Rust pipeline creation log. Older logs may only have a
bridge FNV identifier. Per-dispatch estimates divide total reported time by
reported dispatch count and include encoder overhead. Mixed encoders have
no estimate. The memory gap compares allocation and residency set sizes.
Other resources can sit outside this set, so the gap does not measure free
memory. When an over-target scan has no cold textures, the governor waits
for the regular 15-frame sweep unless texture growth requests an earlier one.

For the M1/M2 preset use `repro-native.sh` directly as described in
[tuning.md](tuning.md#opt-in-m1-and-m2-profile). The outdoor script sets
its own output, scale and frame generation overrides.

## Tracing a GPU fault

For the existing launch settings, add the following environment variables
before starting the native launcher. These diagnostics add CPU and GPU work.

```sh
WINMAC_METAL_ERROR_ENCODERS=1 WINMAC_METAL_GPU_TIMES=1 \
WINMAC_LOG=warn,winmac_gpu::metal=info,winmac_gpu::pipeline::metal=info \
tools/macos/repro-native.sh "/path/to/title.exe" >bench-logs/fault.log 2>&1
```

Run `python3 tools/macos/outdoor-report.py bench-logs/fault.log`. The
report shows up to 24 failure and fault lines, translating pipeline handles
to shader identifiers when logged. The number after @ is the command stream
word offset. Compute notes record pipeline changes up to a length limit.
A faulted encoder may have executed several shaders. The list alone cannot
pinpoint a bad access. Timing mode 1 preserves mixed encoders, so their
time cannot be attributed to a single shader.

## Shader and pipeline prewarm

Run `tools/macos/outdoor.sh prewarm` once before playing. It uses the same
settings and Wine prefix as the low preset. The first step translates
individual shader containers. The second creates compute and graphics
pipeline states through the native Metal bridge. Both steps read the local
shaders.rpf. A warm build can still take time to verify all the records.

Run `tools/macos/outdoor.sh low` to play with the prepared caches, skipping
the scan. For a full scan before launch use
`WINMAC_PREWARM=1 tools/macos/outdoor.sh low`. The normal repro-native.sh
launcher accepts WINMAC_PREWARM=1 or WINMAC_PREWARM=only. Set
WINMAC_PREWARM_JOBS to choose a positive worker count (default 4).
Keep the prewarm outside the benchmark timer.

The translator counts unique containers. Cached refusals remain refusals.
The Metal summary counts pipeline states created, archive hits, additions,
write failures and unsupported records separately. The normal archive root
is target/metal-cache. Completed offline batches are saved separately from
the gameplay archive. The in-game Pipelines counter includes creating live
objects from archived binaries and any combinations absent from the pack.

After changing the bridge, rebuild it before prewarming or playing.

```sh
sh tools/macos/metal-bridge.sh target/metal "$(brew --prefix)/bin/x86_64-w64-mingw32-gcc"
```

The packed compute decoder, graphics state search and stage-aware indexing
are adapted from mixVI revision e4469f2. The prebuild uses WinMac's own
Metal descriptors and its binary archive format.
