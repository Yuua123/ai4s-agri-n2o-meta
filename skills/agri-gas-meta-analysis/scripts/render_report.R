#!/usr/bin/env Rscript
# =============================================================================
# render_report.R — 生成 report.md 与 summary.txt
#
# 报告的全部数字均来自上游模型对象，禁止硬编码；summary.txt 为紧凑的
# 纯文本摘要，供 Agent 回读后向用户复述关键结论。
# =============================================================================

suppressPackageStartupMessages({ library(metafor) })

.md_ci <- function(pct, lo, up, d = 2)
  sprintf("%s%% [%s%%, %s%%]", fmt(pct, d), fmt(lo, d), fmt(up, d))

render_report <- function(ctx) {
  m   <- ctx$m
  es  <- ctx$es
  out <- ctx$outdir

  outcome_name <- paste(unique(es$outcome), collapse = " / ")
  pct  <- to_pct(as.numeric(m$b)); lo <- to_pct(m$ci.lb); up <- to_pct(m$ci.ub)
  direction <- if (pct < 0) "降低" else "提高"
  ptxt <- fmt(m$pval, 4)
  sig <- if (m$pval < 0.05) "达到统计显著" else "未达到统计显著"
  i2 <- as.numeric(m$I2); tau2 <- as.numeric(m$tau2)
  I2lab <- if (i2 < 25) "低" else if (i2 < 60) "中等" else if (i2 < 75) "较高" else "很高"

  L <- character(0); w <- function(...) L <<- c(L, paste0(...))
  a <- function(x = "") L <<- c(L, x)

  # ---------------- 标题 ----------------
  a("# 农业温室气体 Meta 分析报告")
  a()
  w("> 由 SKILL `agri-gas-meta-analysis` 自动生成。生成时间：",
    format(Sys.time(), "%Y-%m-%d %H:%M:%S"), "　｜　分析度量：", ctx$measure)
  a()

  # ---------------- 一句话结论 ----------------
  a("## 1. 核心结论")
  a()
  w("- 纳入 **", m$k, "** 条有效效应量（原始输入 ", nrow(es), " 条，目标指标：", outcome_name, "）。")
  w("- 随机效应合并（REML）结果显示，处理组相对对照组的 ", outcome_name,
    " 变化为 **", .md_ci(pct, lo, up), "**，p = ", ptxt, "（", sig, "）。")
  w("- 结果为**", direction, "**。若该指标的生物学含义是温室气体排放量，",
    if (pct < 0) "则说明有机物料投入具有减排方向的效果。" else "则说明有机物料投入在该数据集中表现为增排方向。")
  w("- 研究间异质性 I² = **", fmt(i2, 1), "%**（", I2lab, "），τ² = ", fmt(tau2, 5),
    "。", if (i2 > ctx$i2_thr) sprintf("已超过 %.0f%% 门槛，故必须结合第 6 节亚组与调节效应解读，不得单独引用合并值。", ctx$i2_thr)
      else "低于设定门槛，合并值可直接解释。")
  a()

  # ---------------- 数据与方法 ----------------
  a("## 2. 数据与方法")
  a()
  a("| 项目 | 内容 |")
  a("| --- | --- |")
  w("| 输入文件 | `", basename(ctx$input_csv), "` |")
  w("| 记录数（校验后进入合并） | ", m$k, " |")
  w("| 效应量度量 | ", ctx$measure,
    if (ctx$measure == "ROM") "（对数响应比 ln(T/C)，跨数量级通量数据首选）" else "", " |")
  w("| 合并模型 | 随机效应模型，τ² 估计量 REML |")
  w("| 异质性门槛 | I² ≤ ", ctx$i2_thr, "% 方可只报告合并值 |")
  w("| 亚组最小规模 | k ≥ ", ctx$min_k, " 才报告分组合并效应 |")
  w("| 分组变量 | ", if (is.null(ctx$group_col)) "自动扫描全部 moderator_ 前缀列"
      else paste0("`", ctx$group_col, "`"), " |")
  a()

  # ---------------- 数据校验 ----------------
  a("## 3. 数据校验（关卡 G1）")
  a()
  a("```text")
  for (l in ctx$valid_lines) a(l)
  a("```")
  a()

  # ---------------- 总体效应 ----------------
  a("## 4. 总体合并效应")
  a()
  a("| 指标 | 数值 |")
  a("| --- | --- |")
  w("| 研究数 k | ", m$k, " |")
  w("| 合并 lnRR | ", fmt(as.numeric(m$b), 4), " [", fmt(m$ci.lb, 4), ", ", fmt(m$ci.ub, 4), "] |")
  w("| 换算百分比变化 | ", .md_ci(pct, lo, up), " |")
  w("| p 值 | ", ptxt, " |")
  w("| τ² | ", fmt(tau2, 5), " |")
  w("| I² | ", fmt(i2, 2), "% |")
  w("| Q 检验 | QE = ", fmt(as.numeric(m$QE), 2), "，p = ", fmt(as.numeric(m$QEp), 4), " |")
  a()
  if (!is.null(ctx$figs$forest) && file.exists(ctx$figs$forest))
    { w("![森林图](figures/", basename(ctx$figs$forest), ")"); a() }

  # ---------------- 异质性 ----------------
  a("## 5. 异质性与质量关卡 G3")
  a()
  w(ctx$gate$message)
  a()
  w("Q 检验 p = ", fmt(as.numeric(m$QEp), 4),
    if (as.numeric(m$QEp) < 0.05) "，拒绝同质假设，研究间存在真实差异，随机效应假设成立。"
    else "，未拒绝同质假设。")
  a()

  # ---------------- 亚组 ----------------
  a("## 6. 亚组分析与调节效应（关卡 G4）")
  a()
  if (!is.null(ctx$subgroups)) {
    for (md in unique(ctx$subgroups$moderator)) {
      sub <- ctx$subgroups[ctx$subgroups$moderator == md, ]
      w("### 6.", which(unique(ctx$subgroups$moderator) == md), " 按 `", md, "` 分组")
      a()
      a("| 分组 | k | 效应量变化 | 95% CI | p 值 | I² |")
      a("| --- | --- | --- | --- | --- | --- |")
      for (i in seq_len(nrow(sub))) {
        w("| ", sub$label[i], " | ", sub$k[i], " | ", fmt(sub$pct[i], 2), "% | [",
          fmt(sub$pct_lo[i], 2), ", ", fmt(sub$pct_up[i], 2), "] | ",
          fmt(sub$p[i], 4), " | ", fmt(sub$I2[i], 1), "% |")
      }
      a()
      if (file.exists(file.path(out, "figures", sprintf("subgroup_forest_%s.png", md))))
        { w("![亚组森林图](figures/subgroup_forest_", md, ".png)"); a() }
    }
  } else a("本数据集未提供可用的离散调节变量，无亚组分析。")

  if (!is.null(ctx$regressions)) {
    a("### 6.x 连续调节变量 meta 回归")
    a()
    a("| 调节变量 | k | 斜率 | 标准误 | p 值 | QM | R² |")
    a("| --- | --- | --- | --- | --- | --- | --- |")
    for (i in seq_len(nrow(ctx$regressions))) {
      r <- ctx$regressions[i, ]
      w("| ", r$moderator, " | ", r$k, " | ", fmt(r$slope, 5), " | ", fmt(r$se, 5),
        " | ", fmt(r$p, 4), " | ", fmt(r$QM, 3), " | ",
        if (is.na(r$R2)) "NA" else paste0(fmt(r$R2, 1), "%"), " |")
    }
    a()
    if (length(ctx$mod_notes)) {
      a("**调节变量处理说明：**")
      a()
      for (n in ctx$mod_notes) w("- ", n)
      a()
    }
    reg_fig <- list.files(file.path(out, "figures"), pattern = "^metareg_", full.names = FALSE)
    if (length(reg_fig))
      { w("![meta 回归](figures/", reg_fig[1], ")"); a() }
  }

  # ---------------- 发表偏倚 ----------------
  a("## 7. 发表偏倚（关卡 G5）")
  a()
  w(ctx$pb$note)
  a()
  if (!is.null(ctx$pb$eg))
    w("- Egger 回归：截距 = ", fmt(ctx$pb$eg$intercept, 4), "（SE ", fmt(ctx$pb$eg$se, 4),
      "），z = ", fmt(ctx$pb$eg$z, 3), "，p = ", fmt(ctx$pb$eg$p, 4))
  if (!is.null(ctx$pb$rank))
    w("- Begg 秩相关：τ = ", fmt(ctx$pb$rank$tau, 4), "，p = ", fmt(ctx$pb$rank$p, 4))
  if (!is.null(ctx$pb$trimfill))
    w("- Trim-and-fill：推断缺失研究数 k0 = ", ctx$pb$trimfill$k0,
      "，调整后合并效应 ", .md_ci(to_pct(ctx$pb$trimfill$est),
                                   to_pct(ctx$pb$trimfill$lo), to_pct(ctx$pb$trimfill$up)))
  a()
  if (!is.null(ctx$figs$funnel) && file.exists(ctx$figs$funnel))
    { w("![漏斗图](figures/", basename(ctx$figs$funnel), ")"); a() }

  # ---------------- 敏感性 ----------------
  a("## 8. 敏感性分析与稳健性")
  a()
  if (!is.null(ctx$l1o)) {
    w("- 留一法：剔除任一研究后合并效应区间为 ",
      fmt(min(ctx$l1o$pct), 2), "% ~ ", fmt(max(ctx$l1o$pct), 2),
      "%（全模型 ", fmt(pct, 2), "%）。")
    flip <- sum(sign(ctx$l1o$estimate) != sign(as.numeric(m$b)))
    w("- 方向翻转的研究数：", flip, " / ", nrow(ctx$l1o), "。")
  } else w("- 留一法未能执行。")
  if (!is.null(ctx$flag)) {
    nf <- sum(ctx$flag$flagged)
    w("- 离群/高影响点：识别 ", nf, " 条",
      if (nf > 0) paste0("（", paste(ctx$flag$study_id[ctx$flag$flagged], collapse = "、"), "）") else "",
      "。**仅标记未删除**，是否剔除需研究者依据原始文献判断。")
  }
  w("- **结论稳健性判定：**", ctx$robust$note)
  a()
  if (!is.null(ctx$figs$baujat) && file.exists(ctx$figs$baujat))
    { w("![Baujat 图](figures/", basename(ctx$figs$baujat), ")"); a() }

  # ---------------- 边界 ----------------
  a("## 9. 适用范围与限制")
  a()
  a("本 SKILL 只负责统计建模与可视化，以下工作**不由本流程承担**，需研究者自行完成：")
  a()
  a("- 文献检索策略、纳入排除标准的专业判断（本流程只消费已清洗的效应量数据表）。")
  a("- 原始论文中标准差、重复数等统计量的核对与提取。")
  a("- GRADE / CINeMA 证据确定性分级。")
  a("- 结论的学科合理性审查与最终发表判断。")
  a()
  a("统计层面的限制：")
  a()
  w("- 观测数 k = ", m$k, "，", if (m$k < 10) "处于偏小规模，发表偏倚与 meta 回归的统计功效有限，相关结论只能作为线索。" else "规模尚可，但调节效应仍可能受共线性影响。")
  w("- 亚组分析为单变量分层，未控制调节变量之间的混杂；跨亚组比较的因果解释需谨慎。")
  w("- τ² 采用 REML 估计；不同估计量（DL/PM/ML）可能导致 CI 宽度变化，本报告未做多估计量对比。")
  a()

  # ---------------- 复现 ----------------
  a("## 10. 复现方式")
  a()
  a("```bash")
  a("bash rerun.sh")
  a("```")
  a()
  a("参数快照见 `run_parameters.txt`，完整日志见 `analysis.log`，R 会话信息见 `sessionInfo.txt`。")
  a()
  a("| 产物 | 说明 |")
  a("| --- | --- |")
  a("| `report.md` | 本报告 |")
  a("| `summary.txt` | 机器可读的紧凑摘要 |")
  a("| `analysis.log` | 全流程日志（含每道质量关卡的判定） |")
  a("| `run_parameters.txt` | 参数快照 |")
  a("| `rerun.sh` | 一键复跑脚本 |")
  a("| `environment.txt` | 环境检查结果 |")
  a("| `sessionInfo.txt` | R 与包版本 |")
  a("| `data/validation.txt` | G1 校验报告 |")
  a("| `data/overall_effect.csv` | 总体合并结果 |")
  a("| `data/effects_long.csv` | 逐研究效应量 |")
  a("| `data/subgroups.csv` | 亚组结果 |")
  a("| `data/meta_regression.csv` | meta 回归结果 |")
  a("| `data/diagnostics.txt` | 诊断汇总 |")
  a("| `data/leave1out.csv` | 留一法明细 |")
  a("| `data/influence_flags.csv` | 影响点标记 |")
  a("")

  writeLines(L, file.path(out, "report.md"), useBytes = TRUE)

  # ---------------- summary.txt ----------------
  S <- c(
    "agri-gas-meta-analysis :: SUMMARY",
    strrep("=", 60),
    sprintf("generated   : %s", format(Sys.time(), "%Y-%m-%d %H:%M:%S")),
    sprintf("input       : %s", basename(ctx$input_csv)),
    sprintf("outcome     : %s", outcome_name),
    sprintf("measure     : %s", ctx$measure),
    sprintf("k           : %d", m$k),
    strrep("-", 60),
    "OVERALL (REML random effects)",
    sprintf("  lnRR      : %.4f [%.4f, %.4f]", as.numeric(m$b), m$ci.lb, m$ci.ub),
    sprintf("  pct change: %s", .md_ci(pct, lo, up)),
    sprintf("  p         : %.4f (%s)", m$pval, sig),
    sprintf("  tau2      : %.5f", tau2),
    sprintf("  I2        : %.2f%% (%s)", i2, I2lab),
    sprintf("  QE        : %.2f, p = %.4f", as.numeric(m$QE), as.numeric(m$QEp)),
    strrep("-", 60),
    "HETEROGENEITY GATE (G3)",
    sprintf("  %s", ctx$gate$message)
  )
  if (!is.null(ctx$subgroups)) {
    S <- c(S, strrep("-", 60), "SUBGROUPS")
    for (i in seq_len(nrow(ctx$subgroups))) {
      r <- ctx$subgroups[i, ]
      S <- c(S, sprintf("  %-16s %-20s k=%2d  %7.2f%% [%7.2f, %7.2f]  p=%.4f  I2=%.1f%%",
                        r$moderator, substr(r$label, 1, 20), r$k, r$pct, r$pct_lo, r$pct_up, r$p, r$I2))
    }
  }
  if (!is.null(ctx$regressions)) {
    S <- c(S, strrep("-", 60), "META-REGRESSION")
    for (i in seq_len(nrow(ctx$regressions))) {
      r <- ctx$regressions[i, ]
      S <- c(S, sprintf("  %-20s k=%2d  slope=%9.5f  se=%8.5f  p=%.4f  R2=%s",
                        r$moderator, r$k, r$slope, r$se, r$p,
                        if (is.na(r$R2)) "NA" else sprintf("%.1f%%", r$R2)))
    }
  }
  S <- c(S, strrep("-", 60), "PUBLICATION BIAS (G5)")
  S <- c(S, paste0("  ", ctx$pb$note))
  if (!is.null(ctx$pb$eg)) S <- c(S, sprintf("  Egger: intercept=%.4f z=%.3f p=%.4f",
                                              ctx$pb$eg$intercept, ctx$pb$eg$z, ctx$pb$eg$p))
  if (!is.null(ctx$pb$rank)) S <- c(S, sprintf("  Begg : tau=%.4f p=%.4f",
                                                ctx$pb$rank$tau, ctx$pb$rank$p))
  if (!is.null(ctx$pb$trimfill)) S <- c(S, sprintf("  Trim-fill: k0=%d, adjusted=%s",
                                                   ctx$pb$trimfill$k0,
                                                   .md_ci(to_pct(ctx$pb$trimfill$est),
                                                          to_pct(ctx$pb$trimfill$lo),
                                                          to_pct(ctx$pb$trimfill$up))))
  S <- c(S, strrep("-", 60), "ROBUSTNESS")
  if (!is.null(ctx$l1o)) {
    S <- c(S, sprintf("  leave1out range: %.2f%% ~ %.2f%%", min(ctx$l1o$pct), max(ctx$l1o$pct)))
  }
  if (!is.null(ctx$flag))
    S <- c(S, sprintf("  flagged (not removed): %d", sum(ctx$flag$flagged)))
  S <- c(S, paste0("  verdict: ", ctx$robust$note))
  S <- c(S, strrep("-", 60), "FIGURES")
  for (nm in names(ctx$figs)) if (file.exists(ctx$figs[[nm]]))
    S <- c(S, sprintf("  %-24s %s", nm, basename(ctx$figs[[nm]])))
  S <- c(S, strrep("=", 60))
  writeLines(S, file.path(out, "summary.txt"), useBytes = TRUE)

  invisible(TRUE)
}
