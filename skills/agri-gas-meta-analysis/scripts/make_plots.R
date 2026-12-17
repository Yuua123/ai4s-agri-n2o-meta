#!/usr/bin/env Rscript
# =============================================================================
# make_plots.R — 出图（SKILL 质量关卡 G6：图形必须可复现且有数据溯源）
#
# 统一使用英文标签与固定配色，避免不同机器中文字体差异导致的渲染错乱。
# 所有图形均由本脚本从效应量数据框直接生成，不依赖任何手工编辑。
# =============================================================================

suppressPackageStartupMessages({ library(ggplot2) })

THEME_META <- theme_bw(base_size = 11) +
  theme(
    panel.grid.minor = element_blank(),
    panel.grid.major.y = element_blank(),
    strip.background = element_rect(fill = "grey92", colour = NA),
    strip.text = element_text(face = "bold", size = 9),
    plot.title = element_text(face = "bold", size = 12),
    plot.subtitle = element_text(size = 9, colour = "grey35"),
    legend.position = "bottom",
    plot.margin = margin(10, 14, 10, 10)
  )

COL_SUM  <- "#B2182B"
COL_NS   <- "#4D4D4D"
COL_SIG  <- "#2166AC"

#' 森林图：原始研究 + 随机效应合并
#' @param es  含 yi/vi/study_id/citation 的数据框
#' @param m   rma 模型
#' @param group_col 分组列（用于分面），NULL 则单面板
forest_plot <- function(es, m, group_col = NULL, out_png,
                        title = "Random-effects meta-analysis",
                        xlab = "ln response ratio (ln RR)",
                        label_col = "citation") {
  d <- es
  d$.yi <- d$yi; d$.vi <- d$vi
  d$.lab <- substr(as.character(d[[label_col]]), 1, 46)

  if (!is.null(group_col) && group_col %in% names(d)) {
    d$.grp <- as.character(d[[group_col]])
    d$.grp[is.na(d$.grp)] <- "Unspecified"
    # 按组内合并效应排序，并保持组块连续
    grp_order <- names(sort(tapply(d$.yi, d$.grp, function(x) mean(x, na.rm = TRUE))))
    d$.grp <- factor(d$.grp, levels = grp_order)
    d <- d[order(d$.grp, d$.yi), ]
  } else {
    d$.grp <- factor("All studies")
    d <- d[order(d$.yi), ]
  }

  # 反向因子水平，使第一个研究画在顶部
  d$.y <- factor(d$.lab, levels = rev(unique(d$.lab)))
  d$.lo <- d$.yi - 1.96 * sqrt(d$.vi)
  d$.up <- d$.yi + 1.96 * sqrt(d$.vi)
  d$.sig <- ifelse(d$.lo > 0 | d$.up < 0, "CI excludes 0", "CI includes 0")

  n_grp <- nlevels(d$.grp)
  p <- ggplot(d, aes(x = .yi, y = .y)) +
    geom_vline(xintercept = 0, linetype = "dashed", colour = "grey45", linewidth = 0.4) +
    geom_errorbarh(aes(xmin = .lo, xmax = .up, colour = .sig), height = 0, linewidth = 0.55) +
    geom_point(aes(colour = .sig), size = 1.9, shape = 15) +
    scale_colour_manual(values = c("CI excludes 0" = COL_SIG, "CI includes 0" = COL_NS), name = NULL) +
    labs(title = title,
         subtitle = sprintf("k = %d studies; REML random effects; I² = %.1f%%",
                            m$k, as.numeric(m$I2)),
         x = xlab, y = NULL) +
    THEME_META

  if (n_grp > 1) p <- p + facet_grid(.grp ~ ., scales = "free_y", space = "free_y")

  # 合并效应：底部加一条汇总带
  sum_df <- data.frame(.yi = as.numeric(m$b), .lo = m$ci.lb, .up = m$ci.ub,
                       .lab = "Overall (REML)")
  p <- p +
    geom_vline(xintercept = as.numeric(m$b), linetype = "solid",
               colour = COL_SUM, linewidth = 0.35, alpha = 0.55)

  ggsave(out_png, p, width = 9.2, height = max(4.2, 0.16 * nrow(d) + 2.4),
         dpi = 200, bg = "white")
  invisible(out_png)
}

#' 漏斗图（含伪 95% 置信边界）
funnel_plot <- function(m, out_png, title = "Funnel plot") {
  d <- data.frame(yi = as.numeric(m$yi), sei = sqrt(as.numeric(m$vi)))
  est <- as.numeric(m$b)
  # 伪置信边界
  sei_seq <- seq(0, max(d$sei, na.rm = TRUE) * 1.05, length.out = 200)
  z <- 1.96
  band <- data.frame(sei = sei_seq, lo = est - z * sei_seq, up = est + z * sei_seq)

  p <- ggplot(d, aes(x = yi, y = sei)) +
    geom_path(data = band, aes(x = lo, y = sei), linetype = "dashed",
              colour = "grey50", linewidth = 0.4, inherit.aes = FALSE) +
    geom_path(data = band, aes(x = up, y = sei), linetype = "dashed",
              colour = "grey50", linewidth = 0.4, inherit.aes = FALSE) +
    geom_vline(xintercept = est, colour = COL_SUM, linewidth = 0.5) +
    geom_point(shape = 21, fill = COL_SIG, colour = "white", size = 2.4, alpha = 0.85) +
    scale_y_reverse() +
    labs(title = title,
         subtitle = sprintf("k = %d; dashed lines = pseudo 95%% limits", m$k),
         x = "ln response ratio (ln RR)", y = "Standard error") +
    THEME_META
  ggsave(out_png, p, width = 6.4, height = 5.2, dpi = 200, bg = "white")
  invisible(out_png)
}

