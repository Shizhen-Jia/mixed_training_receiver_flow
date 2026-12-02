# 梯度精化中的 Doppler、时延与 CORDIC

**论文式（3）显式写出的复指数用于 Doppler 补偿。白板上两个复指数也有物理意义：FFT 前的时间相位斜坡补偿 Doppler，FFT 后的频率相位斜坡实现时延。** 后者依赖所选的傅里叶插值和块边界模型。对这个接收机，第一版最值得写的是一个可复用的**复数旋转 CORDIC**。先用它做 Doppler 去旋转，配合论文的分数时延 FIR 验证梯度精化。若要研究白板方案，同一个旋转核也能用来处理频点。

## 1. 白板转录

以下按主白板从上到下记录。原式中的省略保留在这一节，校正和推导放在后文。照片中 $j$ 表示虚数单位，右上角有擦写。[查看原始白板照片](<Weixin Image_20261202111631_49_445.jpg>)

**上方的单参数误差和框内文字**

$$
\left\lVert z_1-D(\theta)z_0\right\rVert^2
$$

框内写有 **CORDIC**。左上另有淡色孤立笔迹，不能组成可辨认的公式。

**右上角的残差草记。** 可辨认的部分如下，问号表示被改写的下标，形似 $0$。右侧尚有擦写的笔画和右括号。

$$
e=z_{?}-z_1
$$

**中部的双参数目标。** 白板在差项上方用括线标了 $e$，在 $Fx_1$ 下方另划短线。

$$
J=\left\lVert Fx_1-D(\theta)\,F\,D(\phi)x_0\right\rVert^2
$$

**时间相位算子的逐点定义**

$$
\bigl[D(\phi)x\bigr]_n=e^{j\phi n}\,x_n
$$

**白板写出的偏导。** $F D(\phi)x_0$ 下方有括线。照片中只出现了对 $\theta$ 的这一行。

$$
\frac{\partial J}{\partial\theta}
=e^H D'(\theta)\,F\,D(\phi)x_0
$$

**下方的局部框图。** 左侧有圈出的「1」。输入标记读作 $x_0$，FFT 输出线上写 $z$ 并带有很小的下标，无法可靠分辨。末端只画了输出箭头。

$$
x_0 \;\longrightarrow\; \boxed{\mathrm{FFT}}
\;\xrightarrow{\;z_{?}\;}\; \boxed{D} \;\longrightarrow
$$

这幅局部框图画到 FFT 后的 $D$ 为止。完整的运算顺序见中部目标式。

## 2. 两个指数分别补偿什么

采用负指数的正向 DFT，$F$ 取单位化，$N$ 是这次变换的长度，$m$ 是原始时间采样索引，$\kappa$ 是带符号的频点索引。为了和论文直接对应，令白板的 $x_0$ 代表待补偿支路 $y_1$，$x_1$ 代表参考支路 $y_0$。这是本文的对应约定，白板未注明支路对应关系。

| 白板算子               | 每个数据乘什么                           | 参数及含义                                                                                         |
| ---------------------- | ---------------------------------------- | -------------------------------------------------------------------------------------------------- |
| FFT 前的 $D(\phi)$   | 时间样本 $m$ 乘 $e^{j\phi m}$        | 取 $\phi=-2\pi f$，$f$ 以周/样本计。每个样本转过不同角度，实现 Doppler 去旋转。                |
| FFT 后的 $D(\theta)$ | 频点 $\kappa$ 乘 $e^{j\theta\kappa}$ | 取 $\theta=+2\pi\delta/N$，$\delta$ 以样本计。此符号对应读 $x[n+\delta]$，即正值使波形提前。 |

第二行来自傅里叶移位定理。例如对单音 $x[n]=e^{j2\pi\kappa n/N}$，提前 $\delta$ 个样本会多出因子 $e^{+j2\pi\kappa\delta/N}$。第一行可以同样检查：输入含有 $e^{+j2\pi f m}$ 时，取负相位斜坡正好将它抵消。两个 $D$ 共用同一种旋转运算，索引、单位和符号各不相同。FFT 把这两步隔开，不能直接把两个角度相加后只旋转一次。

**论文采用的写法。** 第 2 页 II-B 节式（3）把支路 1 补偿为

$$
\widetilde y_1[n;\delta,f]
=e^{-j2\pi f(n+\delta)}\,y_1[n+\delta].
$$

