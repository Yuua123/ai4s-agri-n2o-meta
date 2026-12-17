# ai4s-agri-n2o-meta

一个面向农业温室气体（N₂O / CH₄）田间试验的 **可复现 Meta 分析 SKILL**，以及用它完成的一次真实数据分析。

主线不是"再写一个统计脚本"，而是把 Meta 分析里那些**每次都要重做、每次做法还不太一样**的判断固化成一道道关卡：数据能不能用、效应量怎么算、异质性高到什么程度就不许只报一个合并值、发表偏倚能不能查、哪个研究该不该剔除。这些判断原本散在人的经验里，这里把它们变成脚本里的拦截条件。

- **SKILL**：[`skills/agri-gas-meta-analysis/SKILL.md`](skills/agri-gas-meta-analysis/SKILL.md)
- **在线报告**：https://yuua123.github.io/ai4s-agri-n2o-meta/

---

## 这个 SKILL 解决什么

做过 Meta 分析的人大概都见过这几个场面：

**合并出一个 -12%，p < 0.05，然后就写"有机物料显著减排"。** 但 I² = 89%。这个数字不是结论，是一堆互相打架的研究的平均值。SKILL 的规矩是：I² 超过门槛，就必须先做亚组或 meta 回归，否则报告中不许出现单独一个合并值。

**某个研究的 SD 缺失，顺手用同类研究的均值补上。** 精度是编出来的，后面的置信区间也就是编的。这里的选择是：报出是哪几行缺，让人来定用插补还是剔除，脚本不替人决定。

**k = 6，跑一个 Egger 检验，p = 0.31，写"未发现发表偏倚"。** k 不到 10 的时候这个检验基本没有功效，p = 0.31 什么都不说明。这里的输出是"无法评估"，而不是一个会被误读成清白的 p 值。

**一个离群点把结果带走了，删掉。** 删不删是科学判断，不是统计判断。脚本只负责标出 `rstudent` 和 Cook's D，标完留在模型里。

这四件事构成了 SKILL 的骨架。剩下的都是把它跑通所需要的东西。

---

## SKILL 怎么工作

```
G0 环境检查 → G1 数据校验 → G2 效应量 → G3 异质性关卡
   → G4 调节效应 → G5 偏倚与稳健性 → G6 出图 → 报告
```

任何一关失败，流程停下并把原因写进 `analysis.log`，不会产出一份中间有洞的报告。

| 关卡 | 检查内容 | 失败行为 |
| --- | --- | --- |
| G0 | R ≥ 4.2，`metafor` / `ggplot2` / `readr` / `dplyr` 版本 | 打印安装命令后停止，**绝不静默安装** |
| G1 | 必填字段、缺失值、均值正负、SD 非负、样本量 ≥ 2、`study_id` 重复 | 逐行报告行号与字段名，**不插补、不删除** |
| G2 | 从均值/SD/样本量按 delta 法算 lnRR 与方差 | 统计量不全的记录被排除并**列出 ID** |
| G3 | I² > 60% 且未做调节效应分析 | 拒绝把合并值作为唯一结论 |
| G4 | 离散调节变量做亚组、连续变量做 meta 回归，k < 3 的组标"不足" | 不足的组不合并 |
| G5 | k ≥ 10 才做 Egger / Begg / trim-fill；留一法；影响点标记 | k < 10 明确写"无法评估"；影响点**只标不删** |
| G6 | 森林图、漏斗图、Baujat 图、亚组面板、回归气泡图 | 固定主题、固定 dpi，重跑可复现 |

细节见 [`references/methods.md`](skills/agri-gas-meta-analysis/references/methods.md)。每个默认值为什么是这个默认值，那里都有交代。

---

## 用它做了一次真实分析

光有一套检查清单证明不了什么，所以拿它复现了一篇已发表的 Meta 分析。

**复现对象**：Valkama et al. (2024), *Effectiveness of soil management strategies for mitigation of N₂O emissions in European arable land: a meta-analysis*, European Journal of Soil Science 75(3), e13488.

**选它的理由**：作者把完整数据库公开在 Zenodo（`10.5281/zenodo.10907112`，CC BY 4.0），53 条田间观测，有机物料投入 vs 矿质氮对照，累计 N₂O（kg N₂O-N ha⁻¹）。有原始均值和 SD，意味着复现可以从原始数据出发，而不是直接搬用作者算好的效应量——后者只能验证公式对不对，验证不了整条链路。

### 复现结果

