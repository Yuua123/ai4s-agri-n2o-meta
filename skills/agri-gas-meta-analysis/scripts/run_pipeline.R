#!/usr/bin/env Rscript
# =============================================================================
# run_pipeline.R — agri-gas-meta-analysis 一键流水线
#
# 用法：
#   Rscript run_pipeline.R --input <csv> --outdir <dir> [--measure ROM]
#                          [--outcome cumulative_N2O,N2O] [--i2-threshold 60]
#                          [--min-k 3] [--group moderator_om_type]
#                          [--label-col citation] [--study-label study_id]
#
# 设计原则：
#   1. 不做任何静默写入：所有产物路径在结束时统一列出。
#   2. 不做任何静默失败：任一关卡失败即停止，并把原因写进 analysis.log。
#   3. 全部参数写入 run_parameters.txt，并生成 rerun 脚本保证可复现。
# =============================================================================

suppressPackageStartupMessages({
  library(metafor); library(ggplot2); library(readr); library(dplyr)
})

# ---- 定位脚本目录并载入依赖 -------------------------------------------------
script_dir <- local({
  a <- commandArgs(FALSE)
  f <- grep("^--file=", a, value = TRUE)
  if (length(f)) dirname(normalizePath(sub("^--file=", "", f[1]))) else getwd()
})
`%||%` <- function(a, b) if (is.null(a) || length(a) == 0 || (length(a) == 1 && is.na(a))) b else a

for (f in c("lib_common.R", "validate_input.R", "calc_effects.R",
            "pool_models.R", "diagnose.R", "make_plots.R")) {
  source(file.path(script_dir, f), encoding = "UTF-8")
}

# ---- 参数解析 --------------------------------------------------------------
parse_args <- function(a) {
  out <- list()
  i <- 1
  while (i <= length(a)) {
    t <- a[i]
    if (grepl("^--[a-zA-Z0-9-]+=", t)) {
      k <- sub("^--", "", sub("=.*$", "", t))
      v <- sub("^[^=]*=", "", t)
      out[[k]] <- v
      i <- i + 1
    } else if (grepl("^--[a-zA-Z0-9-]+$", t) && i < length(a) && !grepl("^--", a[i + 1])) {
      out[[sub("^--", "", t)]] <- a[i + 1]
      i <- i + 2
    } else {
      i <- i + 1
    }
  }
  out
}

opt <- parse_args(commandArgs(trailingOnly = TRUE))
input_csv   <- opt$input
outdir      <- opt$outdir %||% "analysis_output"
measure     <- toupper(opt$measure %||% "ROM")
outcome_flt <- if (!is.null(opt$outcome) && nzchar(opt$outcome)) strsplit(opt$outcome, ",")[[1]] else NULL
i2_thr      <- as.numeric(opt[["i2-threshold"]] %||% 60)
min_k       <- as.integer(opt[["min-k"]] %||% 3)
group_col   <- opt$group
label_col   <- opt[["label-col"]] %||% "citation"
study_label <- opt[["study-label"]] %||% "study_id"
mod_reg     <- opt[["mod-for-plot"]]   # 指定要画回归气泡图的连续调节变量

if (is.null(input_csv) || !nzchar(input_csv)) stop("必须提供 --input <csv>")
if (!file.exists(input_csv)) stop("输入文件不存在: ", input_csv)

dir.create(outdir, recursive = TRUE, showWarnings = FALSE)
fig_dir <- file.path(outdir, "figures"); dir.create(fig_dir, showWarnings = FALSE)
data_dir <- file.path(outdir, "data");   dir.create(data_dir, showWarnings = FALSE)
log_path <- file.path(outdir, "analysis.log")
if (file.exists(log_path)) file.remove(log_path)
LOG <- .make_logger(log_path)
fail <- function(...) { LOG(..., level = "ERROR"); stop(paste0(...), call. = FALSE) }

