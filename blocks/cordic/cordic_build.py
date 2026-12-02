"""Generate vectors, then run the requested Vitis stages through WaveFlow."""

import argparse
from pathlib import Path

from cordic_golden import write_vectors


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    stages = ["pysim", "csim", "csynth", "cosim", "cosim_stall"]
    parser.add_argument("--through", choices=stages, default="cosim")
    stage = parser.parse_args().through

    source = Path(__file__).resolve().parent
    work = source / "build"
    work.mkdir(exist_ok=True)
    write_vectors(work / "vectors.txt")

    if stage != "pysim":
        from waveflow.toolchain import toolchain

        toolchain.run_vitis_hls(source / "run.tcl", work_dir=work, capture_output=False,
                                env={"CORDIC_THROUGH": stage})
