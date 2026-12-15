#!/bin/bash
set -eu
cd "$(dirname "$0")/../../.."
log=$(mktemp)
trap 'rm -f "$log"' EXIT
cat > "$log" <<'LOG'
compute pipeline 0xa dxil 4 bytes fnv 0000000000000001
metal: compute pipeline made handle=0xa shaders=[compute abcd] threads=[32, 1, 1]
metal frame summary fps=30 frame_ms=33 gpu_ms=1
memory at periodic: device 11.9 GiB allocated of 11.8 GiB working set; residency set 8.5 GiB
gpu times (5 s, 1 submits): compute 10 ms in 5 encoders (7 dispatches), render 1 ms
by pipeline 0xa: 8.0 ms in 4 encoders (0 with other pipelines too), 4 dispatches, first 3x1x1 groups of 32x1x1
by pipeline 0xb: 2.0 ms in 1 encoders (1 with other pipelines too), 3 dispatches, first 1x1x1 groups of 8x4x1
winmac_metal: command buffer 9 failed: code 3, test
winmac_metal: command buffer 9: encoder C1 k1 affected: direct=0xa@1
winmac_metal: command buffer 9: encoder C2 k1 FAULTED: direct=0xa@2 indirect=0xb@14 depth=1@31
metal frame summary fps=15 frame_ms=66 gpu_ms=55
LOG
report=$(python3 tools/macos/outdoor-report.py "$log" --first 2 --last 2)
grep -F 'median 3.40 GiB' <<<"$report"
grep -F 'fnv-0000000000000001 shader=abcd threads=32x1x1 8 reported ms, 4 dispatches, 0 mixed encoders, 2000.00 us/dispatch' <<<"$report"
grep -F '3 dispatches, 1 mixed encoders, unattributed' <<<"$report"
grep -F 'FAULTED: direct=fnv-0000000000000001/shader=abcd@2 indirect=0xb/shader=unknown@14 depth=1@31' <<<"$report"
if grep -q 'affected:' <<<"$report"; then exit 1; fi