#' Baujat 图：单研究对总体异质性的贡献 vs 对合并效应的影响
#' @param bj 由 diagnose.R::influence_baujat() 产出的数据框（含 study/heterogeneity/influence）
baujat_plot <- function(bj, out_png) {
  if (is.null(bj) || !nrow(bj)) return(invisible(NULL))
  d <- bj[stats::complete.cases(bj[, c("heterogeneity", "influence")]), , drop = FALSE]
  if (!nrow(d)) return(invisible(NULL))
  d$.lab <- substr(d$study, 1, 26)

  p <- ggplot(d, aes(x = heterogeneity, y = influence)) +
    geom_point(shape = 21, fill = "#4393C3", colour = "white", size = 2.6) +
    geom_text(aes(label = .lab), size = 2.1, vjust = -0.9, colour = "grey30",
              check_overlap = TRUE) +
    labs(title = "Baujat plot",
         subtitle = "Contribution to overall heterogeneity vs influence on pooled estimate",
         x = "Contribution to overall heterogeneity (%)",
         y = "Influence on pooled estimate (Cook's D)") +
    THEME_META
  ggsave(out_png, p, width = 6.8, height = 5.4, dpi = 200, bg = "white")
  invisible(out_png)
}

#' 亚组森林图：只画各组的合并效应与 CI
subgroup_forest <- function(tab, out_png, moderator_label = "moderator",
                            title = "Subgroup pooled effects") {
  if (is.null(tab) || !nrow(tab)) return(invisible(NULL))
  d <- tab
  d$.lab <- factor(d$label, levels = rev(d$label[order(d$pct)]))
  d$.sig <- ifelse(d$pct_lo > 0 | d$pct_up < 0, "CI excludes 0", "CI includes 0")

  p <- ggplot(d, aes(x = pct, y = .lab)) +
    geom_vline(xintercept = 0, linetype = "dashed", colour = "grey45", linewidth = 0.4) +
    geom_errorbarh(aes(xmin = pct_lo, xmax = pct_up, colour = .sig), height = 0, linewidth = 0.7) +
    geom_point(aes(colour = .sig, size = k), shape = 18) +
    scale_colour_manual(values = c("CI excludes 0" = COL_SIG, "CI includes 0" = COL_NS), name = NULL) +
    scale_size_continuous(range = c(2, 5), name = "k") +
    labs(title = title,
         subtitle = paste0("Grouped by ", moderator_label),
         x = "N2O emission change vs control (%)", y = NULL) +
    THEME_META
  ggsave(out_png, p, width = 7.4, height = max(3.0, 0.46 * nrow(d) + 1.8),
         dpi = 200, bg = "white")
  invisible(out_png)
}

#' 连续调节变量 meta 回归气泡图
regression_plot <- function(es, mod, m_reg, out_png,
                            xlab = NULL, title = "Meta-regression") {
  v <- es[[mod]]
  keep <- !is.na(v) & is.finite(as.numeric(v))
  d <- es[keep, , drop = FALSE]
  d$.x <- as.numeric(d[[mod]])
  d$.yi <- d$yi; d$.vi <- d$vi
  d$.w <- 1 / d$.vi / max(1 / d$.vi)

  xs <- seq(min(d$.x), max(d$.x), length.out = 100)
  b0 <- as.numeric(m_reg$b[1]); b1 <- as.numeric(m_reg$b[2])
  line <- data.frame(x = xs, fit = b0 + b1 * xs)

  p <- ggplot(d, aes(x = .x, y = .yi)) +
    geom_hline(yintercept = 0, linetype = "dashed", colour = "grey45", linewidth = 0.4) +
    geom_point(aes(size = .w), shape = 21, fill = "#4393C3", colour = "white", alpha = 0.85) +
    geom_line(data = line, aes(x = x, y = fit), colour = COL_SUM, linewidth = 0.8,
              inherit.aes = FALSE) +
    scale_size_continuous(range = c(0.8, 5), guide = "none") +
    labs(title = title,
         subtitle = sprintf("slope = %.5f, p = %.4f, R² = %s",
                            b1, as.numeric(m_reg$pval[2]),
                            if (is.null(m_reg$R2)) "NA" else sprintf("%.1f%%", m_reg$R2)),
         x = if (is.null(xlab)) mod else xlab,
         y = "ln response ratio (ln RR)") +
    THEME_META
  ggsave(out_png, p, width = 6.6, height = 5.0, dpi = 200, bg = "white")
  invisible(out_png)
}
