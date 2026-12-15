"""Summarize a selected scene from a WinMac log. Windows are numbered from 1."""
import argparse
from collections import Counter
from pathlib import Path
import re
import statistics
import subprocess
import tempfile

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("log", type=Path)
parser.add_argument("--first", type=int, default=1)
parser.add_argument("--last", type=int)
args = parser.parse_args()
if args.first < 1 or (args.last is not None and args.last < args.first):
    parser.error("invalid frame summary range")

frames = []
pipelines, targets = Counter(), Counter()
compute, render, memory, mips = [], [], [], []
handles, shaders = {}, {}
calls, mixed = Counter(), Counter()
gaps = []
faults = []
depth_residency = False
fg_active = None
fg_reasons = set()
window = 1
with args.log.open(errors="replace") as stream:
    for line in stream:
        line = re.sub(r"\x1b\[[0-9;]*m", "", line)
        if "depth submissions using command buffer residency above governor target" in line:
            depth_residency = True
        if "MetalFX Frame Generation active" in line:
            fg_active = line.strip()
        if "frame generation makes no frame:" in line:
            fg_reasons.add(line.split("makes no frame:", 1)[1].strip())
        if "compute pipeline " in line:
            mapping = re.search(r"compute pipeline (0x[0-9a-f]+) dxil .* fnv ([0-9a-f]+)", line)
            if mapping:
                handles[mapping[1]] = "fnv-" + mapping[2]
        if "compute pipeline made" in line:
            mapped = re.search(r"handle=(0x[0-9a-f]+).*shaders=\[compute ([0-9a-f]+)\]", line)
            if mapped:
                shaders[handles.get(mapped[1], mapped[1])] = mapped[2]
        include = window >= args.first
        if "metal frame summary" in line:
            if include:
                frames.append(line)
            if window == args.last:
                break
            window += 1
        if not include:
            continue
        if "command buffer " in line:
            if " failed: code " in line and len(faults) < 24:
                faults.append(line.strip())
            elif " FAULTED" in line and len(faults) < 24:
                # A fault identifies an encoder. Multiple shaders can share it.
                def describe(match):
                    program = handles.get(match[2], match[2])
                    return f"{match[1]}={program}/shader={shaders.get(program, 'unknown')}@{match[3]}"
                faults.append(re.sub(r"\b(direct|indirect)=(0x[0-9a-f]+)@(\d+)", describe, line.strip()))
        if "gpu times (5 s," in line:
            match = re.search(r"compute ([\d.]+) ms.*render ([\d.]+) ms", line)
            if match:
                compute.append(float(match[1]))
                render.append(float(match[2]))
        if "by pipeline " in line:
            match = re.search(r"by pipeline (\w+): ([\d.]+) ms", line)
            if match:
                detail = re.search(r"\((\d+) with other pipelines too\), (\d+) dispatches, first .*? groups of (\d+x\d+x\d+)", line)
                key = (handles.get(match[1], match[1]), detail[3] if detail else "?")
                pipelines[key] += float(match[2])
                if detail:
                    calls[key] += int(detail[2])
                    mixed[key] += int(detail[1])
        if "render passes by size" in line:
            for size, ms in re.findall(r"(\d+x\d+) \d+ passes \d+ draws ([\d.]+) ms", line):
                targets[size] += float(ms)
        match = re.search(r"memory at periodic: device ([\d.]+) GiB allocated of ([\d.]+)", line)
        if match:
            memory.append(tuple(map(float, match.groups())))
            resident = re.search(r"residency set ([\d.]+) GiB", line)
            if resident:
                gaps.append(float(match[1]) - float(resident[1]))
        if "kept mip textures," in line:
            mips.append(line.strip())

for fault in faults:
    print(fault)
if not frames:
    parser.error("no Metal frame summaries in this range")
if args.last and len(frames) < args.last - args.first + 1:
    parser.error("log ends before the requested window")
with tempfile.TemporaryDirectory() as folder:
    sample = Path(folder) / args.log.name
    sample.write_text("".join(frames))
    subprocess.run([Path(__file__).resolve().with_name("score-bench.sh"), sample], check=True)
for field in ("frame_ms", "gpu_ms", "upload_ms", "gpu_errors", "skipped"):
    values = [float(m[1]) for line in frames if (m := re.search(rf"\b{field}=([\d.]+)", line))]
    if values:
        print(f"{field} median {statistics.median(values):g}, max {max(values):g}")
# These one-time messages may have been emitted before the selected range.
if fg_active:
    print(f"Activation observed by end of range: {fg_active}")
elif fg_reasons:
    print("No frame generation activation seen by end of range. Reasons logged:", ", ".join(sorted(fg_reasons)))
if depth_residency:
    print("Governor enabled command buffer residency for depth work at least once by end of range.")
if memory:
    peak, budget = max(memory)
    print(f"Peak sampled Metal allocation {peak:g} GiB, recommended working set {budget:g} GiB")
if gaps:
    print(f"Allocation minus residency set, median {statistics.median(gaps):.2f} GiB ({len(gaps)} samples)")
if mips:
    print(mips[-1])
if compute:
    print(f"{len(compute)} GPU samples, total encoder ms: compute {sum(compute):g}, render {sum(render):g}")
    # Keep high-frequency programs visible even when another dominates GPU time.
    ranked = dict(pipelines.most_common(6))
    ranked.update((k, pipelines[k]) for k, n in calls.most_common(3) if n)
    for key, ms in ranked.items():
        program, threads = key
        shader = shaders.get(program, "unknown")
        rate = f"{1000 * ms / calls[key]:.2f} us/dispatch" if calls[key] and not mixed[key] else "unattributed"
        print(f"pipeline {program} shader={shader} threads={threads} {ms:g} reported ms, "
              f"{calls[key]} dispatches, {mixed[key]} mixed encoders, {rate}")
    for key, ms in targets.most_common(6):
        print(f"target {key}  {ms:g} reported ms")