$f$ 控制逐样本去旋转，$\delta$ 控制读取或插值的位置。指数中也出现了 $\delta$，因为相位对应的采样位置是 $n+\delta$。展开得到 $e^{-j2\pi f n}e^{-j2\pi f\delta}$，后一个因子对整条记录是常相位。它在式（4）的相关幅度平方中消去；单独乘它无法实现时延。需要逐样本比较复数输出或使用固定相位的残差时，仍须统一相位原点。[论文第 2 页，式（3）和（4）](<Sats_Unsync (2).pdf#page=2>)

**有限记录决定两种写法有多接近。** DFT 相位斜坡对整数时移给出精确的循环移位，对分数时移定义周期傅里叶插值。对复基带分数延迟，按 FFT 实际输出顺序映射到带符号的 $\kappa$，偶数长度时也要固定 Nyquist 点的约定。将负频率直接当作大正整数，会改变非整数时移的相位。论文的固定几何实验使用 96 抽头 Kaiser 加窗 sinc 插值器，在固定有效区间剔除滤波暂态和不重叠部分。补零或使用保护区能减轻首尾回卷，仍需核对通带响应、有效样本和边界误差。第 2 页图 2 与第 4 页表 II 区分了前面的十次梯度更新和最后的匹配 FIR 精化；论文未逐式给出前十步的导数，不能据此断言它们内部只算过一个指数。[论文第 4 页，表 I、II](<Sats_Unsync (2).pdf#page=4>)

## 3. 白板的目标和梯度需要怎样修正

**目标不同。** 白板最小化两路复数的平方距离。论文最大化固定有效集合 $\mathcal V$ 上的归一化相关幅度平方。把参考和候选对齐输出限制到相同的有效样本，分别记作 $a,b$，论文式（4）就是

$$
J_{\mathrm{paper}}=\frac{|a^H b|^2}{(a^H a)(b^H b)}.
$$

例如 $b=ja$ 且 $a\ne0$，时延和 Doppler 都已对齐，只有未知的常相位。论文给出满分 $1$，白板的平方距离仍有 $2\lVert a\rVert^2$。要让最小二乘和论文目标具有相同的最优点，可以为每个候选拟合一个复增益 $c$。只要两路能量非零且参考集合固定，就有

$$
c^\star=\frac{b^Ha}{b^Hb},\qquad
\min_{c\in\mathbb C}\lVert a-cb\rVert^2
=\lVert a\rVert^2(1-J_{\mathrm{paper}}).
$$

若要在频域计算这条关系，必须保持相同的有效样本及内积。对全长 FFT 的所有频点直接求和，得到的是全块内积。论文的有效掩码应作用于时域，或者使用其等价的频域算子。

**白板偏导的完整形式。** 令 $a=Fx_1$、$u=D_t(\phi)x_0$、$b=D_f(\theta)Fu$。为避免右上角草记的符号歧义，这里统一取 $e=b-a$。下标 $t,f$ 仅标记时域和频域。对实参数 $\theta,\phi$ 和平方距离 $J_{\mathrm{LS}}=\lVert e\rVert^2$，有

$$
\begin{aligned}
\partial_\theta b &= j\,\operatorname{diag}(\kappa)\,b,\\
\partial_\phi b &= D_f(\theta)\,F\!\left(j\,\operatorname{diag}(m)\,u\right),\\
\frac{\partial J_{\mathrm{LS}}}{\partial p}
&=2\operatorname{Re}\!\left\{e^H\,\partial_p b\right\},
\qquad p\in\{\theta,\phi\}.
\end{aligned}
$$

因此白板给出了复内积的主体。要用它更新实参数，需要取实部；按白板写的平方范数还要乘 $2$。若定义 $e=a-b$，右端整体改负号。若更新变量是 $\delta,f$，还应分别乘 $2\pi/N$ 和 $-2\pi$。实现中可复用已经旋转好的样本：$j m$ 或 $j\kappa$ 只涉及 I/Q 交换、变号和索引加权。白板的 $\phi$ 导数按上式直接实现时仍有一次加权序列的 FFT，可调度到已有 FFT 核。

如果实际更新的是论文式（4），还要对分母求导。令 $C=a^Hb$、$A=a^Ha$、$B=b^Hb$，$b_p$ 表示**所选对齐算子**对参数 $p$ 的导数。固定 $\mathcal V$ 且 $A,B>0$ 时，

$$
\partial_p J_{\mathrm{paper}}
=\frac{2\operatorname{Re}\{C^*a^H b_p\}}{AB}
-J_{\mathrm{paper}}\frac{2\operatorname{Re}\{b^H b_p\}}{B}.
$$

匹配 FIR 路径的 Doppler 导数可以复用去旋转结果。若 $u[m]=y_1[m]e^{-j2\pi fm}$，则 $\partial_f u[m]=-j2\pi m\,u[m]$，之后走同一线性插值器。时延导数来自分数时延 FIR 系数随 $\delta$ 的变化；可在整数地址固定的区间内用系数导数，或用同一 FIR、同一掩码的中心差分核对。有限 FIR 和有效区间会使 $B$ 随候选变化，不能预设第二项恒为零。

## 4. 给 Waveflow 的第一版硬件选择

| 目标                                       | 适合的结构                                                                      | 实际要付的代价                                                                                                                              |
| ------------------------------------------ | ------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------- |
| 复现论文的最终精化，并与接收机对齐输出一致 | 原始 IQ → Doppler CORDIC → 整数地址偏移与分数时延 FIR → 固定有效区间相关打分 | 每个给定 Doppler 的输入遍历只需做一次逐样本去旋转。96 抽头 FIR 的乘加、存储和候选回放是主要比较项。                                         |
| 利用现有 FFT 试验白板的初始梯度步骤        | 时域 CORDIC → FFT → 频域 CORDIC → 计算候选目标                               | 固定参考 $Fx_1$ 可按记录缓存。两个旋转阶段可分时复用一核，需缓存中间结果，并按候选变化计入 FFT、导数和数据搬运。最后仍可接匹配 FIR 精化。 |

**我的选择是先写一个带符号角度的圆周旋转核**，接口为 $(I,Q,\psi)\mapsto(I',Q')$。给它 $(1,0)$ 就能直接测试复指数发生功能，给它真实 IQ 就能直接去旋转，省去外部复乘。核外保留一个相位累加器，每接收一个连续有效样本，加一次 $-2\pi f$，以 $2\pi$ 为模回绕。若首个原始索引是 $m_0$，从 $-2\pi f m_0$ 起步；总线停顿时保持相位。将来复用到时延支路，只需按频点喂入 $+2\pi\kappa\delta/N$，并处理 FFT 的频点顺序。CORDIC 需要覆盖全圆，定点旋转需补偿算法增益并留出内部位宽。[AMD CORDIC 产品指南 PG105](https://docs.amd.com/v/u/en-US/pg105-cordic)

旋转核的浮点参考只需两式。若频点 $+1$ 的单音被负旋转后频率反而翻倍，先查 $Q$ 的符号和相位增量方向。

$$
I'=I\cos\psi-Q\sin\psi,\qquad Q'=I\sin\psi+Q\cos\psi.
$$

**第一组验收数据。** $(1,0)$ 转 $0$、$\pm\pi/2$、$\pi$ 检查符号、象限和幅度。输入正频单音，用匹配的负相位增量将其转为常量。正、负频单音各做一次半样本提前，检查频点符号。用非周期短记录检查首尾回卷，再让解析梯度与同一目标的中心差分逐项对照。两套结构的比较应固定记录、候选数、有效掩码和精度预算，测**每候选周期数、相同精度下的 LUT/DSP/BRAM 和最终对齐误差**。已有 FFT 可以降低新增逻辑量，能否降低整轮精化耗时要由调度和综合结果决定。[项目初版参数和有限长对齐约定](../plans/initial_plan.md)

**本次浮点核对。** 在一个 64 点复数测试块上，对白板双旋转算子的 $\theta,\phi$ 分别求导。全块平方距离和截取固定有效区间后的归一化相关，共四个偏导，与步长 $10^{-6}$ 的中心差分相比，最大相对差约 $4.0\times10^{-10}$。频点 $+7$ 和 $-9$ 的单音也分别通过了 Doppler 去旋转和半样本提前检查。这些数值检验的是公式和符号。定点位宽、FIR 匹配误差及 FPGA 资源和时序仍需在内核实现后测量。

## 附：照片边缘的其他可辨内容

右侧第二块白板有红色坐标轴、曲线和框线，均超出画幅。蓝字可辨片段有 “pow.”、“… ant.”，以及下列残式。省略号表示被遮挡或超出照片的部分，字母按可辨形状转录。

$$
\begin{gathered}
\cdots h\rvert^2=\lvert\alpha\rvert^2\cdots\\
\cdots_{\mathrm{rx}}=
\frac{\lvert w_{\mathrm{rx}}\cdot u_{\mathrm{rx}}\cdots}
{\lVert w_{\mathrm{rx}}\rVert^2\,\lVert u_{\mathrm{rx}}\cdots}\\
\cdots\rvert^2\,\frac{P_{\mathrm{rx}}\cdot P_{\mathrm{tx}}}{N_{\mathrm{rx}}\cdot N_{\mathrm{tx}}}
\end{gathered}
$$

照片上沿是书架。清晰或部分可辨的书脊文字包括 *LTE for UMTS / Evolution to LTE-Advanced*、*Wireless Communications*、*Matrix Analysis*、*Data Networks / Second Edition*、*Adaptive Filtering Prediction and Co…*、*… Quantization … Compression*、*… Block Coding for Wireless Communications*、*… Statistical Learning Theory*、*… Linear Logic-Based …*、*Constructive Commutative Algebra in Nonlinear Control …*、*… Control System Design*、*Computer Networ… / A Systems Approach*、*Digital Signal Proce…*、*Video / Compression and Communications*、*…linear Dynamical …trol Systems*、*… Software … Using Java*、*…ormance …on Networks* 和 *…sion / Theory / Algorithms*。左下电话标签可辨 “901”。这些文字与主白板的推导无直接联系。