LOG("================ agri-gas-meta-analysis pipeline ================")
LOG("输入: ", normalizePath(input_csv))
LOG("输出目录: ", normalizePath(outdir, mustWork = FALSE))
LOG("参数: measure=", measure, " outcome=", paste(outcome_flt %||% "ALL", collapse = "|"),
    " i2_threshold=", i2_thr, " min_k=", min_k,
    " group=", group_col %||% "AUTO", " label_col=", label_col)

# ---- G0 环境 ---------------------------------------------------------------
env <- check_environment()
for (l in env$lines) LOG(sub("^", "[env] ", l))
writeLines(env$lines, file.path(outdir, "environment.txt"), useBytes = TRUE)
if (!env$ok) fail("环境检查未通过，流程中止。详见 environment.txt")

# ---- G1 校验 ---------------------------------------------------------------
raw <- read_input(input_csv)
v <- validate_input(raw, outcome_filter = outcome_flt, min_k = min_k)
writeLines(v$report, file.path(data_dir, "validation.txt"), useBytes = TRUE)
for (l in v$report) LOG("[validate] ", l)
if (!v$ok) fail("输入校验未通过，流程中止。详见 data/validation.txt")

# ---- G2 效应量 -------------------------------------------------------------
ce <- calc_effects(v$data, measure = measure)
for (l in ce$log) LOG("[effects] ", l)
es <- ce$data
if (nrow(es) < 3) fail("有效效应量 < 3，无法合并。")

# ---- 主模型 ----------------------------------------------------------------
m <- pool_overall(es)
LOG(sprintf("[pool] 总体: %.2f%% [%.2f%%, %.2f%%], p = %.4f, k = %d, I2 = %.1f%%, tau2 = %.4f",
            to_pct(as.numeric(m$b)), to_pct(m$ci.lb), to_pct(m$ci.ub), m$pval,
            m$k, as.numeric(m$I2), as.numeric(m$tau2)))

# ---- 调节变量 --------------------------------------------------------------
scan <- moderator_scan(es, min_k = min_k)
for (nt in scan$notes) LOG("[moderator] ", nt)
if (!is.null(scan$subgroups)) {
  LOG("[moderator] 亚组表行数 = ", nrow(scan$subgroups))
  write.csv(scan$subgroups, file.path(data_dir, "subgroups.csv"),
            row.names = FALSE, na = "", fileEncoding = "UTF-8")
}
if (!is.null(scan$regressions)) {
  LOG("[moderator] meta 回归条目 = ", nrow(scan$regressions))
  write.csv(scan$regressions, file.path(data_dir, "meta_regression.csv"),
            row.names = FALSE, na = "", fileEncoding = "UTF-8")
}

# ---- G3 异质性门槛 ---------------------------------------------------------
gate <- gate_heterogeneity(m, i2_threshold = i2_thr,
                           has_moderator = !is.null(scan$subgroups) || !is.null(scan$regressions))
LOG("[gate-G3] ", gate$message)
if (!gate$pass) {
  writeLines(c(gate$message,
               "",
               "流水线在此停止：请先指定 --group 做亚组分析，或补充调节变量列后重跑。"),
             file.path(data_dir, "gate_blocked.txt"), useBytes = TRUE)
  fail("G3 异质性门槛未通过：", gate$message)
}
gate_lines <- gate$message

# ---- 诊断 ------------------------------------------------------------------
pb <- publication_bias(m)
LOG("[bias] ", pb$note)
l1o <- sensitivity_leave1out(m, study_ids = es[[study_label]])
flag <- flag_influential(m, study_ids = es[[study_label]])
robust <- robustness_drop_flagged(m, es, flag)
LOG("[robust]", robust$note)
diag_lines <- diagnose_report(pb, l1o, flag, robust, m = m)
for (l in diag_lines) LOG("[diag] ", l)
writeLines(diag_lines, file.path(data_dir, "diagnostics.txt"), useBytes = TRUE)
if (!is.null(l1o)) write.csv(l1o, file.path(data_dir, "leave1out.csv"),
                             row.names = FALSE, na = "", fileEncoding = "UTF-8")
