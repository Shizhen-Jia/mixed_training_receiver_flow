"""Drive the synthesized alignment AXI-Lite and AXI-Stream interfaces in XSim."""

import os
from pathlib import Path
import re
import shutil
import subprocess

from waveflow.toolchain.toolchain import find_vivado_path


def write_register_map(control_rtl, include):
    """Use the offset assignments emitted for this specific HLS synthesis."""
    source = control_rtl.read_text(encoding="utf-8")
    registers = {key: int(value, 16) for key, value in re.findall(
        r"\bADDR_(\w+)\s*=\s*\d+'h([0-9a-fA-F]+)", source)}
    names = {
        "CONTROL": "AP_CTRL", "LENGTH": "LENGTH_R_DATA_0",
        "DELAY": "INTEGER_DELAY_DATA_0", "STEP": "PHASE_STEP_DATA_0",
        "ZERO": "PHASE_ZERO_DATA_0", "EPOCH": "RECORD_EPOCH_DATA_0",
        "FIRST": "WINDOW_FIRST_DATA_0", "END": "WINDOW_END_DATA_0",
        "VERSION": "CONFIG_ID_DATA_0", "GAP": "SOURCE_GAP_DATA_0", "TAPS": "TAPS_BASE",
    }
    for word in range(4):
        names[f"RESULT{word}"] = f"RESULT_DATA_{word}"
    missing = set(names.values()) - registers.keys()
    if missing:
        raise ValueError(f"Missing register offsets in {control_rtl}: {sorted(missing)}")
    width = max(registers.values()).bit_length()
    constants = [f"localparam int REG_ADDR_WIDTH = {width};"]
    for label, key in names.items():
        constants.append(f"localparam int REG_{label} = 'h{registers[key]:x};")
    include.write_text("\n".join(constants) + "\n", encoding="ascii")


def run_rtl(work: Path, *, stalls: bool, chain_rtl: Path | None = None) -> None:
    """Check one timing mode; optionally connect a synthesized M06 to the output."""
    work = work.resolve()
    source = Path(__file__).resolve().parent
    rtl = work / "alignment_prj/solution1/syn/verilog"
    mode = "rtl_chain" if chain_rtl is not None else "rtl"
    sim = work / (mode + ("_stall" if stalls else ""))
    sim.mkdir(exist_ok=True)
    write_register_map(rtl / "alignment_stream_control_s_axi.v", sim / "alignment_regs.svh")

    modules = sorted(rtl.glob("*.v"))
    benches = [source / "tb_alignment.sv"]
    defines = ["--define", "ALIGNMENT_STALLS"] if stalls else []
    if chain_rtl is not None:
        chain_rtl = chain_rtl.resolve()
        if not (chain_rtl / "weighted_combiner_stream.v").is_file():
            raise FileNotFoundError(f"Missing synthesized M06 in {chain_rtl}")
        modules.extend(sorted(chain_rtl.glob("*.v")))
        benches.append(source / "alignment_chain_check.sv")
        defines.extend(["--define", "ALIGNMENT_CHAIN"])
    for lookup in rtl.glob("*.dat"):
        shutil.copyfile(lookup, sim / lookup.name)
    project = [f'verilog work "{path.as_posix()}"' for path in modules]
    project.extend(f'sv work "{path.as_posix()}"' for path in benches)
    (sim / "alignment.prj").write_text("\n".join(project) + "\n", encoding="utf-8")

    launcher = find_vivado_path()
    if not launcher:
        raise FileNotFoundError("Set WAVEFLOW_VIVADO_PATH to the Vivado launcher.")
    bin_dir = Path(launcher).parent

    def run(tool, *args):
        program = bin_dir / (tool + (".bat" if os.name == "nt" else ""))
        subprocess.run([str(program), *args], cwd=sim, check=True)

    run("xvlog", *defines, "--include", ".", "--prj", "alignment.prj")
    run("xelab", "work.tb_alignment", "-s", "tb_alignment")
    log = sim / "tb_alignment.log"
    log.unlink(missing_ok=True)
    run("xsim", "tb_alignment", "--runall", "--log", log.name)
    if "PASS: RTL" not in log.read_text(encoding="utf-8", errors="replace"):
        raise RuntimeError(f"Alignment RTL check failed. See {log}")
