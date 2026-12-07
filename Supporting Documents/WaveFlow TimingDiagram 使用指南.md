# 用 WaveFlow TimingDiagram 画数字时序图

`TimingDiagram` 把多路信号的变化时刻和值画在同一根时间轴上。读接收机接口时，可以沿着一条时钟上升沿，同时看 `TVALID`、`TREADY`、`TDATA` 和 `TLAST`，判断这一拍接收了哪个样本。设计阶段可以手写一小段预期行为，验证阶段也可以把 RTL 仿真记录的波形送进同一个绘图接口。图中的延迟和握手时刻都来自输入数据。

本文核对了本机 Conda 环境 `advhdw` 中的 WaveFlow `0.1.0`，安装记录对应 Git 提交 `62dd73ce10be`。在 PowerShell 中运行下面的命令，可以看到实际加载的文件位置。[该版本的绘图源码](https://github.com/sdrangan/waveflow/blob/62dd73ce10be718468c48154749d3ccd3647d37c/waveflow/utils/timing.py)

```powershell
conda run -n advhdw python -c "import waveflow.utils.timing as t; print(t.__file__)"
```

## 1. 一行波形怎样表示

| 对象 | 写法 | 在图上看到什么 |
| --- | --- | --- |
| 普通信号 `SigTimingInfo` | `SigTimingInfo("ready", [0, 12, 25], ["0", "1", "0"])` | 从 0 到 12 为低，12 到 25 为高，25 起恢复低电平。时间数组写的是变化时刻。 |
| 时钟 `ClkSig` | `ClkSig("clk", period=10, ncycles=3, start_rising=False)` | 每半周期翻转一次，从低电平开始。调用 `clk_periods()` 得到三个上升沿时刻 `[5, 15, 25]`。 |
| 整张图 `TimingDiagram` | `td.add_signals([clk, ready])` | 按添加顺序自上而下排列。每个信号用名字索引，重复添加同名信号会替换原来的数据。 |

`times[i]` 与 `values[i]` 一一对应。时间按递增顺序写，值用字符串。每个值从自己的时间点一直保持到下一个时间点，最后一个值保持到绘图窗口右边界。保持很多拍的值只需写一次。如果想逐拍显示数据框，也可以在每拍重复写入同一个总线标签。

画法取决于**整行出现过的值**。一行仅含 `"0"`、`"1"`、`"x"`、`"z"` 及对应大写字母时，0 和 1 画成低、高电平。`"x"`（未知）和 `"z"`（高阻）都画成灰块，图形本身无法区分两者。含有其他字符串的行按总线绘制，例如 `"0x00"`、`"0x01"` 或 `"sample A"` 会显示在数据框里。一条多位总线恰好只出现数值 0、1 时，用 `"0x0"`、`"0x1"` 就能保留总线外观。

## 2. 手画三次传输，看清反压与帧尾

下图来自项目的 Unit 5。按横轴的周期编号读，接收端在第 1、3、5 拍分别收下 `1st`、`2nd`、`3rd`。第 4 拍发送端已经给出 `3rd` 并拉高 `TLAST`，但 `TREADY=0`。它必须继续保持帧尾数据和标志，到第 5 拍握手才完成这一帧。[课程绘图脚本中的 tlast_solution](../units/unit05_fifo/figs/make_figs.py)

![AXI4-Stream 三个数据字的逐拍波形。第 2、4 拍反压，第 1、3、5 拍传输，第 5 拍接收帧尾。](../units/unit05_fifo/figs/tlast_solution.png)

下面重画同一组握手。为了看清采样先后，示例把时钟设为初始低电平，把控制和数据的变化放在每个 10 ns 周期的起点。这样上升沿落在周期中间，纵向虚线经过的都是已经稳定的值。将代码保存为 `axis_timing.py`，运行 `conda run -n advhdw python axis_timing.py` 即可在当前目录生成图。

```python
import matplotlib.pyplot as plt
from waveflow.utils.timing import ClkSig, SigTimingInfo, TimingDiagram

clk = ClkSig("clk", period=10, ncycles=6, start_rising=False)
valid = SigTimingInfo("TVALID", [0, 10], ["0", "1"])
ready = SigTimingInfo("TREADY", [0, 10, 20, 30, 40, 50],
                      ["0", "1", "0", "1", "0", "1"])
last = SigTimingInfo("TLAST", [0, 40], ["0", "1"])
data = SigTimingInfo("TDATA", [0, 10, 20, 40], ["x", "1st", "2nd", "3rd"])

td = TimingDiagram(time_unit="ns")
td.add_signal(clk)
td.add_signals([valid, ready, last, data])
ax = td.plot_signals(trange=(0, 60), fig_width=9, row_height=0.55)
for start in (20, 40):
    td.add_patch("TDATA", time=[start, start + 10],
                 facecolor="#e6a14a", alpha=0.35)
ax.set_xticks(clk.clk_periods())
ax.set_xlabel("Time (ns)")
ax.figure.savefig("axis_timing.png", dpi=160, bbox_inches="tight")
plt.close(ax.figure)
```

| 上升沿 | TVALID | TREADY | TDATA | TLAST | 接收端发生了什么 |
| --- | --- | --- | --- | --- | --- |
| 5 ns | 0 | 0 | x | 0 | 空闲，没有有效数据 |
| 15 ns | 1 | 1 | 1st | 0 | 收下第一个字 |
| 25 ns | 1 | 0 | 2nd | 0 | 等待，发送端保持第二个字 |
| 35 ns | 1 | 1 | 2nd | 0 | 收下第二个字 |
| 45 ns | 1 | 0 | 3rd | 1 | 等待，发送端保持第三个字和帧尾标志 |
| 55 ns | 1 | 1 | 3rd | 1 | 收下第三个字，帧结束 |

这份代码让 `"3rd"` 从 40 ns 起占一个连续的数据框。框里经过两条采样虚线，但只发生一次传输。给接收机 FFT 的输入或输出计数时，也要在时钟上升沿检查对应接口的 `TVALID && TREADY`，再看这一字的 `TLAST`。项目的 FFT 测试台给出了端口和测试信号的对应关系。[FFT RTL 测试台](../blocks/fft/tb_fft.sv)

## 3. 从 VCD 画出 RTL 仿真波形

有了 VCD（Value Change Dump，信号变化记录），可以直接使用文件里的时刻和值。下面选择 WaveFlow 自带的 `dump_poly.vcd`，它记录了多项式模块的一次 RTL 仿真。把代码存为 `plot_vcd.py`，再把 VCD 路径作为命令行参数传入。[上游示例 VCD](https://github.com/sdrangan/waveflow/blob/62dd73ce10be718468c48154749d3ccd3647d37c/examples/timing/dump_poly.vcd) · [该版本的 VcdParser 源码](https://github.com/sdrangan/waveflow/blob/62dd73ce10be718468c48154749d3ccd3647d37c/waveflow/utils/vcd.py)

```python
import sys

import matplotlib.pyplot as plt
from vcdvcd import VCDVCD
from waveflow.utils.timing import TimingDiagram
from waveflow.utils.vcd import VcdParser

vcd = VCDVCD(sys.argv[1])
parser = VcdParser(vcd)
parser.time_scale = 1000  # 1 ps per VCD tick, 1000 ticks per ns
top = "apatb_poly_top."
parser.add_clock_signal(top + "ap_clk")
parser.add_signal(top + "in_stream_TVALID", short_name="TVALID")
parser.add_signal(top + "in_stream_TREADY", short_name="TREADY")
parser.add_signal(top + "in_stream_TDATA[31:0]", short_name="TDATA",
                  numeric_type="uint", numeric_fmt_str="0x%08X")

td = TimingDiagram(time_unit="ns")
td.add_signals(parser.get_td_signals())
ax = td.plot_signals(trange=(115, 175), fig_width=10)
ax.set_xlabel("Time (ns)")
ax.figure.savefig("poly_input.png", dpi=160, bbox_inches="tight")
plt.close(ax.figure)
```

本机已有这份输入文件。在保存脚本的目录运行以下命令即可生成 `poly_input.png`。一个可以核对的细节是，125.1 ns 时 `TVALID` 拉高，`TDATA` 变成 `0x0000002A`，一直保持到 145 ns。

```powershell
conda run -n advhdw python plot_vcd.py "E:\advHDW\.updates\20261118\waveflow-source\examples\timing\dump_poly.vcd"
```

换成接收机的 VCD 时，先用 `print(vcd.signals)` 找出文件实际记录的完整层次名和位宽后缀，再替换 `top` 及所选信号。用 `print(vcd.timescale)` 核对时间刻度，然后**在添加信号之前**设定 `parser.time_scale`。解析器把原始时间戳除以这个数。如果每个刻度是 1 ns，横轴也用 ns，就填 `1`。最后把 `trange` 移到要看的那次握手附近。

## 4. 调窗口、时钟网格与高亮

| 想调整什么 | 本机版本的做法 |
| --- | --- |
| 显示完整的末拍 | 用 `trange=(起点, 终点)` 指定窗口。默认右端取所有信号最后一个记录时刻的最大值。只画一个 10 ns、6 周期的时钟时，最后一次翻转在 55 ns，显式给出 60 ns 才能看到最后半拍。 |
| 时钟网格与单位 | `add_clk_grid=True` 是默认值。绘图器使用第一条标为时钟的信号，为其中值为 `"1"` 的记录画竖虚线。对 `ClkSig`，这些就是上升沿。`time_unit` 保存单位名称，横轴标题用 `ax.set_xlabel(...)` 设置，数值换算由调用方处理。 |
| 总线文字太密 | 缩小时间窗口，或用 `text_mode="never"` 隐藏数据框文字。`"always"` 是默认值，`"auto"` 按区段宽度决定是否显示。`text_scale_factor` 越大，显示条件越严格。 |
| 高亮一个区间 | 先调用 `plot_signals()`，让对象记录各行的位置，再调用 `add_patch()`。手画例中的 `time=[20, 30]` 只覆盖一次等待。若改用 `ind=2`，则按 `TDATA.times` 从索引 2 画到下一个变化点，即 20–40 ns。这里的索引从 0 开始，按所选信号自己的时间数组计数。 |
| 跨多行标出同一段时间 | 例如 `td.add_patch(["TDATA", "TVALID"], time=[40, 50], color="orange", alpha=0.15)`。这个版本取第一个信号的下边界和第二个信号的上边界，所以列表按图中从下到上的顺序写。 |
| 放进报告或子图 | `plot_signals()` 返回 Matplotlib 的 `Axes`。用 `ax.figure.savefig("timing.svg", bbox_inches="tight")` 可导出矢量图。已有子图时传 `ax=已有坐标轴`，由外层 Figure 控制尺寸。 |

若要画寄存器传播延迟，输入方式与握手图相同。例如，时钟在 10 ns 采样，模型规定输出在 12 ns 稳定，就把 12 ns 写进输出信号的 `times`。本项目的 Unit 6 用这种写法逐行对齐时钟、寄存器和组合逻辑的波形。[Unit 6 延迟与波形示例](../units/unit06_timing/figs/make_figs.py) · [WaveFlow 官方时序图教程](https://sdrangan.github.io/waveflow/docs/guide/timing/timing.html)
