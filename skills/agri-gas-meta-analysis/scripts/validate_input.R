#!/usr/bin/env Rscript
# =============================================================================
# validate_input.R — 输入契约校验（SKILL 质量关卡 G1）
#
# 职责：只检查，不修补。任何校验失败都应中止流程并把问题原样抛给使用者。
# 绝不静默填补缺失值、绝不猜测单位、绝不删除"看起来异常"的记录。
# =============================================================================

suppressPackageStartupMessages({ library(readr) })

`%||%` <- function(a, b) if (is.null(a) || length(a) == 0 || is.na(a)) b else a

REQUIRED_STATS <- c("study_id", "citation", "outcome",
                    "treatment_mean", "treatment_sd", "n_treatment",
                    "control_mean", "control_sd", "n_control")
REQUIRED_PRECOMP <- c("study_id", "citation", "outcome",
                      "effect_size", "effect_size_var", "measure")

#' 校验输入数据框，返回 list(ok, mode, report, data)
validate_input <- function(df, outcome_filter = NULL, min_k = 3) {
  lines <- character(0)
  add <- function(...) lines <<- c(lines, paste0(...))

  add("== 输入契约校验 ==")
  add("读入记录数: ", nrow(df), "；列数: ", ncol(df))
  add("")

  if (!is.null(outcome_filter) && "outcome" %in% names(df)) {
    before <- nrow(df)
    df <- df[df$outcome %in% outcome_filter, , drop = FALSE]
    add("[筛选] outcome ∈ {", paste(outcome_filter, collapse = ", "), "}：",
        before, " → ", nrow(df), " 条")
  }

  has_stats <- all(REQUIRED_STATS %in% names(df))
  has_prec  <- all(REQUIRED_PRECOMP %in% names(df))

  if (has_stats) {
    mode <- "raw_statistics"
    add("[模式] raw_statistics —— 由均值/标准差/重复数计算效应量")
  } else if (has_prec) {
    mode <- "precomputed_effect"
    add("[模式] precomputed_effect —— 直接使用已给出的效应量与方差")
  } else {
    add("[致命] 必需列缺失。")
    add("  模式 A (raw_statistics) 需要: ", paste(REQUIRED_STATS, collapse = ", "))
    add("  模式 B (precomputed_effect) 需要: ", paste(REQUIRED_PRECOMP, collapse = ", "))
    miss_a <- setdiff(REQUIRED_STATS, names(df))
    miss_b <- setdiff(REQUIRED_PRECOMP, names(df))
    add("  当前缺少 (A): ", paste(miss_a, collapse = ", "))
    add("  当前缺少 (B): ", paste(miss_b, collapse = ", "))
    return(list(ok = FALSE, mode = NA, report = lines, data = df))
  }

  # ---- 逐字段缺失检查 -------------------------------------------------------
  cols <- if (mode == "raw_statistics") REQUIRED_STATS else REQUIRED_PRECOMP
  add("")
  add("-- 字段完整性 --")
  any_missing <- FALSE
  for (cc in cols) {
    v <- df[[cc]]
    nmiss <- sum(is.na(v) | (is.character(v) & !nzchar(trimws(v))))
    if (nmiss > 0) {
      any_missing <- TRUE
      rows <- which(is.na(v) | (is.character(v) & !nzchar(trimws(v))))
      add(sprintf("  [缺失] %-16s 缺 %d 条 → study_id: %s", cc, nmiss,
                  paste(utils::head(df$study_id[rows], 10), collapse = ", ")))
    } else {
      add(sprintf("  [完整] %-16s", cc))
    }
  }
  if (any_missing) {
    add("")
    add("[致命] 必填字段存在缺失。本 SKILL 不会替你填补——请回到数据提取环节补齐后重跑。")
    return(list(ok = FALSE, mode = mode, report = lines, data = df))
  }

  # ---- 数值合理性 -----------------------------------------------------------
  add("")
  add("-- 数值合理性 --")
  fatal <- FALSE
  if (mode == "raw_statistics") {
    for (mm in c("treatment_mean", "control_mean")) {
      bad <- which(!is.finite(df[[mm]]) | df[[mm]] <= 0)
      if (length(bad)) {
        fatal <- TRUE
        add(sprintf("  [致命] %s 存在非正或非有限值 → %s", mm,
                    paste(df$study_id[bad], collapse = ", ")))
      } else add(sprintf("  [通过] %s 全部为正有限值", mm))
    }
    for (ss in c("treatment_sd", "control_sd")) {
      bad <- which(!is.finite(df[[ss]]) | df[[ss]] < 0)
      if (length(bad)) {
        fatal <- TRUE
        add(sprintf("  [致命] %s 存在负值或非有限值 → %s", ss,
                    paste(df$study_id[bad], collapse = ", ")))
      } else add(sprintf("  [通过] %s 全部为非负有限值", ss))
    }
    zero_sd <- which(df$treatment_sd == 0 | df$control_sd == 0)
    if (length(zero_sd)) {
      add(sprintf("  [警告] 存在标准差为 0 的记录 → %s（方差将为 0，权重趋向无穷，",
                  paste(df$study_id[zero_sd], collapse = ", ")))
      add("         建议核查原始数据或改用 precomputed_effect 模式并显式指定方差。")
    }
    for (nn in c("n_treatment", "n_control")) {
      bad <- which(!is.finite(df[[nn]]) | df[[nn]] < 2)
      if (length(bad)) {
        fatal <- TRUE
        add(sprintf("  [致命] %s 存在 <2 或非数值 → %s", nn,
                    paste(df$study_id[bad], collapse = ", ")))
      } else add(sprintf("  [通过] %s 全部 ≥ 2", nn))
    }
  } else {
    bad <- which(!is.finite(df$effect_size))
    if (length(bad)) { fatal <- TRUE; add("  [致命] effect_size 存在非有限值") }
    badv <- which(!is.finite(df$effect_size_var) | df$effect_size_var <= 0)
    if (length(badv)) {
      fatal <- TRUE
      add(sprintf("  [致命] effect_size_var 存在非正或非有限值 → %s",
                  paste(df$study_id[badv], collapse = ", ")))
    }
    if (!fatal) add("  [通过] effect_size / effect_size_var 均为有效数值")
  }

  # ---- 重复与样本量 ---------------------------------------------------------
  add("")
  add("-- 结构与样本量 --")
  dup <- df$study_id[duplicated(df$study_id)]
  if (length(dup)) {
    add(sprintf("  [提示] study_id 重复 %d 个：%s", length(dup),
                paste(unique(dup), collapse = ", ")))
    add("         同一研究的多条观测（如多年/多处理）在随机效应模型下可接受；")
    add("         若需按研究做聚类稳健方差，请显式启用 cluster 参数。")
  } else add("  [通过] study_id 无重复")

  if ("moderator_om_type" %in% names(df)) {
    tab <- sort(table(df$moderator_om_type), decreasing = TRUE)
    add("  亚组规模 (moderator_om_type):")
    for (i in seq_along(tab)) add(sprintf("    %-22s %d", names(tab)[i], tab[i]))
    small <- names(tab)[tab < min_k]
    if (length(small)) {
      add(sprintf("  [警告] 以下亚组 k < %d，将不单独报告合并效应：%s",
                  min_k, paste(small, collapse = ", ")))
    }
  }

  add("")
  if (fatal) {
    add("[结论] 校验失败：存在致命问题，流程中止。")
    return(list(ok = FALSE, mode = mode, report = lines, data = df))
  }
  add("[结论] 校验通过。可进入效应量计算。")
  list(ok = TRUE, mode = mode, report = lines, data = df)
}

#' 命令行入口
main <- function(input_csv, out_txt = NULL, outcome_filter = NULL, min_k = 3) {
  if (!file.exists(input_csv)) stop("输入文件不存在: ", input_csv)
  df <- readr::read_csv(input_csv, show_col_types = FALSE, progress = FALSE)
  res <- validate_input(df, outcome_filter = outcome_filter, min_k = min_k)
  txt <- paste(res$report, collapse = "\n")
  cat(txt, "\n")
  if (!is.null(out_txt)) writeLines(txt, out_txt, useBytes = TRUE)
  invisible(res)
}

if (sys.nframe() == 0L) {
  a <- commandArgs(trailingOnly = TRUE)
  main(input_csv = a[1],
       out_txt     = if (length(a) >= 2 && nzchar(a[2])) a[2] else NULL,
       outcome_filter = if (length(a) >= 3 && nzchar(a[3])) strsplit(a[3], ",")[[1]] else NULL,
       min_k = if (length(a) >= 4) as.integer(a[4]) else 3)
}
