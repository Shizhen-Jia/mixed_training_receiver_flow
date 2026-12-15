"""Extract portable report rows from a completed run and check the tested population."""

from hashlib import sha256
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parent
BLOCKS = ROOT / "blocks"
REPORT = ROOT / "results" / "evidence.md"
lines = [
    "# Simulation and synthesis excerpts",
    "",
    "These are selected lines from the named local reports. The paths start at the project "
    "directory. [collect.py](../collect.py) strips outer whitespace and omits build chatter. "
    "The [evaluation](README.md) interprets the results.",
    "",
]


def extract(path, *patterns, first_only=(), optional=()):
    """Fail on missing evidence. Preserve the report order and do not repeat matched rows."""
    data = path.read_text(encoding="utf-8", errors="replace").splitlines()
    matches = set()
    for pattern in (*patterns, *first_only, *optional):
        indexes = [n for n, row in enumerate(data) if re.search(pattern, row.strip())]
        if not indexes and pattern not in optional:
            raise ValueError(f"{path}: missing {pattern!r}")
        matches.update(indexes[:1] if pattern in first_only else indexes)
    selected = list(dict.fromkeys(data[n].strip() for n in sorted(matches)))
    lines.extend(["### `" + path.relative_to(ROOT).as_posix() + "`", "", "```text", *selected, "```", ""])
    return selected


def synthesis(build, project, top, loops):
    solution = build / f"{project}_prj/solution1"
    report = solution / "syn/report"
    extract(solution / f"csim/report/{top}_csim.log", r"^PASS:", r"CSim done with 0 errors")
    details = []
    if project == "alignment":
        details = [r"^\|\s*Memory\s*\|.*Words", r"^\|(coefficients|derotated|reference)_U\s*\|"]
    if project == "fft":
        details = [r"^\|\s*Latency \(cycles\).*Interval", r"^\|\s*\?\s*\|.*dataflow\|",
                   r"^\|(read_frame|write_frame|vitis_fft_task_\w+)_U0\s*\|.*(rewind|dataflow)",
                   r"^\|\s*Name\s*\|.*Depth.*Bits", r"^\|(in|out)_lanes_\w*\s*\|"]
    extract(report / f"{top}_csynth.rpt", r"^\* (Date|Version|Target device):",
            r"^\|\s*Clock\s*\|", r"^\|ap_clk\s*\|.*ns", r"^\|\s*Name\s*\|\s*BRAM_18K\| DSP",
            r"^\|Total\s*\|(?:\s*\d+\|){5}$", r"^\|Available\s*\|", *details)
    if project == "fft":
        # The two adapters can have identical auto-generated loop names.
        for adapter in ["read_frame", "write_frame"]:
            extract(report / f"{adapter}_csynth.rpt", r"^\|.*Iteration.*Initiation Interval",
                    r"^\|\s*Loop Name.*achieved", r"^\|-\s+.*\|\s*4096\|\s*yes\|")
    else:
        extract(report / "csynth.rpt", r"^\|\s*Modules\s*\|.*Iteration", r"^\|\s*& Loops\s*\|",
                *(r"^\|\s*o " + loop + r"\s+\|" for loop in loops))


def implementation(build):
    impl = build / "impl"
    timing = impl / "timing.rpt"
    header = r"^WNS\(ns\)\s+TNS"
    values = r"^-?\d+\.\d+\s+-?\d+\.\d+\s+\d+\s+\d+\s+-?\d+\.\d+\s+[-.\d]+\s+\d+\s+\d+\s+[-.\d]+\s+[-.\d]+\s+\d+\s+\d+$"
    extract(timing, header, values, r"^There are \d+ register/latch pins with no clock",
            r"^There are \d+ input ports with no input delay specified",
            r"^There are \d+ ports with no output delay specified",
            first_only=(r"^Source:", r"^Destination:", r"^Data Path Delay:"))
    extract(impl / "utilization.rpt", first_only=(r"^\|\s*Site Type\s*\|.*Used.*Available",
            r"^\|\s*Slice LUTs\s*\|", r"^\|\s*Slice Registers\s*\|",
            r"^\|\s*Block RAM Tile\s*\|", r"^\|\s*DSPs\s*\|"))
    nets = extract(impl / "route_status.rpt", "# of routable nets", "# of fully routed nets",
                   r"# of nets with routing errors.*:\s+0\s*:")
    if len(nets) != 3 or nets[0].split(":")[1].strip() != nets[1].split(":")[1].strip():
        raise ValueError(f"Incomplete routing in {impl}")
    extract(impl / "route.log", r"^M0[36] .*slack:", r"^PASS: M0[36]")