if (!is.null(flag)) write.csv(flag, file.path(data_dir, "influence_flags.csv"),
                              row.names = FALSE, na = "", fileEncoding = "UTF-8")

# ---- 汇总表 ----------------------------------------------------------------
overall_row <- rma_row(m, label = "Overall (REML)")
write.csv(overall_row, file.path(data_dir, "overall_effect.csv"),
          row.names = FALSE, na = "", fileEncoding = "UTF-8")
eff_out <- es[, c(study_label, label_col, "yi", "vi",
                  intersect(c("moderator_om_type", "moderator_input_strategy"),
                            names(es))), drop = FALSE]
names(eff_out)[1:4] <- c("study_id", "citation", "yi", "vi")
write.csv(eff_out, file.path(data_dir, "effects_long.csv"),
          row.names = FALSE, na = "", fileEncoding = "UTF-8")

# ---- G6 出图 ---------------------------------------------------------------
figs <- list()
figs$forest <- file.path(fig_dir, "forest_plot.png")
forest_plot(es, m, group_col = group_col, out_png = figs$forest,
            label_col = label_col,
            title = sprintf("Effects of organic matter inputs on %s",
                            unique(es$outcome)[1]))
figs$funnel <- file.path(fig_dir, "funnel_plot.png")
funnel_plot(m, figs$funnel,
            title = sprintf("Funnel plot — %s", unique(es$outcome)[1]))
figs$baujat <- file.path(fig_dir, "baujat_plot.png")
bj <- influence_baujat(m, study_ids = es[[study_label]])
if (!is.null(bj)) {
  write.csv(bj, file.path(data_dir, "baujat_data.csv"),
            row.names = FALSE, na = "", fileEncoding = "UTF-8")
  baujat_plot(bj, figs$baujat)
}

if (!is.null(scan$subgroups)) {
  for (md in unique(scan$subgroups$moderator)) {
    sub <- scan$subgroups[scan$subgroups$moderator == md, ]
    gp <- file.path(fig_dir, sprintf("subgroup_forest_%s.png", md))
    subgroup_forest(sub, gp, moderator_label = md,
                    title = sprintf("Subgroup pooled effects by %s", md))
    figs[[paste0("subgroup_", md)]] <- gp
  }
}

# 回归气泡图：优先 --mod-for-plot，否则取第一个 R2 最高的连续调节变量
if (is.null(mod_reg) && !is.null(scan$regressions)) {
  tab <- scan$regressions
  tab <- tab[!is.na(tab$R2), ]
  if (nrow(tab)) {
    tab <- tab[order(-tab$R2), ]
    mod_reg <- paste0("moderator_", tab$moderator[1])
  }
}
if (!is.null(mod_reg) && mod_reg %in% names(es)) {
  vv <- es[[mod_reg]]
  keep <- !is.na(vv) & is.finite(as.numeric(vv))
  if (sum(keep) >= 4 && length(unique(as.numeric(vv[keep]))) >= 3) {
    d2 <- es[keep, , drop = FALSE]
    mreg <- try(rma(yi = yi, vi = vi, mods = ~ as.numeric(d2[[mod_reg]]),
                    data = d2, method = "REML"), silent = TRUE)
    if (!inherits(mreg, "try-error")) {
      gp <- file.path(fig_dir, sprintf("metareg_%s.png", short_mod(mod_reg)))
      regression_plot(es, mod_reg, mreg, gp, xlab = short_mod(mod_reg),
                      title = sprintf("Meta-regression on %s", short_mod(mod_reg)))
      figs[[paste0("metareg_", short_mod(mod_reg))]] <- gp
      LOG("[plot] meta 回归图: ", basename(gp))
    }
  }
}
for (nm in names(figs)) if (file.exists(figs[[nm]]))
  LOG("[plot] ", nm, " → ", basename(figs[[nm]]))

