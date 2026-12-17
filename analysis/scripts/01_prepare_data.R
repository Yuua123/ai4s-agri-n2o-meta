#!/usr/bin/env Rscript
# =============================================================================
# 01_prepare_data.R
# 将 Valkama et al. (2024) 公开数据库转换为本项目 SKILL 的输入契约格式。
#
# 数据来源：Valkama, E., Tzemi, D., Esparza-Robles, U. R., Syp, A., O'Toole, A.,
#           & Maenhout, P. (2024). Database to: Effectiveness of soil management
#           strategies for mitigation of N2O emissions in European arable land:
#           A meta-analysis [Data set]. Zenodo.
#           https://doi.org/10.5281/zenodo.10907112   (CC BY 4.0)
#
# 本脚本只做「字段搬运与类型规范化」，不修改任何数值，不做任何推断性填补。
# 每一条记录的字段来源在 provenance 列中登记为 DIRECT。
# =============================================================================

suppressPackageStartupMessages({ library(readxl) })

args <- commandArgs(trailingOnly = TRUE)
root <- if (length(args) >= 1) args[1] else "."
raw_xlsx <- file.path(root, "data", "raw", "Valkama2024_database.xlsx")
out_dir  <- file.path(root, "data", "derived")
dir.create(out_dir, showWarnings = FALSE, recursive = TRUE)

stopifnot(file.exists(raw_xlsx))

sheet <- suppressMessages(read_excel(raw_xlsx, sheet = "Database",
                                     col_names = FALSE, col_types = "text"))
hdr  <- as.character(unlist(sheet[2, ], use.names = FALSE))
body <- sheet[4:nrow(sheet), ]
names(body) <- make.unique(hdr)

# ---- 数值清洗：去空格、逗号小数、把 n.a./NA 视作缺失 -----------------------
num <- function(x) {
  x <- trimws(as.character(x))
  x[x == ""] <- NA
  x[tolower(x) %in% c("na", "n.a.", "n.a", "n/a", "-")] <- NA
  suppressWarnings(as.numeric(gsub(",", ".", x)))
}
chr <- function(x) {
  x <- trimws(as.character(x))
  x[x == ""] <- NA
  x[tolower(x) %in% c("na", "n.a.", "n.a", "n/a")] <- NA
  x
}

g <- function(nm) body[[nm]]

# ---- study_id：原始 ID 列有 8 条为空，退回行序编号以保证唯一且可追溯 -------
idx    <- seq_len(nrow(body))
id_raw <- as.integer(num(g("ID")))
sid    <- ifelse(is.na(id_raw), sprintf("R%03d", idx), sprintf("S%02d", id_raw))
stopifnot(!anyDuplicated(sid))
cat("[INFO] study_id: 沿用原始 ID", sum(!is.na(id_raw)), "条；行序补号",
    sum(is.na(id_raw)), "条\n")

# ---- 构建 SKILL 输入契约 ----------------------------------------------------
study <- data.frame(
  study_id = sid,
  citation = paste0(chr(g("Authors")), " (", as.integer(num(g("Year"))), ") ",
                    chr(g("Journal"))),
  outcome  = "cumulative_N2O",
  # 原始统计量（模式 A）
  treatment_mean = num(g("MEAN TREAT")),
  treatment_sd   = num(g("SD TREAT")),
  n_treatment    = num(g("Sample size")),
  control_mean   = num(g("MEAN CTRL")),
  control_sd     = num(g("SD CTRL")),
  n_control      = num(g("Sample size")),
  # 调节变量
  moderator_om_type        = chr(g("Type OM input")),
  source_om_group_code     = num(g("OM group")),
  moderator_om_group       = ifelse(chr(g("Type OM input")) %in% c("Biochar", "Compost"),
                                    "Biochar & Compost", "Other organic inputs"),
  moderator_om_cn          = num(g("OM C/N ratio")),
  moderator_input_strategy = chr(g("OM input strategy")),
  moderator_amount_om      = num(g("Amount OM")),
  moderator_amount_n       = num(g("Amount N")),
  moderator_soil_texture   = chr(g("Soil texture")),
  moderator_soil_ph        = num(g("Soil pH")),
  moderator_soil_oc        = num(g("Soil organic carbon")),
  moderator_climate_zone   = chr(g("Köppen climate zone")),
  moderator_country        = chr(g("Country")),
  moderator_crop           = chr(g("Crop in year of N2O measurement")),
  moderator_cropping       = chr(g("Cropping sytem")),
  moderator_duration_days  = num(g("Duration of N2O measurement")),
  moderator_total_n_treat  = num(g("Total N supply TREAT")),
  # 溯源
  provenance        = "DIRECT",
  provenance_detail = paste0("Valkama2024_zenodo10907112; source=",
                             ifelse(is.na(chr(g("Data location"))), "unstated",
                                    chr(g("Data location"))),
                             "; sd_derivation=",
                             ifelse(is.na(chr(g("Method to obtain SD"))), "reported",
                                    chr(g("Method to obtain SD")))),
  stringsAsFactors = FALSE
)

# ---- 完整性门槛：契约必填字段 ----------------------------------------------
required <- c("study_id", "citation", "outcome",
              "treatment_mean", "treatment_sd", "n_treatment",
              "control_mean", "control_sd", "n_control")
missing_cells <- sum(is.na(study[, required]))
if (missing_cells > 0) {
  cat("[WARN] 必填字段存在缺失单元格数 =", missing_cells, "\n")
} else {
  cat("[OK] 必填字段完整：", nrow(study), "条记录 ×", length(required), "个必填字段\n")
}

# 非正数与非有限值检查（meta 分析要求均值为正）
bad <- which(!is.finite(study$treatment_mean) | study$treatment_mean <= 0 |
             !is.finite(study$control_mean)   | study$control_mean   <= 0)
if (length(bad) > 0) {
  cat("[WARN] 均值非正或非有限的记录：", paste(study$study_id[bad], collapse = ", "), "\n")
}

write.csv(study, file.path(out_dir, "valkama2024_n2o_input.csv"),
          row.names = FALSE, na = "", fileEncoding = "UTF-8")

# ---- 作者已算好的效应量（仅用于复现审计，不进入分析主流程）------------------
audit <- data.frame(
  study_id  = study$study_id,
  lnRR_author = num(g("Log response ratio, Ln(R)")),
  var_author  = num(g("Variation (Ln(R))")),
  wt_author   = num(g("Random-effects Weight")),
  ci_lo_author = num(g("95% CI LOW")),
  ci_up_author = num(g("95% CI UP")),
  pct_author   = num(g("Mean")),
  stringsAsFactors = FALSE
)
write.csv(audit, file.path(out_dir, "valkama2024_n2o_author_effects.csv"),
          row.names = FALSE, na = "", fileEncoding = "UTF-8")

cat("[OK] 已写出:\n",
    "  ", file.path(out_dir, "valkama2024_n2o_input.csv"), "\n",
    "  ", file.path(out_dir, "valkama2024_n2o_author_effects.csv"), "\n", sep = "")
cat("记录数 =", nrow(study), "\n")
