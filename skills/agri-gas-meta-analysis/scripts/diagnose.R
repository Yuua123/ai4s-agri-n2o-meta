#!/usr/bin/env Rscript
# =============================================================================
# diagnose.R — 异质性、发表偏倚与稳健性诊断（SKILL 质量关卡 G5）
#
# G5 发表偏倚门槛：k < 10 时检出能力不足，必须显式标注"不做结论"，
#    禁止在样本量不足时给出"无发表偏倚"的断言。
# =============================================================================

suppressPackageStartupMessages({ library(metafor) })

#' 发表偏倚检验
publication_bias <- function(m, min_k_egger = 10) {
  k <- m$k
  out <- list(k = k, eligible = k >= min_k_egger, eg = NULL, rank = NULL, trimfill = NULL)

  if (!out$eligible) {
    out$note <- sprintf(
      "k = %d < %d：发表偏倚检验的统计功效不足，本报告不做任何关于发表偏倚有无的结论。漏斗图仅作视觉参考。",
      k, min_k_egger)
    return(out)
  }

  eg <- try(regtest(m, model = "rma", predictor = "sei"), silent = TRUE)
  if (!inherits(eg, "try-error")) {
    out$eg <- list(z = as.numeric(eg$zval), p = as.numeric(eg$pval),
                   intercept = as.numeric(eg$est), se = as.numeric(eg$se))
  }
  rk <- try(ranktest(m), silent = TRUE)
  if (!inherits(rk, "try-error")) {
    out$rank <- list(tau = as.numeric(rk$tau), p = as.numeric(rk$pval))
  }
  tf <- try(trimfill(m), silent = TRUE)
  if (!inherits(tf, "try-error")) {
    out$trimfill <- list(k0 = as.numeric(tf$k0),
                         est = as.numeric(tf$b), lo = tf$ci.lb, up = tf$ci.ub,
                         p = as.numeric(tf$pval))
  }
  out$note <- sprintf("k = %d ≥ %d，发表偏倚检验可执行。", k, min_k_egger)
  out
}

#' 留一法敏感性分析
#' metafor 5.x 的 leave1out() 返回 list.rma，标签在 $slab 而非 rownames
sensitivity_leave1out <- function(m, study_ids = NULL) {
  lo <- try(leave1out(m), silent = TRUE)
  if (inherits(lo, "try-error")) return(NULL)
  est <- as.numeric(lo$estimate)
  n <- length(est)
  ids <- if (!is.null(study_ids) && length(study_ids) == n) as.character(study_ids)
         else if (!is.null(lo$slab) && length(lo$slab) == n) as.character(lo$slab)
         else sprintf("obs_%03d", seq_len(n))
  data.frame(study = ids, estimate = est,
             se = as.numeric(lo$se), ci.lb = as.numeric(lo$ci.lb),
             ci.ub = as.numeric(lo$ci.ub), p = as.numeric(lo$pval),
             tau2 = as.numeric(lo$tau2), I2 = as.numeric(lo$I2),
             pct = to_pct(est), stringsAsFactors = FALSE)
}

#' 影响诊断明细（metafor 5.x：influence(m)$inf 为 list.rma）
influence_table <- function(m, study_ids = NULL) {
  inf <- try(influence(m), silent = TRUE)
  if (inherits(inf, "try-error")) return(NULL)
  if (is.null(inf$inf)) return(NULL)
  df <- try(as.data.frame(inf$inf), silent = TRUE)
  if (inherits(df, "try-error") || !nrow(df)) return(NULL)
  n <- nrow(df)
  ids <- if (!is.null(study_ids) && length(study_ids) == n) as.character(study_ids)
         else if (!is.null(inf$inf$slab) && length(inf$inf$slab) == n) as.character(inf$inf$slab)
         else sprintf("obs_%03d", seq_len(n))
  df$study <- ids
  df
}

#' Baujat 图：单研究对总体异质性的贡献 vs 对合并效应的影响
influence_baujat <- function(m, study_ids = NULL) {
  df <- influence_table(m, study_ids)
  if (is.null(df)) return(NULL)
  # hat 即 Baujat 图的横轴（贡献百分比 ×100）
  het <- if ("hat" %in% names(df)) df$hat * 100 else rep(NA_real_, nrow(df))
  infl <- if ("cook.d" %in% names(df)) abs(df$cook.d)
          else if ("dffits" %in% names(df)) abs(df$dffits)
          else rep(NA_real_, nrow(df))
  data.frame(study = df$study, heterogeneity = het, influence = infl,
             rstudent = if ("rstudent" %in% names(df)) df$rstudent else NA_real_,
             stringsAsFactors = FALSE)
}

