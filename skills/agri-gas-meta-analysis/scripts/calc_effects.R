#!/usr/bin/env Rscript
# =============================================================================
# calc_effects.R — 效应量计算（SKILL 质量关卡 G2）
#
# 支持两类输入：
#   raw_statistics     : 由 均值 / 标准差 / 重复数 现算效应量与抽样方差
#   precomputed_effect : 直接采用外部给出的效应量与方差
#
# 效应量度量（measure）：
#   ROM  —— 响应比对数 ln(T/C)，默认。适用于跨 2 个数量级的 N2O / CH4 通量
#   MD   —— 均值差
#   SMD  —— 标准化均值差 (Hedges' g)
#   ZCOR —— Fisher's z 相关系数
#   OR   —— 对数优势比（仅试验型比例数据）
#
# 本脚本绝不修改阈值、不剔除离群值；离群诊断交由 diagnose.R 显式报告。
# =============================================================================

suppressPackageStartupMessages({ library(metafor) })

#' @param df       已通过 validate_input 的数据框
#' @param measure  "ROM" | "MD" | "SMD" | "ZCOR" | "OR"
#' @return list(data = 追加 yi/vi 的数据框, measure, weights_basis, log)
calc_effects <- function(df, measure = "ROM") {
  measure <- toupper(measure)
  allowed <- c("ROM", "MD", "SMD", "ZCOR", "OR")
  if (!measure %in% allowed) {
    stop("不支持的 measure: ", measure, "；可选：", paste(allowed, collapse = ", "))
  }

  log <- character(0)
  add <- function(...) log <<- c(log, paste0(...))

  add("== 效应量计算 ==")
  add("度量: ", measure)

  has_stats <- all(c("treatment_mean", "treatment_sd", "n_treatment",
                     "control_mean", "control_sd", "n_control") %in% names(df))
  has_prec  <- all(c("effect_size", "effect_size_var", "measure") %in% names(df))

  if (has_stats) {
    add("输入模式: raw_statistics（由原始统计量计算）")
    n_before <- nrow(df)

    # 丢弃无法计算的记录前先显式记录，绝不静默
    need <- c("treatment_mean", "treatment_sd", "n_treatment",
              "control_mean", "control_sd", "n_control")
    complete <- stats::complete.cases(df[, need])
    if (!all(complete)) {
      add("[注意] ", sum(!complete), " 条记录原始统计量不完整，将被排除并逐条列出：")
      for (i in which(!complete)) add("    - ", df$study_id[i])
    }
    d <- df[complete, , drop = FALSE]

    es <- switch(measure,
      ROM  = escalc("ROM",  m1i = d$treatment_mean, sd1i = d$treatment_sd, n1i = d$n_treatment,
                            m2i = d$control_mean,   sd2i = d$control_sd,   n2i = d$n_control),
      MD   = escalc("MD",   m1i = d$treatment_mean, sd1i = d$treatment_sd, n1i = d$n_treatment,
                            m2i = d$control_mean,   sd2i = d$control_sd,   n2i = d$n_control),
      SMD  = escalc("SMD",  m1i = d$treatment_mean, sd1i = d$treatment_sd, n1i = d$n_treatment,
                            m2i = d$control_mean,   sd2i = d$control_sd,   n2i = d$n_control),
      ZCOR = escalc("ZCOR", ri = d$treatment_mean, ni = d$n_treatment),
      OR   = escalc("OR",   ai = d$treatment_mean, n1i = d$n_treatment,
                            ci = d$control_mean,   n2i = d$n_control)
    )
    d$yi <- as.numeric(es$yi)
    d$vi <- as.numeric(es$vi)
    add("计算完成：", nrow(d), " 条有效效应量（原始 ", n_before, " 条）")

  } else if (has_prec) {
    add("输入模式: precomputed_effect（采用外部效应量）")
    d <- df
    d$yi <- as.numeric(d$effect_size)
    d$vi <- as.numeric(d$effect_size_var)
    bad <- which(!is.finite(d$yi) | !is.finite(d$vi) | d$vi <= 0)
    if (length(bad)) {
      add("[注意] ", length(bad), " 条效应量或方差无效，将被排除：",
          paste(d$study_id[bad], collapse = ", "))
      d <- d[-bad, , drop = FALSE]
    }
    given <- unique(stats::na.omit(d$measure))
    add("外部声明的 measure: ", paste(given, collapse = ", "))
    if (length(given) == 1 && toupper(given) != measure) {
      add("[警告] 外部声明的 measure (", given, ") 与请求的 measure (", measure,
          ") 不一致；下游百分比转换将按请求的 measure 解释。")
    }
    add("计算完成：", nrow(d), " 条有效效应量")
  } else {
    stop("输入既不含原始统计量，也不含预备效应量。请先通过 validate_input()。")
  }

  if (nrow(d) < 3) stop("有效记录数 < 3，无法进行随机效应合并。")

  add("")
  add("-- 效应量分布（对数尺度）--")
  add("  min = ", fmt(min(d$yi), 4), " ; median = ", fmt(stats::median(d$yi), 4),
      " ; max = ", fmt(max(d$yi), 4))
  add("  抽样方差: min = ", fmt(min(d$vi), 6), " ; max = ", fmt(max(d$vi), 6))
  if (measure == "ROM") {
    add("  对应百分比变化: min = ", fmt(to_pct(min(d$yi)), 2), "% ; max = ",
        fmt(to_pct(max(d$yi)), 2), "%")
  }

  tiny <- which(d$vi < 1e-10)
  if (length(tiny)) {
    add("")
    add("[警告] ", length(tiny), " 条记录抽样方差趋近 0（", paste(d$study_id[tiny], collapse = ", "),
        "），其权重会被极度放大。建议核查原始标准差，或在报告中将该结论标注为不稳定。")
  }

  list(data = d, measure = measure, log = log)
}

if (sys.nframe() == 0L && !interactive()) {
  a <- commandArgs(trailingOnly = TRUE)
  if (length(a) >= 2) {
    source(file.path(dirname(sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[1])),
                     "lib_common.R"))
    df <- read_input(a[1])
    r <- calc_effects(df, measure = if (length(a) >= 2) a[2] else "ROM")
    cat(paste(r$log, collapse = "\n"), "\n")
    if (length(a) >= 3) write.csv(r$data, a[3], row.names = FALSE, na = "", fileEncoding = "UTF-8")
  }
}
