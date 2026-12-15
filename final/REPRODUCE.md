# Reproducing the receiver tests

[Project overview](README.md) · [Pass criteria](plans/testbench.md) · [Published measurements](results/README.md)

## Python tests

Use Git and a Python 3.12 environment. The recorded run used Python 3.12.14, NumPy 2.5.3 and the [WaveFlow commit pinned in requirements.txt](requirements.txt). The FFT reference imports WaveFlow even for Python-only runs. The following PowerShell commands start from an empty working directory. A short checkout path helps Windows tools handle generated file names.

```powershell
git clone --depth 1 https://github.com/Shizhen-Jia/mixed_training_receiver_flow.git rx
Set-Location rx/final
py -3.12 -m venv .venv
.\.venv\Scripts\Activate.ps1
python -m pip install -r requirements.txt
python run.py --through pysim
```

An existing Python 3.12 environment also works. Keep Python assertions enabled. The scripts generate their own inputs, integer reference values and metadata under `blocks/<block>/build/`. They need no recorded signal files. The expected populations are 1,156 rotations, 16 transforms with 65,536 total outputs, 5,315 standalone combiner samples and 3,246 aligned pairs from 18,000 raw pairs.

## FPGA tools

The recorded run used AMD Vitis HLS and Vivado with XSim, release 2025.1.1, on Windows. Install support for `xc7z020clg400-1` and the Vitis DSP L1 FFT headers. WaveFlow locates the launchers. To select the same layout explicitly, adjust the installation root as needed.

```powershell
$amd = 'C:\Xilinx\2025.1.1'
$env:WAVEFLOW_VITIS_PATH = "$amd\Vitis\bin\vitis-run.bat"
$env:WAVEFLOW_VIVADO_PATH = "$amd\Vivado\bin\vivado.bat"
$env:WF_VITIS_LIBS = "$amd\Vitis\tps\xf_dsp\L1\include\hw\vitis_fft\fixed"
Test-Path "$env:WF_VITIS_LIBS\vitis_fft\hls_ssr_fft.hpp"
python run.py --through impl
python collect.py
```

`Test-Path` should print `True`. The WaveFlow Python package supplies the C++ adapter. The FFT butterfly implementation comes from the installed AMD headers. No board is needed. Use a clean checkout when collecting a new set of results so that all reports refer to the same sources.

## What the runner executes

Each command includes the preceding stages. The default is `pysim`. To restrict a run, append `--block cordic`, `--block fft`, `--block weighted_combiner` or `--block alignment`. For example, `python run.py --through rtl --block alignment` also synthesizes M06 for the connected test. Run the commands sequentially because the alignment and combiner tests share that synthesis directory.

| Last stage | Work performed by [run.py](run.py) |
| --- | --- |
| `pysim` | Generate deterministic vectors, compare algorithm references and check numerical bounds. |
| `csim` | Run the C++ testbench on those vectors through Vitis. |
| `csynth` | Synthesize each HLS top at a 10 ns period. |
| `rtl` | Run both CORDIC C/RTL co-simulations, both FFT XSim modes, the M06 data and AXI4-Lite benches, standalone M03 tests and the stalled M03 → M06 test. |
| `impl` | Also run independent Vivado out-of-context synthesis, placement, routing, utilization and setup/hold checks for M03 and controlled M06. |

The block drivers select the stage in their local Tcl flows. See [CORDIC](blocks/cordic/run.tcl), [FFT](blocks/fft/run.tcl), [M03](blocks/alignment/run.tcl) and [M06](blocks/weighted_combiner/run.tcl). CORDIC and FFT run the two traffic patterns in separate invocations. The runner saves each CORDIC transaction report before Vitis can replace it. The [M03](blocks/alignment/implement.tcl) and [M06](blocks/weighted_combiner/implement.tcl) implementation scripts use the generated Verilog.

## Inspecting a run

A failing command stops the runner and prints the end of its diagnostic log. Full output stays in each block's ignored `build/` directory. Look in `*_prj/solution1/csim/report`, `*_prj/solution1/syn/report`, the simulation subdirectories and `impl/`. The [published evidence](results/evidence.md) uses the exact paths relative to this directory.

Run [collect.py](collect.py) only after all four blocks complete through `impl`. It requires the named completion messages and report rows and replaces `results/evidence.md`. The [vector hashes](results/evidence.md#test-vectors) identify the inputs and expected outputs, with line endings normalized to LF. Compare the regenerated excerpts against the [evaluation tables](results/README.md) before updating those tables. Random stalls, tool versions, routing and report timestamps can change the observations. The checked sample counts, integer values and framing requirements stay fixed.