| 指标 | 原文 | 复现 | 差异 |
| --- | --- | --- | --- |
| 有机物料总体 | ≈ −10% | **−11.81%** [−22.07, −0.21]，p = 0.046 | 同向同量级，复现的区间更宽 |
| 堆肥 Compost | −25% (n=6) | **−25.08%** (k=6, I²=0%) | 基本一致 |
| 生物炭 Biochar | −33% (n=8) | **−32.83%** (k=8, I²=84%) | 基本一致 |
| 其他有机物单施 | −16% (n=17) | **−17.04%** (k=17) | 差 1 个百分点 |
| 其他有机物配施氮肥 | +14% (n=22) | **+12.02%** (k=22) | 差 2 个百分点 |
| C/N 比效应 | C/N 越高减排越强 | slope = −0.0021，p = 0.046，R² = 14% | 方向一致，强度温和 |

每个亚组的 k 与原文的 n 完全对上，说明筛选逻辑和作者做的是同一批数据。堆肥和生物炭这两个数字几乎精确复现，是链路正确最直接的证据。

### 复现出来的三个判断

**一、I² = 89% 不是噪声，是结构。** 把总体按投入类型拆开就清楚了：

| 物料类型 | k | 效应量变化 | 95% CI | I² |
| --- | --- | --- | --- | --- |
| Biochar | 8 | **−32.83%** | [−48.91, −11.70] | 83.6% |
| Compost | 6 | **−25.08%** | [−31.90, −17.58] | 0.0% |
| Green manure | 9 | −16.45% | [−49.58, 38.44] | 84.1% |
| Crop residues | 10 | −6.59% | [−14.68, 2.27] | 6.7% |
| Livestock manure | 3 | −2.94% | [−14.46, 10.13] | 0.0% |
| Digestate | 7 | +16.30% | [−16.37, 61.72] | 67.3% |
| Slurry | 10 | +6.69% | [−23.57, 48.91] | 77.6% |

堆肥和生物炭稳定减排 25–33%，且堆肥组的 I² 是 0；沼液和沼渣方向相反，是增加排放。把七种物料平均成一个"有机物料"总体，等于把两个相反的东西加在一起取平均，得到的 −12% 只是个巧合的负数。

**二、单施和配施是两种措施。** 单施有机物 −20.49% [−33.60, −4.79]（k=21），配施矿质氮 −5.79% [−19.99, 10.93]（k=32，p = 0.47，不显著）。原文报的是 −16% 和 +14%，在限定到非生物炭/堆肥子集后复现为 −17.04% 和 +12.02%，方向一致。配施氮肥本来就是为了保产，减排效果被抵消，这在农艺上讲得通。

**三、结果稳健。** 留一法 53 次剔除，合并值在 −14.06% 到 −9.63% 之间摆动，没有一次翻转方向；Egger p = 0.972、Begg p = 0.982、trim-and-fill 估计缺失研究数 k0 = 0。四个高影响点被标记但没有剔除，剔除后结论不变。

按 SKILL 自己的规矩，这里必须写明：**Egger / Begg 不显著不能当成"没有发表偏倚"的证据**。这个领域小样本试验的非显著结果本来就不容易发表，漏斗图的对称性和真实的效应-精度关系在这类数据里分不开。它只能算一个敏感性检查。

### 复现的边界

- 复现的是**统计链路**，不是原论文的完整纳入排除流程（文献检索、全文筛选、偏倚评分都在上游，不在本 SKILL 范围内）。
- 原文报告 "≈ −10%"，复现得 −11.81%，差异来自 τ² 的估计方法和是否使用作者已算好的效应量。用作者的 ln(R) 和方差列合并得 −11.06%，与独立重算的 −11.81% 相差不到 1 个百分点。
- 全部数字可在 [`analysis/output/run1/summary.txt`](analysis/output/run1/summary.txt) 与 [`analysis/output/run1/report.md`](analysis/output/run1/report.md) 中核对。

---

## 快速开始

环境：R ≥ 4.2，需要 `metafor`、`ggplot2`、`readr`、`dplyr`（`patchwork` 可选）。

```r
install.packages(c("metafor", "ggplot2", "readr", "dplyr", "patchwork", "readxl"))
```

一键复现全部结果：

```bash
bash analysis/run_all.sh
# 如果 Rscript 不在 PATH
RSCRIPT=/path/to/Rscript bash analysis/run_all.sh
```

只跑 SKILL 本体（用自己的数据）：

