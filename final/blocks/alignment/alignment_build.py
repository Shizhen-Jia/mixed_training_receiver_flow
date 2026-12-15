"""Run the M03 reference, Vitis HLS, XSim, and the M03 to M06 connection test."""

import argparse
from pathlib import Path
import subprocess
import sys

from alignment_golden import write_vectors


if __name__ == "__main__":
    stages = ("pysim", "csim", "csynth", "cosim", "cosim_stall", "chain")
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--through", choices=stages, default="chain")
    stage = parser.parse_args().through
    source = Path(__file__).resolve().parent
    work = source / "build"
    work.mkdir(exist_ok=True)
    write_vectors(work / "vectors.txt")

    if stage != "pysim":
        from waveflow.toolchain import toolchain

        toolchain.run_vitis_hls(source / "run.tcl", work_dir=work, capture_output=False,
                                env={"ALIGNMENT_THROUGH": stage})
    if stage in ("cosim", "cosim_stall", "chain"):
        from alignment_rtl import run_rtl

        run_rtl(work, stalls=False)
        if stage != "cosim":
            run_rtl(work, stalls=True)
        if stage == "chain":
            combiner = source.parent / "weighted_combiner"
            # Let Vitis resolve its own source dependencies before connecting both RTL designs.
            subprocess.run([sys.executable, str(combiner / "combiner_build.py"),
                            "--through", "csynth"], cwd=combiner, check=True)
            run_rtl(work, stalls=True, chain_rtl=combiner / "build/combiner_prj/solution1/syn/verilog")
