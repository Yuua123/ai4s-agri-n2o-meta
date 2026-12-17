#!/usr/bin/env Rscript
# =============================================================================
# lib_common.R — agri-gas-meta-analysis 共享工具层
#
# 只放无副作用的纯函数与小工具；模型逻辑一律留在各自脚本里。
# =============================================================================

# ---- 依赖声明（只检查，不自动安装）-----------------------------------------
REQUIRED_PKGS <- list(
  metafor = "3.0.0",   # 核心：效应量与随机效应模型
  ggplot2 = "3.3.0",   # 森林图/漏斗图
  readr   = "1.3.0",   # CSV 读写
  dplyr   = "1.0.0"    # 数据整理
)
OPTIONAL_PKGS <- list(patchwork = "1.0.0")  # 图形拼版（缺失时降级为单图输出）

#' 检查 R 与包版本；返回 list(ok, lines)
check_environment <- function() {
  lines <- character(0)
  add <- function(...) lines <<- c(lines, paste0(...))
  ok <- TRUE

  add("== 环境检查 ==")
  add("R 版本: ", R.version.string)
  if (utils::compareVersion(paste(R.version$major, R.version$minor, sep = "."), "4.2.0") < 0) {
    add("[失败] 需要 R >= 4.2.0（UTF-8 原生支持）")
    ok <- FALSE
  } else add("[通过] R >= 4.2.0")

  add("")
  add("-- 必需包 --")
  for (pk in names(REQUIRED_PKGS)) {
    need <- REQUIRED_PKGS[[pk]]
    if (!requireNamespace(pk, quietly = TRUE)) {
      add(sprintf("  [缺失] %-10s 需要 >= %s —— 请手动执行 install.packages(\"%s\")", pk, need, pk))
      ok <- FALSE
    } else {
      v <- as.character(utils::packageVersion(pk))
      if (utils::compareVersion(v, need) < 0) {
        add(sprintf("  [过低] %-10s 当前 %s，需要 >= %s", pk, v, need))
        ok <- FALSE
      } else add(sprintf("  [通过] %-10s %s", pk, v))
    }
  }

  add("")
  add("-- 可选包（缺失仅降级，不阻塞）--")
  for (pk in names(OPTIONAL_PKGS)) {
    if (requireNamespace(pk, quietly = TRUE)) {
      add(sprintf("  [可用] %-10s %s", pk, as.character(utils::packageVersion(pk))))
    } else add(sprintf("  [未安装] %-10s —— 将跳过拼版合并输出", pk))
  }

  add("")
  if (!ok) {
    add("[结论] 环境不满足要求。本 SKILL 不会静默安装任何包，请按上述提示手动安装后重跑。")
  } else add("[结论] 环境满足要求。")
  list(ok = ok, lines = lines)
}

# ---- 数值与格式化 ----------------------------------------------------------
#' lnRR / 对数尺度 → 百分比变化
to_pct <- function(x) (exp(x) - 1) * 100

#' 统一小数位格式化，NA 安全
fmt <- function(x, d = 2) ifelse(is.na(x), "NA", formatC(x, format = "f", digits = d))

#' 生成 "估计值 [下限, 上限]" 字符串
fmt_ci <- function(est, lo, up, d = 2, pct = TRUE) {
  f <- function(v) if (isTRUE(pct)) fmt(to_pct(v), d) else fmt(v, d)
  sprintf("%s [%s, %s]", f(est), f(lo), f(up))
}

# ---- 日志 ------------------------------------------------------------------
.make_logger <- function(path) {
  con <- file(path, open = "wt", encoding = "UTF-8")
  function(..., level = "INFO") {
    msg <- paste0(...)
    line <- sprintf("[%s] %-5s %s", format(Sys.time(), "%Y-%m-%d %H:%M:%S"), level, msg)
    cat(line, "\n", sep = "")
    writeLines(line, con)
    invisible(NULL)
  }
}

# ---- 输入读取 --------------------------------------------------------------
read_input <- function(path) {
  readr::read_csv(path, show_col_types = FALSE, progress = FALSE)
}

#' 识别所有 moderator_ 前缀列
moderator_cols <- function(df) {
  g <- grep("^moderator_", names(df), value = TRUE)
  g[vapply(df[g], function(x) sum(!is.na(x)) > 0, logical(1))]
}

#' moderator_om_type → moderator_type 之类的短名
short_mod <- function(x) sub("^moderator_", "", x)

# ---- 模型结果提取 ----------------------------------------------------------
#' 把 rma 对象压成一行 data.frame，便于统一输出与写 CSV
rma_row <- function(m, label = NA_character_, transform = TRUE) {
  est <- as.numeric(m$b[1])
  lo  <- m$ci.lb[1]
  up  <- m$ci.ub[1]
  r2  <- if (is.null(m$R2)) NA_real_ else as.numeric(m$R2)
  if (transform) {
    data.frame(label = label, k = m$k,
               lnRR = est, lnRR_lo = lo, lnRR_up = up, p = m$pval,
               pct = to_pct(est), pct_lo = to_pct(lo), pct_up = to_pct(up),
               tau2 = m$tau2, I2 = m$I2, QE = m$QE, QEp = m$QEp, R2 = r2,
               stringsAsFactors = FALSE)
  } else {
    data.frame(label = label, k = m$k,
               lnRR = est, lnRR_lo = lo, lnRR_up = up, p = m$pval,
               pct = NA_real_, pct_lo = NA_real_, pct_up = NA_real_,
               tau2 = m$tau2, I2 = m$I2, QE = m$QE, QEp = m$QEp, R2 = r2,
               stringsAsFactors = FALSE)
  }
}

#' 森林图用的行块：总体 + 亚组 + 各研究
#' 返回 data.frame(x, ci.lo, ci.up, label, group, is_summary)
build_forest_rows <- function(m, es, label_col = "citation", study_label_width = 42) {
  mod <- m$data
  yi <- as.numeric(mod$yi)
  vi <- as.numeric(mod$vi)
  labs <- if (label_col %in% names(es)) es[[label_col]] else es$study_id
  labs <- substr(labs, 1, study_label_width)

  rows_study <- data.frame(
    label = labs, x = yi, ci.lo = yi - 1.96 * sqrt(vi), ci.up = yi + 1.96 * sqrt(vi),
    group = "study", k = 1, stringsAsFactors = FALSE
  )
  rows_sum <- data.frame(
    label = "Random-effects summary", x = as.numeric(m$b),
    ci.lo = m$ci.lb, ci.up = m$ci.ub, group = "summary", k = m$k,
    stringsAsFactors = FALSE
  )
  rbind(rows_sum, rows_study)
}