def cordic():
    lines.extend(["## CORDIC", ""])
    build = BLOCKS / "cordic/build"
    synthesis(build, "cordic", "cordic_stream", ["samples"])
    for mode in ["cosim", "cosim_stall"]:
        extract(build / f"{mode}.log", "^1156 samples, max complex error", "^PASS: 6 frames, 1156 samples",
                "C/RTL co-simulation finished: PASS")
        extract(build / mode / "cordic_stream_cosim.rpt", r"Latency\(Clock Cycles\)", r"^\+\s*RTL\s*\+",
                r"^\|.*min\s*\|.*avg\s*\|.*max\s*\|", r"^\|\s*Verilog\|\s*Pass")
        rows = extract(build / mode / "result.transaction.rpt", r"^latency", r"^transaction")
        if len(rows) != 7:
            raise ValueError("Expected six transaction rows and one header")


def fft():
    lines.extend(["## FFT and IFFT", ""])
    build = BLOCKS / "fft/build"
    synthesis(build, "fft", "fft_stream", [])
    extract(build / "cosim.log", "^M01 PASS:", "^PASS: 16 frames, 65536 expected outputs",
            optional=(r"^WARNING: \[HLS 200-471\] Dataflow form checks",))
    for log in ["fft_sim.log", "fft_stall.log"]:
        rows = extract(build / "rtl" / log, r"^Frame \d+:", r"^PASS: RTL matched 16 frames")
        frames = [re.fullmatch(r"Frame (\d+): (\d+) input, 4096 output, (\d+) cycles", s)
                  for s in rows if s.startswith("Frame ")]
        if [int(m[1]) for m in frames if m] != list(range(16)):
            raise ValueError("Expected 16 full transforms in order")
        cycles = [int(m[3]) for m in frames]
        lines.extend([f"Derived from the 16 rows above, 65,536 outputs in {sum(cycles):,} counted cycles. "
                      f"Range {min(cycles):,} to {max(cycles):,} cycles per transform.", ""])


def combiner():
    lines.extend(["## Weighted combiner", ""])
    build = BLOCKS / "weighted_combiner/build"
    synthesis(build, "combiner", "weighted_combiner_stream", ["samples"])
    extract(build / "cosim_stall.log", r"^Independent test:", r"^PASS: 14 frames, 5315 bit-exact samples")
    for mode in ["rtl", "rtl_stall"]:
        extract(build / mode / "tb_combiner.log", "^First input-to-output", "^PASS: RTL 14 frames, 5315 samples")
    extract(build / "rtl/tb_combiner_control.log", "^PASS: AXI-Lite")
    implementation(build)


def alignment():
    lines.extend(["## Alignment and connected residual path", ""])
    build = BLOCKS / "alignment/build"
    synthesis(build, "alignment", "alignment_stream", ["load_taps", "capture", "emit", "fir"])
    extract(build / "chain.log", "^Multitone cfg", "^White-noise FIR", "^PASS: 26 frames, 18000 captured pairs")
    extract(build / "rtl/alignment_regs.svh", "^localparam int REG_")
    for mode in ["rtl", "rtl_stall", "rtl_chain_stall"]:
        checks = ["^Nominal frame id 1 outputs 1222", "^First-to-second configuration",
                  "^PASS: RTL 26 frames, 3246 aligned pairs"]
        if mode == "rtl_chain_stall":
            checks.extend(["^CHAIN nominal", "^PASS: CHAIN 13 residual frames, 3246 residual words, 13 empty frames"])
        extract(build / mode / "tb_alignment.log", *checks)
    implementation(build)


def vector_hashes():
    """Identify the exact test inputs and expected outputs across platforms."""
    lines.extend(["## Test vectors", "", "SHA-256 of each generated file after normalizing CRLF to LF.",
                  "", "| File | SHA-256 |", "| --- | --- |"])
    for block in ["cordic", "fft", "weighted_combiner", "alignment"]:
        vectors = BLOCKS / block / "build/vectors.txt"
        digest = sha256(vectors.read_bytes().replace(b"\r\n", b"\n")).hexdigest()
        lines.append(f"| {vectors.relative_to(ROOT).as_posix()} | {digest} |")
    lines.append("")


if __name__ == "__main__":
    cordic()
    fft()
    combiner()
    alignment()
    vector_hashes()
    REPORT.parent.mkdir(exist_ok=True)
    REPORT.write_text("\n".join(lines), encoding="utf-8", newline="\n")
    print(f"Wrote {REPORT}")
