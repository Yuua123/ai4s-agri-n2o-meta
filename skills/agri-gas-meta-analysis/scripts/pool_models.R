#!/usr/bin/env Rscript
# =============================================================================
# pool_models.R — 合并模型与调节效应（SKILL 质量关卡 G3 / G4）
#
# G3 异质性门槛：I² > I2_THRESHOLD(默认 60%) 时，禁止只报告总体合并值，
#    必须同时报告亚组分析或 meta 回归结果，否则报告生成阶段会打回。
# G4 亚组最小规模：k < min_k 的分组只列出研究数，不报告合并效应与 p 值。
# =============================================================================

suppressPackageStartupMessages({ library(metafor) })

#' 随机效应主模型
pool_overall <- function(d, method = "REML") {
  rma(yi = yi, vi = vi, data = d, method = method)
}

#' 亚组合并：对离散调节变量逐组拟合
subgroup_analysis <- function(d, mod, min_k = 3, method = "REML") {
  stopifnot(mod %in% names(d))
  v <- d[[mod]]
  keep <- !is.na(v) & nzchar(as.character(v))
  d2 <- d[keep, , drop = FALSE]
  d2$.grp <- as.character(d2[[mod]])

  groups <- names(sort(table(d2$.grp), decreasing = TRUE))
  rows <- list(); skipped <- character(0)
  for (g in groups) {
    sub <- d2[d2$.grp == g, , drop = FALSE]
    if (nrow(sub) < min_k) {
      skipped <- c(skipped, sprintf("%s (k=%d)", g, nrow(sub)))
      next
    }
    m <- rma(yi = sub$yi, vi = sub$vi, method = method)
    rows[[g]] <- rma_row(m, label = g)
  }

  pooled <- if (length(rows)) do.call(rbind, rows) else NULL
  rownames(pooled) <- NULL

  # 组间差异检验（混合效应模型，仅纳入 k>=min_k 的分组）
  qm <- NULL
  if (!is.null(pooled)) {
    ok_groups <- pooled$label
    d3 <- d2[d2$.grp %in% ok_groups, , drop = FALSE]
    d3$.grp <- factor(d3$.grp, levels = ok_groups)
    if (nlevels(d3$.grp) >= 2) {
      mm <- rma(yi = yi, vi = vi, mods = ~ d3$.grp, data = d3, method = method)
      qm <- list(QM = as.numeric(mm$QM), df = as.integer(mm$QMdf[1]),
                 p = as.numeric(mm$QMp), R2 = mm$R2, model = mm)
    }
  }
  list(table = pooled, QM = qm, skipped = skipped, n_groups = length(groups))
}

#' 连续调节变量 meta 回归（单变量）
meta_regression <- function(d, mod, method = "REML") {
  v <- d[[mod]]
  keep <- !is.na(v) & is.finite(v)
  d2 <- d[keep, , drop = FALSE]
  if (nrow(d2) < 4 || length(unique(d2[[mod]])) < 3) return(NULL)
  d2$.x <- as.numeric(d2[[mod]])
  m <- try(rma(yi = yi, vi = vi, mods = ~ .x, data = d2, method = method), silent = TRUE)
  if (inherits(m, "try-error")) return(NULL)
  data.frame(
    moderator = short_mod(mod),
    k = m$k,
    slope = as.numeric(m$b[2]),
    se = as.numeric(m$se[2]),
    p = as.numeric(m$pval[2]),
    QM = as.numeric(m$QM), QMp = as.numeric(m$QMp),
    R2 = if (is.null(m$R2)) NA_real_ else m$R2,
    stringsAsFactors = FALSE
  )
}

#' 多调节变量 + 多水平调节变量扫描
moderator_scan <- function(d, min_k = 3, method = "REML") {
  mods <- moderator_cols(d)
  out_tab <- list(); out_reg <- list(); notes <- character(0)

  for (md in mods) {
    v <- d[[md]]
    keep <- !is.na(v) & (if (is.character(v)) nzchar(trimws(v)) else is.finite(as.numeric(v)))
    vk <- v[keep]
    nun <- length(unique(vk))

    is_numeric_like <- is.numeric(vk) && nun >= 3 && !is.character(v)

    if (is_numeric_like) {
      r <- meta_regression(d, md, method)
      if (!is.null(r)) {
        out_reg[[md]] <- r
      } else {
        notes <- c(notes, sprintf("%s：k 或取值水平不足，跳过 meta 回归", short_mod(md)))
      }
    } else {
      s <- subgroup_analysis(d, md, min_k = min_k, method = method)
      if (!is.null(s$table)) {
        s$table$moderator <- short_mod(md)
        out_tab[[md]] <- s$table
        if (length(s$skipped))
          notes <- c(notes, sprintf("%s：k<%d 未报告的分组 → %s",
                                    short_mod(md), min_k, paste(s$skipped, collapse = "; ")))
      } else {
        notes <- c(notes, sprintf("%s：所有分组 k<%d，无法做亚组分析", short_mod(md), min_k))
      }
    }
  }

  list(
    subgroups = if (length(out_tab)) do.call(rbind, out_tab) else NULL,
    regressions = if (length(out_reg)) do.call(rbind, out_reg) else NULL,
    notes = notes
  )
}

#' 质量关卡 G3：异质性门槛判定
gate_heterogeneity <- function(overall, i2_threshold = 60, has_moderator = FALSE) {
  i2 <- as.numeric(overall$I2)
  pass <- i2 <= i2_threshold || isTRUE(has_moderator)
  list(
    I2 = i2,
    tau2 = as.numeric(overall$tau2),
    QE = as.numeric(overall$QE),
    QEp = as.numeric(overall$QEp),
    threshold = i2_threshold,
    pass = pass,
    message = if (pass) {
      sprintf("I² = %.1f%%，%s", i2,
              if (i2 <= i2_threshold) "低于异质性门槛，可直接报告总体合并结论。"
              else "超过门槛，但已提供亚组/回归分析，满足要求。")
    } else {
      sprintf("I² = %.1f%% 超过 %.0f%% 门槛且未提供任何调节效应分析：报告不完整，禁止只给出总体合并值。",
              i2, i2_threshold)
    }
  )
}
