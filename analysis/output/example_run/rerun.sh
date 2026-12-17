#!/usr/bin/env bash
# 由 run_pipeline.R 自动生成，用于逐字复现本次分析
set -euo pipefail
Rscript "$(dirname "$0")/run_pipeline.R" \
  --input "C:\Users\15733\AppData\Roaming\Tencent\Marvis\User\oAN1i2bNuHpFm3mrHvX9JjFANr_o\workspace\conv_22f9f32deeae46369a19fd69c0b0c961\repo\ai4s-agri-n2o-meta\skills\agri-gas-meta-analysis\data\example\example_n2o_input.csv" \
  --outdir "C:\Users\15733\AppData\Roaming\Tencent\Marvis\User\oAN1i2bNuHpFm3mrHvX9JjFANr_o\workspace\conv_22f9f32deeae46369a19fd69c0b0c961\repo\ai4s-agri-n2o-meta\analysis\output\example_run" \
  --measure ROM \
  --i2-threshold 60 \
  --min-k 3 \
  --label-col citation \
  --study-label study_id \
  --group moderator_om_type
