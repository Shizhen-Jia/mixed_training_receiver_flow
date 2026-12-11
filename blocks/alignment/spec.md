# M03 双支路 delay/Doppler 对齐

[接收机设计 §4.3](../../mixed_training_receiver_flow.md#43-m03-interference-delay-doppler-alignment) 的输入是两路同时采集的复数 IQ 和一组已估计的参数。M03 保留支路 1 的样点，在支路 2 的原始样点上用已有 CORDIC 去除相对 Doppler，再按有符号 delay 读取 96 抽头 FIR 的输入。每个输出字包含同一时间索引上的两路 IQ，可直接送入 [M06](../weighted_combiner/spec.md) 或送给 M04 做协方差累加。[HLS 内核](alignment.cpp)

## 延时方向和有效区间

令记录长度为 $L$，原始首索引为 $e$，候选延时 $\delta=d+\mu$，其中 $d=\lfloor\delta\rfloor$，$0\leq\mu<1$。$f$ 以 cycles/sample 表示。去旋转的初相 $\phi_0$ 对应绝对索引 0。对于记录内索引 $m,n$，实现的运算为

$$
u[m]=R_2[m]\exp\{j(\phi_0-2\pi f(e+m))\},\qquad
z_1[n]=R_1[n],\qquad z_2[n]=\sum_{t=0}^{95} h_\mu[t]u[n+d+t-47].
$$

PS 生成 $h_\mu[t]$。用形状参数 9 的 96 点 Kaiser 窗乘 $\operatorname{sinc}(t-47-\mu)$（其中 sinc 的自变量以 $\pi$ 归一化），再除以系数和，使浮点滤波器的直流增益为 1。正 delay 提前读取支路 2。例如 $+1$ 取 $u[n+1]$，$-0.25$ 使用 $d=-1,\mu=0.75$。这版采用固定 96 点支持区间，即使整数 delay 也保留相同的边缘规则。首尾只保留 FIR 能直接从记录中取到全部样点的位置。

默认输出局部半开区间为

$$
[a,b)=\left[\max(0,47-d),\ \min(L,L-48-d)\right).
$$

给定局部窗口 `[window_first, window_end)` 时，再与上式取交集。`(0,0)` 选择完整支持区间。若需让 M02 在同一有效集上评估多个候选，先取所有候选支持区间的交集，将该窗口用于每次评估。分帧重放时保留绝对首索引，并从原记录补足 FIR 的前后样点。

### 计划中的固定几何配置

对于 1,536 对样点、$\delta=+266.4696$、$f=-7875.6/585937.5$，有 $d=266,\mu=0.4696$，完整有效区间为 `[0,1222)`。输出第一个样点时，参考支路读索引 0，支路 2 的 FIR 读索引 219 到 314。最后一个输出读支路 2 索引 1440 到 1535。配置可由 [Python 模型](alignment_golden.py) 生成。

```python
from alignment_golden import make_config

cfg = make_config(1536, delay=266.4696, doppler=-7875.6 / 585937.5,
                  record_epoch=913, config_id=1)
# cfg.integer_delay == 266; cfg.phase_step == 225503
noise_gain = cfg.noise_gain
```

## 定点格式和存储

| 项目 | 约定 |
|---|---|
| 输入 AXI4-Stream | 每个 64 位字从低到高依次为 `I1,Q1,I2,Q2`，各为有符号 16 位、15 位小数。每拍包含两支路的同一原始索引。 |
| 相位 | 24 位表示一整圈。`phase_step = floor(-f·2^24 + 0.5) mod 2^24`，`phase_zero` 也以整圈刻度计。第一个相位通过 `phase_zero + record_epoch * phase_step` 重建，此后每接收一个样点前进一次。 |
| FIR 系数 | 每个 AXI4-Lite 32 位字存放一个符号扩展的 18 位系数，有 16 位小数。PS 在浮点归一化后舍入，半格向正无穷。M04 可直接取 `cfg.noise_gain = sum((tap / 65536)^2)` 计算白噪声的功率变化。 |
| 乘加 | CORDIC 输出每个分量有符号 17 位、15 位小数。I 和 Q 共享同一实系数，各用一个有符号 42 位累加器保留全部 96 项。最终 `(sum + 32768) >> 16`（算术右移），再饱和至有符号 18 位。 |
| 输出 AXI4-Stream | 128 位，每个 32 位槽内放一个符号扩展的 `I1,Q1,I2,Q2` 分量，有 15 位小数。仅在有效区间发送，全字节有效，最后一对置 `TLAST`。与 M06 输入口位级一致。 |

以上面的 1,536 样点记录为例，原始输入为 12,288 字节，M03 输出为 1,222 个 128 位字（19,552 字节）。直接串接 M06 时，这些字通过内部流传递，末端 DMA 接收 1,222 个 64 位残余字（9,776 字节）。

先缓存整帧后计算，使正、负整数延时都可以寻址，并在交付第一个输出前检查捕获是否完整。原始参考 IQ 和去旋转 IQ 分别存于 4,096×32 和 4,096×34 的单口 RAM。FIR 每个 tap 读取一个 IQ 对和一个系数，I/Q 两路并行乘加，96 个 tap 分时复用算术单元。这里的 tap 启动间隔与相邻输出样点间隔是两个不同指标。设计采用课程 Unit 6–11 的流水级、循环依赖、端口带宽及背压分析，参考 `demos/fir` 的内层流水、`demos/stream/avgfilt` 的流操作和 `labs/stereo` 的成对打包。

## PS 配置、结果及异常帧

HLS 顶层 `alignment_stream` 把标量、系数 RAM、结果和启停寄存器导出在同一个原生 AXI4-Lite 控制口。[接口声明](alignment.h)

| 字节偏移（Vitis HLS 2025.1.1） | 内容 |
|---|---|
| `0x000` | 标准 HLS 控制。bit 0 启动。bit 1 完成，读后清除。bit 2 空闲。一次处理一帧，自动重启位保持为 0。 |
| `0x010 / 0x018` | 记录长度、带符号整数 delay |
| `0x020 / 0x028 / 0x030` | 相位增量、索引 0 的相位、绝对首索引 |
| `0x038 / 0x040 / 0x048 / 0x050` | 有效窗口起点、终点（不含）、配置 ID、输入缺样标志 |
| `0x058 / 0x05c / 0x060 / 0x064` | 输出首索引、有效数、配置 ID、状态标志。`0x068` 为 HLS 的结果有效寄存器 |
| `0x200 + 4*t` | 第 `t` 个系数，`t=0..95`。负系数和负整数 delay 按 32 位二进制补码写入。 |

1. 在空闲时写入 `length`（1–4,096）、`integer_delay`（−600 至 +600）、`phase_step`、`phase_zero`、`record_epoch`、`window_first`、`window_end`、`config_id`、`source_gap` 与 96 个 tap。首索引和最后一个输入索引均应能用 32 位无符号数表示。配置好接收端后写 `ap_start`，保持本帧配置稳定直至 `ap_done`。
2. 发送一帧真实的 IQ，输入末字置 `TLAST`，每个字的 `TKEEP=TSTRB=0xff`。总线停顿保持原样点身份。若采集端发现物理样点缺失，用 `source_gap` 报告。仅凭连续的 IQ 数据无法恢复漏掉的时刻。
3. 读取结果的四个 32 位字，由低至高为 `absolute_first, valid_count, config_id, flags`。第 $k$ 个输出属于绝对索引 `absolute_first + k`。分别检查 HLS 完成、下游接收末字和 DMA 写回完成。

| flags | 含义和处理 |
|---|---|
| bit 0 | 配置无效，包括长度、整数偏移、索引溢出、反向窗口或超范围 tap。 |
| bit 1 | 捕获无效，包括实收长度不符、超过容量、字节无效或显式缺样。内核读到实际 `TLAST` 后报告。缺失 `TLAST` 时由调用方超时并复位。 |
| bit 2 | 配置和捕获合法，但没有满足 FIR 支持条件的输出。以上三种错误均不产生输出，首索引和计数为零。PS 无需为该帧启动 M06。 |
| bit 3 | 至少一个支路 2 分量发生饱和。帧仍按正常格式输出，PS 可按状态剔除此记录。 |

为同一帧启动 M06 时，PS 可先由 M03 配置计算首索引和有效数，并向 M06 提交相同版本的权重。异常捕获可能产生零输出。若下游已经启动，调度器需根据 M03 状态中止等待并复位下游事务。训练模式使用同样的对齐输出和 FIR 噪声增益。

## 复现

在当前目录运行。Python 模型依赖 NumPy。C 仿真与综合使用课程 `advhdw` 环境中的 WaveFlow 和 Vitis HLS。RTL 使用 Vivado XSim。

```powershell
conda activate advhdw
python alignment_build.py --through pysim
python alignment_build.py --through chain
```

阶段依次为 `pysim → csim → csynth → cosim → cosim_stall → chain`。最后一档先测 M03 的连续和反压输入输出，再把 M03 的 AXI 输出直接接到真实 M06 综合 RTL，用固定权重 `(+0.5, -0.5)` 逐样点核对残余 IQ、帧尾和状态。该命令会运行 M06 自身的综合流程，以便干净检出后也能重现。

| 入口 | 用途 |
|---|---|
| [alignment_golden.py](alignment_golden.py) | `align_candidate` 给 M02 提供连续参数、浮点的有限 FIR 参考。`align_frame` 在给定寄存器配置下重现 CORDIC 和 FIR 的定点输出。 |
| [tb_alignment.cpp](tb_alignment.cpp) | 对每个状态字、对齐输出和帧尾做逐位比较，再送入 M06 C++ 模型核对残余。 |
| [tb_alignment.sv](tb_alignment.sv) | 通过实际 AXI4-Lite 地址装载配置和系数，验证原生流握手、非法帧、停顿、中途复位和逐帧重启。 |
| [alignment_chain_check.sv](alignment_chain_check.sv) | 在级联 RTL 测试中检查下游 M06 的实际残余字，并强制每帧末字接受反压。 |

综合后可在已配置 Vivado 的终端运行 [implement.tcl](implement.tcl)，独立检查 Zynq-7020 的 100 MHz 内部时序与资源。

```powershell
New-Item -ItemType Directory -Force build/impl | Out-Null
Push-Location build/impl
vivado -mode batch -source ../../implement.tcl
Pop-Location
```

## 本机验证结果

工具为 Vitis HLS / Vivado 2025.1.1，器件 `xc7z020clg400-1`，时钟约束 10 ns。

| 检查 | 实测或工具报告 |
|---|---|
| 定点参考与 C 仿真 | 26 帧、18,000 对原始输入、3,246 对有效输出。逐位检查四个分量、帧尾和状态，并把输出交给实际 M06 C++ 内核。覆盖 ±600 样点、3,816/4,096 长帧、单输出、无交集、坏帧和饱和。 |
| 信号方向与精度 | 已知时差和 Doppler 的正负频率双音测试中，名义配置与解析波形的最大复数 IQ 误差为 2.236 个输入 LSB，与连续参数有限 FIR 的最大差为 2.193 LSB。在同一有效区间用 `(0.5, −0.5)` 合并，对齐后的残余功率比原始未对齐输入低 81.54 dB。该比值来自已知参数的无噪声双音测试。 |
| 重放与白噪声 | 同一原始记录按带保护样点的重叠子记录重放，公共索引上的输出逐位一致。半样点 FIR 的白噪声功率增益按量化系数计算为 0.977817，32,008 个有效样点上实测 0.977133。 |
| HLS 调度 | `capture` 和内层 `fir` 循环均达 II=1。HLS 估计周期 7.205 ns，6 DSP、19 个 BRAM_18K、3,401 FF、7,308 LUT。 |
| 连续 RTL | 1,536 对原始输入产生 1,222 对输出。首个输入握手到首个输出握手相隔 1,656 拍。帧内有效输出相隔 106 拍。从开始写本帧配置到末输出握手，含首末拍共 131,508 拍，约 1.315 ms。该采样率下每帧预算为 262,144 拍。 |
| 反压 RTL | 相同向量上注入 4,929 拍输入间歇并观察到 1,722 拍 M03 输出反压，数据、状态和帧尾逐位通过。测试也在一帧未结束时复位，然后重放新的完整记录。 |
| M03 → M06 综合 RTL | 两个综合后的内核直接连接。13 个非空输出帧的 3,246 对样点均生成正确残余，逐帧比对首索引、样本数、配置 ID 和末字。其余 13 帧未触发 M06 事务。 |
| M03 独立布局布线 | 含原生 AXI4-Lite 控制口，100 MHz 内部最差 setup 余量 +1.475 ns，hold 余量 +0.032 ns。4,430 条可布线网络全部完成。使用 2,825 个 Slice LUT、2,400 个 Slice 寄存器、5 个 DSP、9 个 RAMB36 和 1 个 RAMB18。板级接口时序与 DMA 墙钟时间需在集成后测量。 |

生成的 HLS 报告在 `build/alignment_prj/solution1/syn/report/`，XSim 日志在 `build/rtl/`、`build/rtl_stall/` 和 `build/rtl_chain_stall/`，独立布局布线报告在 `build/impl/`。
