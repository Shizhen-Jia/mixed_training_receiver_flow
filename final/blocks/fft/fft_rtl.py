"""Run the synthesized Verilog and the AXI testbench in Vivado XSim."""

import os
from pathlib import Path
import shutil
import subprocess

from waveflow.toolchain.toolchain import find_vivado_path


def run_rtl(work, stalled):
    rtl = work / "fft_prj/solution1/syn/verilog"
    sim = work / "rtl"
    sim.mkdir(exist_ok=True)
    for rom in rtl.glob("*.dat"):
        shutil.copyfile(rom, sim / rom.name)
    files = [f'verilog work "{p.as_posix()}"' for p in sorted(rtl.glob("*.v"))]
    bench = Path(__file__).with_name("tb_fft.sv").resolve()
    files.append(f'sv work "{bench.as_posix()}"')
    (sim / "fft.prj").write_text("\n".join(files) + "\n", encoding="utf-8")

    vivado = find_vivado_path()
    if not vivado:
        raise FileNotFoundError("Set WAVEFLOW_VIVADO_PATH to the Vivado launcher.")
    bin_dir = Path(vivado).parent

    def run(tool, *args):
        program = bin_dir / (tool + (".bat" if os.name == "nt" else ""))
        subprocess.run([str(program), *args], cwd=sim, check=True)

    defines = ["--define", "FFT_RANDOM_STALL"] if stalled else []
    run("xvlog", *defines, "--prj", "fft.prj")
    run("xelab", "work.tb_fft", "-s", "fft_sim")
    log = sim / ("fft_stall.log" if stalled else "fft_sim.log")
    log.unlink(missing_ok=True)
    run("xsim", "fft_sim", "--runall", "--log", log.name)
    if "PASS: RTL" not in log.read_text(encoding="utf-8", errors="replace"):
        raise RuntimeError(f"RTL did not pass. See {log}")