```bash
Rscript skills/agri-gas-meta-analysis/scripts/run_pipeline.R \
  --input  my_effects.csv \
  --outdir out \
  --measure ROM \
  --i2-threshold 60 \
  --min-k 3
```

用仓库自带的示例数据试一下：

```bash
Rscript skills/agri-gas-meta-analysis/scripts/run_pipeline.R \
  --input skills/agri-gas-meta-analysis/data/example/example_n2o_input.csv \
  --outdir analysis/output/example_run --measure ROM
```

示例数据 20 条、三类物料，跑得出堆肥 −25.08%、生物炭 −32.83%，和全量数据一致。

### 输入格式

一行一个效应量观测，UTF-8 CSV。最少的九列：

```
study_id, citation, outcome, treatment_mean, treatment_sd, n_treatment,
control_mean, control_sd, n_control
```

所有 `moderator_` 开头的列会被自动扫描：不同取值 ≤ 10 个按离散做亚组，否则按连续做 meta 回归。也可以直接给算好的效应量（`effect_size` + `effect_size_var` + `measure`）。

完整契约见 [`SKILL.md`](skills/agri-gas-meta-analysis/SKILL.md#input-contract)。

---

## 仓库结构

```
.
├── skills/agri-gas-meta-analysis/     # SKILL 本体，可整体拷走复用
│   ├── SKILL.md                       # 触发条件、输入契约、关卡、失败处理
│   ├── LICENSE
│   ├── references/
│   │   ├── methods.md                 # 每个默认值的统计理由
│   │   └── validation.md              # 与已发表结果的逐项对照
│   ├── scripts/
│   │   ├── run_pipeline.R             # 主入口，串起 G0–G6
│   │   ├── lib_common.R               # 环境检查、读入、格式化
│   │   ├── validate_input.R           # G1
│   │   ├── calc_effects.R             # G2
│   │   ├── pool_models.R              # 合并、亚组、meta 回归、G3
│   │   ├── diagnose.R                 # G5
│   │   ├── make_plots.R               # G6
│   │   └── render_report.R            # 报告生成
│   └── data/example/                  # 可独立试跑的示例输入
├── data/
│   ├── raw/                           # 原始 Zenodo 工作簿
│   └── derived/                       # 转成 SKILL 契约的输入与作者效应量
├── analysis/
│   ├── scripts/01_prepare_data.R      # 原始表 → 契约 CSV
│   ├── run_all.sh                     # 一键复现
│   └── output/run1/                   # 本次分析的完整产物
│       ├── report.md  summary.txt  analysis.log  rerun.sh
│       ├── data/                      # 各关卡表格
│       └── figures/                   # 森林图、漏斗图、Baujat、亚组面板
├── index.html                         # GitHub Pages 报告站点（引用 run1/figures）
└── .nojekyll                          # 关闭 Jekyll 处理
```

SKILL 目录不依赖仓库其他部分，拷到别的项目里改一个 `--input` 就能用。

---

## 数据来源与许可

**代码**：MIT，见 [`skills/agri-gas-meta-analysis/LICENSE`](skills/agri-gas-meta-analysis/LICENSE)。

**参考数据集**：Valkama, E., Tzemi, D., Esparza-Robles, U. R., Syp, A., O'Toole, A., & Maenhout, P. (2024). *Database to: Effectiveness of soil management strategies for mitigation of N₂O emissions in European arable land: a meta-analysis* [Data set]. Zenodo. https://doi.org/10.5281/zenodo.10907112 — **CC BY 4.0**，不在 MIT 覆盖范围内，使用时请保留署名。

**原论文**：Valkama et al. (2024). European Journal of Soil Science, 75(3), e13488. https://doi.org/10.1111/ejss.13488 (CC BY 4.0)

仓库内不含任何个人手机号、邮箱、密钥或未脱敏的原始科研数据。

---

## 这个 SKILL 不做什么

边界写在这里，是为了让它别在边界之外被用：

- **不做文献检索和 PDF 数据提取。** 输入表必须是已经从原文里提好的。
- **不替研究者做纳入排除判断。** 哪些研究该进、哪些该出，是专业判断。
- **不做 GRADE / CINeMA 证据分级。** 那是另一套方法学体系。
- **不给政策建议。** "堆肥平均减排 25%" 是对一个数据集的描述；"应该推广堆肥" 不是这个脚本能说的话。
- **不承诺发表。** 统计跑通了不等于结论成立。
