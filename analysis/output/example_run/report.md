# 农业温室气体 Meta 分析报告

> 由 SKILL `agri-gas-meta-analysis` 自动生成。生成时间：2026-12-17 10:15:31　｜　分析度量：ROM

## 1. 核心结论

- 纳入 **20** 条有效效应量（原始输入 20 条，目标指标：cumulative_N2O）。
- 随机效应合并（REML）结果显示，处理组相对对照组的 cumulative_N2O 变化为 **-24.53% [-33.90%, -13.83%]**，p = 0.0000（达到统计显著）。
- 结果为**降低**。若该指标的生物学含义是温室气体排放量，则说明有机物料投入具有减排方向的效果。
- 研究间异质性 I² = **84.9%**（很高），τ² = 0.05135。已超过 60% 门槛，故必须结合第 6 节亚组与调节效应解读，不得单独引用合并值。

## 2. 数据与方法

| 项目 | 内容 |
| --- | --- |
| 输入文件 | `example_n2o_input.csv` |
| 记录数（校验后进入合并） | 20 |
| 效应量度量 | ROM（对数响应比 ln(T/C)，跨数量级通量数据首选） |
| 合并模型 | 随机效应模型，τ² 估计量 REML |
| 异质性门槛 | I² ≤ 60% 方可只报告合并值 |
| 亚组最小规模 | k ≥ 3 才报告分组合并效应 |
| 分组变量 | `moderator_om_type` |

## 3. 数据校验（关卡 G1）

```text
== 输入契约校验 ==
读入记录数: 20；列数: 15

[模式] raw_statistics —— 由均值/标准差/重复数计算效应量

-- 字段完整性 --
  [完整] study_id        
  [完整] citation        
  [完整] outcome         
  [完整] treatment_mean  
  [完整] treatment_sd    
  [完整] n_treatment     
  [完整] control_mean    
  [完整] control_sd      
  [完整] n_control       

-- 数值合理性 --
  [通过] treatment_mean 全部为正有限值
  [通过] control_mean 全部为正有限值
  [通过] treatment_sd 全部为非负有限值
  [通过] control_sd 全部为非负有限值
  [通过] n_treatment 全部 ≥ 2
  [通过] n_control 全部 ≥ 2

-- 结构与样本量 --
  [通过] study_id 无重复
  亚组规模 (moderator_om_type):
    Biochar                8
    Compost                6
    Crop residues          6

[结论] 校验通过。可进入效应量计算。
```

## 4. 总体合并效应

| 指标 | 数值 |
| --- | --- |
| 研究数 k | 20 |
| 合并 lnRR | -0.2814 [-0.4140, -0.1488] |
| 换算百分比变化 | -24.53% [-33.90%, -13.83%] |
| p 值 | 0.0000 |
| τ² | 0.05135 |
| I² | 84.89% |
| Q 检验 | QE = 79.62，p = 0.0000 |

![森林图](figures/forest_plot.png)

## 5. 异质性与质量关卡 G3

I² = 84.9%，超过门槛，但已提供亚组/回归分析，满足要求。

Q 检验 p = 0.0000，拒绝同质假设，研究间存在真实差异，随机效应假设成立。

## 6. 亚组分析与调节效应（关卡 G4）

### 6.1 按 `om_type` 分组

| 分组 | k | 效应量变化 | 95% CI | p 值 | I² |
| --- | --- | --- | --- | --- | --- |
| Biochar | 8 | -32.83% | [-48.91, -11.70] | 0.0044 | 83.6% |
| Compost | 6 | -25.08% | [-31.90, -17.58] | 0.0000 | 0.0% |
| Crop residues | 6 | -7.67% | [-15.99, 1.46] | 0.0973 | 9.2% |

![亚组森林图](figures/subgroup_forest_om_type.png)

### 6.2 按 `om_group` 分组

| 分组 | k | 效应量变化 | 95% CI | p 值 | I² |
| --- | --- | --- | --- | --- | --- |
| Biochar & Compost | 14 | -28.51% | [-38.96, -16.26] | 0.0000 | 80.7% |
| Other organic inputs | 6 | -7.67% | [-15.99, 1.46] | 0.0973 | 9.2% |

![亚组森林图](figures/subgroup_forest_om_group.png)

### 6.3 按 `input_strategy` 分组

