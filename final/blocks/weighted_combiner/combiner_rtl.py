"""Check the synthesized combiner and its AXI-Lite controller with Vivado XSim."""

import os
from pathlib import Path
import subprocess

from waveflow.toolchain.toolchain import find_vivado_path


def run_rtl(work: Path, *, stalls: bool) -> None:
    work = work.resolve()
    source = Path(__file__).resolve().parent
    rtl = work / "combiner_prj/solution1/syn/verilog"
    if not (rtl / "weighted_combiner_stream.v").is_file():
        raise FileNotFoundError(f"No synthesized combiner in {rtl}")

    sim = work / ("rtl_stall" if stalls else "rtl")
    sim.mkdir(exist_ok=True)
    project = [f'verilog work "{path.as_posix()}"' for path in sorted(rtl.glob("*.v"))]
    benches = ["tb_combiner.sv"]
    if not stalls:
        benches.extend(["combiner_control.sv", "tb_combiner_control.sv"])
    project.extend(f'sv work "{(source / name).as_posix()}"' for name in benches)
    (sim / "combiner.prj").write_text("\n".join(project) + "\n", encoding="utf-8")

    launcher = find_vivado_path()
    if not launcher:
        raise FileNotFoundError("Set WAVEFLOW_VIVADO_PATH to the Vivado launcher.")
    bin_dir = Path(launcher).parent

    def run(tool, *args):
        program = bin_dir / (tool + (".bat" if os.name == "nt" else ""))
        subprocess.run([str(program), *args], cwd=sim, check=True)

    def simulate(top, marker):
        run("xelab", f"work.{top}", "-s", top)
        log = sim / (top + ".log")
        log.unlink(missing_ok=True)
        run("xsim", top, "--runall", "--log", log.name)
        if marker not in log.read_text(encoding="utf-8", errors="replace"):
            raise RuntimeError(f"{top} did not pass. See {log}")

    defines = ["--define", "COMBINER_STALLS"] if stalls else []
    run("xvlog", *defines, "--prj", "combiner.prj")
    simulate("tb_combiner", "PASS: RTL")
    if not stalls:
        simulate("tb_combiner_control", "PASS: AXI-Lite")
