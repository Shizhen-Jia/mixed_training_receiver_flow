"""Generate M06 test vectors and run the selected verification stages."""

import argparse
from pathlib import Path

from combiner_golden import write_vectors


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--through", choices=("pysim", "csim", "csynth", "cosim", "cosim_stall"),
                        default="cosim_stall")
    stage = parser.parse_args().through
    source = Path(__file__).resolve().parent
    work = source / "build"
    work.mkdir(exist_ok=True)
    write_vectors(work / "vectors.txt")

    if stage != "pysim":
        from waveflow.toolchain import toolchain

        toolchain.run_vitis_hls(source / "run.tcl", work_dir=work, capture_output=False,
                                env={"COMBINER_THROUGH": stage})

    if stage in ("cosim", "cosim_stall"):
        from combiner_rtl import run_rtl

        run_rtl(work, stalls=False)
        if stage == "cosim_stall":
            run_rtl(work, stalls=True)
