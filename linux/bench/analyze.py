"""Frame-time summary of a bench run: analyze.py <run dir> [<run dir> ...]

Gameplay starts at the first stats line with at least MIN_DRAWS draws a
frame; the first SETTLE seconds after it are left out (streaming, pipeline
builds). VIctory's stats lines each cover ~5 s, weighted here by frames.
"""
import re
import statistics
import sys
from datetime import datetime
from pathlib import Path

MIN_DRAWS = 1000
SETTLE = 30.0
OPENING = 110.0
# Streaming is done at the first of STEADY_LINES stats lines in a row at
# STEADY_FPS or more; steady play is measured from there.
STEADY_FPS = 18.0
STEADY_LINES = 3
# A window at the same place in every run (seconds after gameplay starts),
# for comparing runs whose streaming ends at different times.
WINDOW = (120.0, 180.0)
# Rendering warnings counted per run (label: text in the line).
WARNINGS = {
    "placed UAV not mirrored": "placed unordered texture view not mirrored",
    "texture changed unseen": "changed after its upload with nothing to tell of it",
    "pipeline method missing": "a pipeline creation method that is not implemented",
    "UAV unresolved": "could not resolve placed texture",
}
ANSI = re.compile(r"\x1b\[[0-9;]*m")
FPS = re.compile(r"^(\S+Z)\s+INFO victory_gpu::host: ([0-9.]+) fps, ([0-9.]+) ms/frame \(([0-9.]+) preparing.*?([0-9]+) draws/frame")
REC = re.compile(r"^(\S+Z)\s+INFO victory_gpu::copystat: recording per frame.*?([0-9.]+) ms waiting for pipelines.*?guards ([0-9.]+) ms")
ASK = re.compile(r"^(\S+Z)\s+INFO victory_gpu::host: asking about title memory per frame.*?(\d+) questions about holes.*?([0-9.]+) ms waiting for the guards")
HOLE = re.compile(r"questions about holes over 300 frames.*hits=(\d+) asked=(\d+)")


def when(stamp):
    return datetime.fromisoformat(stamp.replace("Z", "+00:00")).timestamp()


def pct(values, p):
    values = sorted(values)
    return values[min(len(values) - 1, int(p / 100 * len(values)))] if values else float("nan")


def settled_at(fps, start):
    """When streaming was done (see STEADY_FPS), or None."""
    after = [f for f in fps if f[0] >= start]
    for i in range(len(after) - STEADY_LINES + 1):
        if all(f[1] >= STEADY_FPS for f in after[i:i + STEADY_LINES]):
            return after[i][0]
    return None


def steady_seconds(run):
    """Seconds of steady play in a run's log so far (-1: not yet)."""
    try:
        text = (Path(run) / "log.txt").read_text(errors="replace")
    except OSError:
        return -1
    fps = [(when(m[1]), float(m[2])) + (0, 0, int(m[5])) for l in text.splitlines() if (m := FPS.match(ANSI.sub("", l)))]
    start = next((t for t, *_, d in fps if d >= MIN_DRAWS), None)
    done = settled_at(fps, start) if start is not None else None
    if done is None:
        return -1
    # Also not before the end of WINDOW: every run measures it.
    return min(fps[-1][0] - done, fps[-1][0] - (start + WINDOW[1]))


def usage(run, steady_from):
    """Resource use over steady play from <run>/usage.csv (sample.sh)."""
    path = Path(run) / "usage.csv"
    if not path.exists():
        return []
    rows = []
    for line in path.read_text().splitlines()[1:]:
        cells = line.split(",")
        if len(cells) < 10 or not cells[0]:
            continue
        rows.append([float(c) if c else None for c in cells])
    rows = [r for r in rows if r[0] >= steady_from]
    if not rows:
        return ["  resources: no samples in steady play"]

    def col(i):
        return [r[i] for r in rows if r[i] is not None]

    def stat(i, unit, scale=1.0, digits=0):
        v = col(i)
        if not v:
            return "?"
        return f"{statistics.median(v) * scale:.{digits}f}{unit} (peak {max(v) * scale:.{digits}f})"

    total = col(9)
    return [
        f"  resources (steady, {len(rows)} samples): game RAM {stat(1, ' GB', 1 / 1024, 1)}, "
        f"system RAM used {stat(8, ' GB', 1 / 1024, 1)} of {max(total) / 1024 if total else 0:.0f} GB",
        f"             game CPU {stat(2, ' %')} of one core = {stat(2, ' cores', 0.01, 1)}, {stat(3, ' threads')}",
        f"             VRAM {stat(4, ' GB', 1 / 1024, 1)}, GTT {stat(5, ' GB', 1 / 1024, 1)}, "
        f"GPU busy {stat(6, ' %')}, GPU clock {stat(7, ' MHz')}",
    ]


