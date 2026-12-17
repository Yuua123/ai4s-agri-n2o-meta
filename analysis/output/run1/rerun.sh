#!/usr/bin/env bash
# 鐢?run_pipeline.R 鑷姩鐢熸垚锛岀敤浜庨€愬瓧澶嶇幇鏈鍒嗘瀽
set -euo pipefail
Rscript "$(dirname "$0")/run_pipeline.R" \
  --input "<PROJECT_ROOT>\data\derived\valkama2024_n2o_input.csv" \
  --outdir "<PROJECT_ROOT>\analysis\output\run1" \
  --measure ROM \
  --i2-threshold 60 \
  --min-k 3 \
  --label-col citation \
  --study-label study_id \
  --group moderator_om_type
