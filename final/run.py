"""Run the receiver tests from a clean checkout. Generated files stay under build/."""

import argparse
from pathlib import Path
import shutil
import subprocess
import sys

ROOT = Path(__file__).resolve().parent
BLOCKS = {"cordic": "cordic", "fft": "fft", "weighted_combiner": "combiner", "alignment": "alignment"}


def run(command, directory, log):
    """Keep full diagnostic output locally and display the relevant checks."""
    print(f"Running {directory.name}: {' '.join(map(str, command))}", flush=True)
    log.parent.mkdir(parents=True, exist_ok=True)
    with log.open("wb") as stream:
        result = subprocess.run(command, cwd=directory, stdout=stream, stderr=subprocess.STDOUT)
    lines = log.read_text(encoding="utf-8", errors="replace").splitlines()
    if result.returncode:
        print("\n".join(lines[-25:]))
        raise RuntimeError(f"Command failed. See {log}")
    for line in lines:
        if line.startswith(("PASS:", "M01 PASS", "Nominal frame", "Independent test", "Multitone",
                            "White-noise", "CHAIN nominal", "First-to-second", "1156 samples")):
            print(line, flush=True)


def test_block(name, stage):
    directory = ROOT / "blocks" / name
    build = directory / "build"
    driver = [sys.executable, f"{BLOCKS[name]}_build.py", "--through"]
    if stage in ("pysim", "csim", "csynth"):
        modes = [stage]
    elif name in ("cordic", "fft"):
        # These drivers choose one traffic pattern per invocation.
        modes = ["cosim", "cosim_stall"]
    elif name == "alignment":
        modes = ["chain"]
    else:
        modes = ["cosim_stall"]
    for mode in modes:
        run([*driver, mode], directory, build / f"{mode}.log")
        if name == "cordic" and mode in ("cosim", "cosim_stall"):
            # Vitis overwrites the continuous results in the second run.
            report = build / "cordic_prj/solution1/sim/report"
            for file in ("cordic_stream_cosim.rpt", "verilog/result.transaction.rpt"):
                target = build / mode / Path(file).name
                target.parent.mkdir(exist_ok=True)
                shutil.copyfile(report / file, target)
    if stage == "impl" and (directory / "implement.tcl").is_file():
        from waveflow.toolchain.toolchain import find_vivado_path

        vivado = find_vivado_path()
        if not vivado:
            raise FileNotFoundError("Set WAVEFLOW_VIVADO_PATH to the Vivado launcher.")
        work = build / "impl"
        work.mkdir(exist_ok=True)
        run([str(vivado), "-mode", "batch", "-source", "../../implement.tcl"], work, work / "route.log")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--through", choices=["pysim", "csim", "csynth", "rtl", "impl"], default="pysim")
    parser.add_argument("--block", choices=list(BLOCKS), help="Default: run all four blocks.")
    args = parser.parse_args()
    for block in [args.block] if args.block else BLOCKS:
        test_block(block, args.through)
    print(f"Completed {args.through} for {args.block or 'all blocks'}.")