| 分组 | k | 效应量变化 | 95% CI | p 值 | I² |
| --- | --- | --- | --- | --- | --- |
| OM+N | 16 | -23.67% | [-35.17, -10.12] | 0.0012 | 88.0% |
| OM alone | 4 | -28.04% | [-35.55, -19.67] | 0.0000 | 0.0% |

![亚组森林图](figures/subgroup_forest_input_strategy.png)

### 6.4 按 `soil_texture` 分组

| 分组 | k | 效应量变化 | 95% CI | p 值 | I² |
| --- | --- | --- | --- | --- | --- |
| Sandy loam (SL) | 6 | -1.45% | [-6.34, 3.70] | 0.5742 | 0.0% |
| Clay loam (CL) | 3 | -36.58% | [-54.02, -12.53] | 0.0055 | 72.4% |
| Sandy clay loam (SCL) | 3 | -19.46% | [-34.14, -1.51] | 0.0350 | 0.0% |
| Silt loam (SiL) | 3 | -22.60% | [-43.87, 6.74] | 0.1182 | 63.6% |

![亚组森林图](figures/subgroup_forest_soil_texture.png)

### 6.x 连续调节变量 meta 回归

| 调节变量 | k | 斜率 | 标准误 | p 值 | QM | R² |
| --- | --- | --- | --- | --- | --- | --- |
| om_cn | 17 | -0.00180 | 0.00104 | 0.0844 | 2.978 | 19.6% |

**调节变量处理说明：**

- soil_texture：k<3 未报告的分组 → Silty clay loam (SiCL) (k=2); Clay (C) (k=1); Loam (L) (k=1); Loamy sand (LS) (k=1)

![meta 回归](figures/metareg_om_cn.png)

## 7. 发表偏倚（关卡 G5）

k = 20 ≥ 10，发表偏倚检验可执行。

- Egger 回归：截距 = -0.0743（SE ），z = -2.371，p = 0.0177
- Begg 秩相关：τ = -0.2737，p = 0.0983
- Trim-and-fill：推断缺失研究数 k0 = 7，调整后合并效应 -13.40% [-26.00%, 1.33%]

![漏斗图](figures/funnel_plot.png)

## 8. 敏感性分析与稳健性

- 留一法：剔除任一研究后合并效应区间为 -26.40% ~ -20.97%（全模型 -24.53%）。
- 方向翻转的研究数：0 / 20。
- 离群/高影响点：识别 2 条（S12、S16）。**仅标记未删除**，是否剔除需研究者依据原始文献判断。
- **结论稳健性判定：**剔除后方向与显著性均未改变，结论稳健。

![Baujat 图](figures/baujat_plot.png)

## 9. 适用范围与限制

本 SKILL 只负责统计建模与可视化，以下工作**不由本流程承担**，需研究者自行完成：

- 文献检索策略、纳入排除标准的专业判断（本流程只消费已清洗的效应量数据表）。
- 原始论文中标准差、重复数等统计量的核对与提取。
- GRADE / CINeMA 证据确定性分级。
- 结论的学科合理性审查与最终发表判断。

统计层面的限制：

- 观测数 k = 20，规模尚可，但调节效应仍可能受共线性影响。
- 亚组分析为单变量分层，未控制调节变量之间的混杂；跨亚组比较的因果解释需谨慎。
- τ² 采用 REML 估计；不同估计量（DL/PM/ML）可能导致 CI 宽度变化，本报告未做多估计量对比。

## 10. 复现方式

```bash
bash rerun.sh
```

参数快照见 `run_parameters.txt`，完整日志见 `analysis.log`，R 会话信息见 `sessionInfo.txt`。

| 产物 | 说明 |
| --- | --- |
| `report.md` | 本报告 |
| `summary.txt` | 机器可读的紧凑摘要 |
| `analysis.log` | 全流程日志（含每道质量关卡的判定） |
| `run_parameters.txt` | 参数快照 |
| `rerun.sh` | 一键复跑脚本 |
| `environment.txt` | 环境检查结果 |
| `sessionInfo.txt` | R 与包版本 |
| `data/validation.txt` | G1 校验报告 |
| `data/overall_effect.csv` | 总体合并结果 |
| `data/effects_long.csv` | 逐研究效应量 |
| `data/subgroups.csv` | 亚组结果 |
| `data/meta_regression.csv` | meta 回归结果 |
| `data/diagnostics.txt` | 诊断汇总 |
| `data/leave1out.csv` | 留一法明细 |
| `data/influence_flags.csv` | 影响点标记 |

