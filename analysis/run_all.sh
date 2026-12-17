#!/usr/bin/env bash
# =============================================================================
# run_all.sh — one-command reproduction of the whole project
#
# Usage:
#   bash analysis/run_all.sh                # run from the repository root
#   RSCRIPT=/path/to/Rscript bash analysis/run_all.sh
#
# Two stages:
#   1. 01_prepare_data.R  : raw Zenodo workbook -> SKILL input contract CSV
#   2. run_pipeline.R     : SKILL G0..G6 -> report, tables, figures
# =============================================================================
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

if [[ -z "${RSCRIPT:-}" ]]; then
  if command -v Rscript >/dev/null 2>&1; then
    RSCRIPT="Rscript"
  else
    echo "ERROR: Rscript not found on PATH. Set RSCRIPT=/path/to/Rscript." >&2
    exit 1
  fi
fi

echo "== R =="
"$RSCRIPT" --version | head -n 1

OUTDIR="${ROOT}/analysis/output/run1"
INPUT="${ROOT}/data/derived/valkama2024_n2o_input.csv"

echo
echo "== Stage 1/2: prepare data from the raw workbook =="
"$RSCRIPT" analysis/scripts/01_prepare_data.R "$ROOT"

echo
echo "== Stage 2/2: run the meta-analysis pipeline =="
"$RSCRIPT" skills/agri-gas-meta-analysis/scripts/run_pipeline.R \
  --input "$INPUT" \
  --outdir "$OUTDIR" \
  --measure ROM \
  --i2-threshold 60 \
  --min-k 3 \
  --group moderator_om_type \
  --label-col citation \
  --study-label study_id

echo
echo "== Done. Key outputs =="
echo "  report   : $OUTDIR/report.md"
echo "  summary  : $OUTDIR/summary.txt"
echo "  figures  : $OUTDIR/figures/"
echo "  log      : $OUTDIR/analysis.log"