def summarize(run):
    lines = [ANSI.sub("", l) for l in (Path(run) / "log.txt").read_text(errors="replace").splitlines()]
    fps = [(when(m[1]), float(m[2]), float(m[3]), float(m[4]), int(m[5])) for l in lines if (m := FPS.match(l))]
    start = next((t for t, *_, d in fps if d >= MIN_DRAWS), None)
    first = fps[0][0] if fps else None
    out = [f"run {Path(run).name}"]
    info = Path(run) / "info.txt"
    if info.exists() and "INVALID" in info.read_text():
        out[0] += "   ** INVALID: the miner ran during it **"
    if start is None:
        out.append(f"  no gameplay reached ({len(fps)} stats lines; most draws/frame {max((d for *_, d in fps), default=0)})")
        return "\n".join(out), None
    play = [f for f in fps if f[0] >= start + SETTLE]
    out.append(f"  gameplay from {start - first:.0f} s after the first frame; {len(play)} stats lines after settling")
    if not play:
        return "\n".join(out), None
    ms = [f[2] for f in play]
    frames = sum(f[1] * 5 for f in play)
    secs = sum(f[1] * 5 * f[2] / 1000 for f in play)
    avg_fps = frames / secs if secs else float("nan")
    out.append(f"  ms/frame: median {statistics.median(ms):.1f}  mean {statistics.mean(ms):.1f}  p90 {pct(ms, 90):.1f}  worst {max(ms):.1f}")
    out.append(f"  fps over gameplay: {avg_fps:.2f}   preparing median {statistics.median(f[3] for f in play):.1f} ms")
    # The opening (scripted, the same every run: the world streams in, with
    # frames of seconds) and what follows it, apart.
    opening = [f for f in fps if start <= f[0] < start + OPENING]
    steady = [f for f in fps if f[0] >= start + OPENING]
    if opening:
        o_frames = sum(f[1] * 5 for f in opening)
        stalls = sum(1 for f in opening if f[2] >= 1000)
        out.append(f"  opening ({OPENING:.0f} s): {o_frames:.0f} frames, {o_frames / OPENING:.2f} fps, {stalls} windows of 1 s+ frames, worst {max(f[2] for f in opening):.0f} ms")
    if steady:
        s_frames = sum(f[1] * 5 for f in steady)
        s_secs = sum(f[1] * 5 * f[2] / 1000 for f in steady)
        out.append(f"  steady: {s_frames / s_secs:.2f} fps, median {statistics.median(f[2] for f in steady):.1f} ms, preparing median {statistics.median(f[3] for f in steady):.1f} ms ({len(steady)} lines)")
    done = settled_at(fps, start)
    if done is None:
        out.append(f"  streaming never done (no {STEADY_LINES} lines in a row at {STEADY_FPS:.0f}+ fps)")
    else:
        settled = [f for f in fps if f[0] >= done]
        st_frames = sum(f[1] * 5 for f in settled)
        st_secs = sum(f[1] * 5 * f[2] / 1000 for f in settled)
        out.append(f"  streaming done {done - start:.0f} s after gameplay; then {st_frames / st_secs:.2f} fps over {settled[-1][0] - done:.0f} s, "
                   f"median {statistics.median(f[2] for f in settled):.1f} ms, worst {max(f[2] for f in settled):.0f} ms")
    win = [f for f in fps if start + WINDOW[0] <= f[0] < start + WINDOW[1]]
    if win:
        w_frames = sum(f[1] * 5 for f in win)
        w_secs = sum(f[1] * 5 * f[2] / 1000 for f in win)
        out.append(f"  window {WINDOW[0]:.0f}-{WINDOW[1]:.0f} s after gameplay: {w_frames / w_secs:.2f} fps, median {statistics.median(f[2] for f in win):.1f} ms, worst {max(f[2] for f in win):.0f} ms")
    else:
        out.append(f"  window {WINDOW[0]:.0f}-{WINDOW[1]:.0f} s after gameplay: not reached")
    out.extend(usage(run, start + OPENING))
    counts = {k: sum(1 for l in lines if v in l) for k, v in WARNINGS.items()}
    out.append("  warnings: " + ", ".join(f"{k} {n}" for k, n in counts.items()))
    rec = [(when(m[1]), float(m[2]), float(m[3])) for l in lines if (m := REC.match(l))]
    rec = [r for r in rec if r[0] >= start + SETTLE]
    if rec:
        out.append(f"  waiting for pipelines median {statistics.median(r[1] for r in rec):.1f} ms, guards median {statistics.median(r[2] for r in rec):.1f} ms (all threads)")
    ask = [(when(m[1]), int(m[2]), float(m[3])) for l in lines if (m := ASK.match(l))]
    ask = [a for a in ask if a[0] >= start + SETTLE]
    if ask:
        out.append(f"  hole questions median {statistics.median(a[1] for a in ask):.0f}/frame, waiting for guards median {statistics.median(a[2] for a in ask):.1f} ms")
    holes = [(int(m[1]), int(m[2])) for l in lines if (m := HOLE.search(l))]
    if holes:
        h, a = sum(x[0] for x in holes), sum(x[1] for x in holes)
        out.append(f"  hole cache: {h} answered from memory, {a} asked ({100 * h / max(1, h + a):.0f}% hits)")
    # Texture lateness (crate::texlate): the last line of the run.
    tex = [l for l in lines if "textures shown, since the start" in l]
    if tex:
        t = re.sub(r"\x1b\[[0-9;]*m", "", tex[-1])
        def part(name):
            m = re.search(name + r": (\d+), mean (\d+) ms, half ([<>][\d ]+(?:ms|s)), 90% ([<>][\d ]+(?:ms|s))", t)
            return f"{m[1]} mean {int(m[2]) / 1000:.1f}s half {m[3].strip()} 90% {m[4].strip()}" if m else "?"
        out.append("  textures: ready " + part("memory there") + " | waited " + part("the same after waiting for memory"))
        out.append("            part->whole " + part("first viewed in part to shown whole") + " | noticed late " + part("last look that found the memory away to the upload"))
    errors = [l for l in lines if re.search(r"panicked|EXCEPTION|device removed|DEVICE_REMOVED|E5005", l)]
    if errors:
        out.append(f"  {len(errors)} error lines, first: {errors[0][:160]}")
    return "\n".join(out), avg_fps


if __name__ == "__main__":
    if sys.argv[1:2] == ["--steady-seconds"]:
        print(f"{steady_seconds(sys.argv[2]):.0f}")
        sys.exit(0)
    for run in sys.argv[1:]:
        print(summarize(run)[0])
