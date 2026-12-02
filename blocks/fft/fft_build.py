"""Check FFT vectors, then run the requested Vitis HLS stages through WaveFlow."""

import argparse
import os
from pathlib import Path

from fft_golden import write_vectors


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--through", choices=["pysim", "csim", "csynth", "cosim", "cosim_stall"],
                        default="cosim")
    stage = parser.parse_args().through
    source = Path(__file__).resolve().parent
    work = source / "build"
    work.mkdir(exist_ok=True)
    write_vectors(work / "vectors.txt")

    if stage != "pysim":
        from waveflow.build import vitis_l1_step
        from waveflow.toolchain import toolchain

        launcher = toolchain.find_vitis_path()
        if not launcher:
            raise FileNotFoundError("Set WAVEFLOW_VITIS_PATH to the Vitis HLS launcher.")
        os.environ.setdefault("XILINX_VITIS", str(Path(launcher).parents[1]))
        includes = {"FFT_WAVEFLOW_INCLUDE": str(Path(vitis_l1_step.__file__).parent),
                    "FFT_VENDOR_INCLUDE": str(vitis_l1_step.vitis_fft_include_dir())}
        toolchain.run_vitis_hls(source / "run.tcl", work_dir=work, capture_output=False,
                                env={"FFT_THROUGH": stage, **includes})
        if stage in ("cosim", "cosim_stall"):
            from fft_rtl import run_rtl

            run_rtl(work, stalled=(stage == "cosim_stall"))