#' 离群与高影响点识别（只标记，不删除）
flag_influential <- function(m, study_ids, alpha = 0.05) {
  df <- influence_table(m, study_ids)
  if (is.null(df)) return(NULL)
  out <- data.frame(study_id = df$study, stringsAsFactors = FALSE)
  out$rstudent <- if ("rstudent" %in% names(df)) as.numeric(df$rstudent) else NA_real_
  out$cook_d   <- if ("cook.d" %in% names(df)) as.numeric(df$cook.d) else NA_real_
  out$hat      <- if ("hat" %in% names(df)) as.numeric(df$hat) else NA_real_
  out$weight   <- if ("weight" %in% names(df)) as.numeric(df$weight) else NA_real_
  z_crit <- stats::qnorm(1 - alpha / 2)
  out$outlier <- !is.na(out$rstudent) & abs(out$rstudent) > z_crit
  # Cook's D 常用经验阈值：> 1 为强影响；此处同时用 4/k 的宽松参考
  k <- nrow(out)
  out$high_influence <- !is.na(out$cook_d) & out$cook_d > max(4 / k, 0.5)
  out$flagged <- out$outlier | out$high_influence
  out
}

#' 子集稳健性：剔除全部高影响点后重新合并，检验结论是否翻转
robustness_drop_flagged <- function(m, es, flag, method = "REML") {
  if (is.null(flag) || !any(flag$flagged)) {
    return(list(done = FALSE,
                note = "未识别到离群或高影响点，结论对单点剔除稳健。"))
  }
  drop_ids <- flag$study_id[flag$flagged]
  keep <- setdiff(es$study_id, drop_ids)
  d2 <- es[es$study_id %in% keep, , drop = FALSE]
  if (nrow(d2) < 3) return(list(done = FALSE, note = "剔除后有效记录 < 3，无法重算。"))
  m2 <- rma(yi = d2$yi, vi = d2$vi, method = method)
  sign_flip <- sign(as.numeric(m2$b)) != sign(as.numeric(m$b))
  ci_cross  <- !(m2$ci.lb > 0 || m2$ci.ub < 0) & (m$ci.lb > 0 || m$ci.ub < 0)
  list(done = TRUE, dropped = drop_ids, k = nrow(d2), model = m2,
       sign_flip = sign_flip, ci_cross_zero = ci_cross,
       note = if (sign_flip) "剔除后合并效应方向翻转——结论不稳健，必须在报告中显式披露。"
              else if (ci_cross) "剔除后置信区间跨越 0——结论的显著性依赖少数高影响点，需在报告中标注。"
              else "剔除后方向与显著性均未改变，结论稳健。")
}

#' 汇总诊断文本
diagnose_report <- function(pb, l1o, flag, robust, m = NULL) {
  L <- character(0); add <- function(...) L <<- c(L, paste0(...))
  add("== 诊断 ==")
  add("")
  add("-- 发表偏倚 --")
  add(pb$note)
  if (!is.null(pb$eg))
    add(sprintf("  Egger 回归: intercept = %.4f (se %.4f), z = %.3f, p = %.4f",
                pb$eg$intercept, pb$eg$se, pb$eg$z, pb$eg$p))
  if (!is.null(pb$rank))
    add(sprintf("  Begg 秩相关: tau = %.4f, p = %.4f", pb$rank$tau, pb$rank$p))
  if (!is.null(pb$trimfill))
    add(sprintf("  Trim-and-fill: 推断缺失研究数 k0 = %d，调整后 %.2f%% [%.2f%%, %.2f%%]",
                pb$trimfill$k0, to_pct(pb$trimfill$est),
                to_pct(pb$trimfill$lo), to_pct(pb$trimfill$up)))

  add("")
  add("-- 留一法敏感性 --")
  if (!is.null(l1o)) {
    base <- if (!is.null(m)) to_pct(as.numeric(m$b)) else NA_real_
    base_lo <- if (!is.null(m)) to_pct(m$ci.lb) else NA_real_
    base_up <- if (!is.null(m)) to_pct(m$ci.ub) else NA_real_
    add(sprintf("  合并效应范围: %.2f%% ~ %.2f%%（全模型 %.2f%% [%.2f%%, %.2f%%]）",
                min(l1o$pct), max(l1o$pct), base, base_lo, base_up))
    if (!is.na(base)) {
      flip <- sum(sign(l1o$estimate) != sign(as.numeric(m$b)))
      sig_lost <- sum((l1o$ci.lb > 0 | l1o$ci.ub < 0) == FALSE)
      add(sprintf("  剔除任一研究后方向翻转数: %d；剔除后 CI 跨越 0 数: %d（共 k=%d）",
                  flip, sig_lost, nrow(l1o)))
    }
  } else add("  无法执行。")

  add("")
  add("-- 离群与高影响点 --")
  if (!is.null(flag)) {
    n_flag <- sum(flag$flagged)
    if (n_flag == 0) add("  未识别到离群或高影响点。")
    else {
      add(sprintf("  标记 %d 条（只标记不删除）: %s", n_flag,
                  paste(flag$study_id[flag$flagged], collapse = ", ")))
    }
  } else add("  无法执行。")

  add("")
  add("-- 稳健性 --")
  add(" ", robust$note)
  L
}