# ---- 报告 ------------------------------------------------------------------
if (file.exists(file.path(script_dir, "render_report.R"))) {
  source(file.path(script_dir, "render_report.R"), encoding = "UTF-8")
  ctx <- list(input_csv = normalizePath(input_csv),
              outdir = outdir, es = es, m = m, overall = overall_row,
              subgroups = scan$subgroups, regressions = scan$regressions,
              mod_notes = scan$notes, pb = pb, l1o = l1o, flag = flag,
              robust = robust, diag_lines = diag_lines, env_lines = env$lines,
              gate = gate, figs = figs, measure = measure,
              i2_thr = i2_thr, min_k = min_k, group_col = group_col,
              label_col = label_col, valid_lines = v$report)
  ok_report <- tryCatch({ render_report(ctx); TRUE },
                        error = function(e) { LOG("报告生成失败: ", conditionMessage(e), level = "ERROR"); FALSE })
  if (ok_report) LOG("[report] report.md 与 summary.txt 已生成")
}

# ---- 参数快照与复跑脚本 ----------------------------------------------------
param_txt <- c(
  "# agri-gas-meta-analysis 运行参数快照",
  sprintf("timestamp        = %s", format(Sys.time(), "%Y-%m-%d %H:%M:%S")),
  sprintf("R_version        = %s", R.version.string),
  sprintf("input_csv        = %s", normalizePath(input_csv)),
  sprintf("outdir           = %s", normalizePath(outdir, mustWork = FALSE)),
  sprintf("measure          = %s", measure),
  sprintf("outcome_filter   = %s", paste(outcome_flt %||% "ALL", collapse = ",")),
  sprintf("i2_threshold     = %s", i2_thr),
  sprintf("min_k            = %s", min_k),
  sprintf("group            = %s", group_col %||% ""),
  sprintf("label_col        = %s", label_col),
  sprintf("study_label      = %s", study_label),
  sprintf("tau2_estimator   = REML"),
  sprintf("k_used           = %d", nrow(es)),
  sprintf("n_records_input  = %d", nrow(raw)),
  "",
  "## 包版本",
  paste0("", names(REQUIRED_PKGS), " = ",
         vapply(names(REQUIRED_PKGS),
                function(p) if (requireNamespace(p, quietly = TRUE))
                  as.character(utils::packageVersion(p)) else "MISSING", character(1)))
)
writeLines(param_txt, file.path(outdir, "run_parameters.txt"), useBytes = TRUE)

rerun <- c(
  "#!/usr/bin/env bash",
  "# 由 run_pipeline.R 自动生成，用于逐字复现本次分析",
  "set -euo pipefail",
  sprintf('Rscript "$(dirname "$0")/run_pipeline.R" \\'),
  sprintf('  --input "%s" \\', normalizePath(input_csv)),
  sprintf('  --outdir "%s" \\', normalizePath(outdir, mustWork = FALSE)),
  sprintf('  --measure %s \\', measure),
  sprintf('  --i2-threshold %s \\', i2_thr),
  sprintf('  --min-k %s \\', min_k),
  sprintf('  --label-col %s \\', label_col),
  sprintf('  --study-label %s%s', study_label,
          if (!is.null(group_col)) " \\" else ""),
  if (!is.null(group_col)) sprintf('  --group %s', group_col) else NULL
)
writeLines(rerun, file.path(outdir, "rerun.sh"), useBytes = TRUE)

capture.output(sessionInfo(), file = file.path(outdir, "sessionInfo.txt"))

LOG("================ 完成 ================")
LOG("产物清单:")
all_out <- list.files(outdir, recursive = TRUE)
for (f in all_out) LOG("  - ", f)
cat("\n全部产物已写入: ", normalizePath(outdir, mustWork = FALSE), "\n", sep = "")
