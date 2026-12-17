---
name: agri-gas-meta-analysis
description: >-
  Reproducible meta-analysis workflow for agricultural greenhouse-gas (N2O / CH4)
  field experiments. Turns a cleaned effect-size table (means, SD, sample sizes,
  or pre-computed effect sizes) into a REML random-effects pooled estimate with
  mandatory heterogeneity gating, subgroup / meta-regression moderator screening,
  publication-bias and leave-one-out diagnostics, publication-quality forest,
  funnel and Baujat figures, and a fully traceable Markdown report.
  Use when the user asks to pool N2O or CH4 emission responses across studies,
  compare organic-amendment or water-management treatments, quantify
  heterogeneity, or produce forest/funnel plots from a meta-analysis dataset.
  Do NOT use for systematic literature search, PDF data extraction, risk-of-bias
  scoring, GRADE / CINeMA certainty grading, or any task where the raw data have
  not yet been extracted and unit-checked.
license: MIT
---

# Agricultural Greenhouse-Gas Meta-Analysis

A statistics-and-reporting skill. It consumes an **already extracted and cleaned**
effect-size table and returns a reproducible pooled estimate plus diagnostics.

Scope boundary, stated plainly: this skill does statistics. It does not decide
which studies belong in the review, does not read PDFs, does not fill in missing
standard deviations by guesswork, and does not assign evidence certainty. Those
remain the researcher's professional judgement.

---

## When to invoke

Invoke when the user says any of the following **and** supplies a data table:

- "pool the N2O / CH4 response across these studies"
- "run a meta-analysis on my organic amendment experiment data"
- "how much do compost and biochar reduce N2O emissions?"
- "check heterogeneity and whether the emission type matters"
- "make a forest plot / funnel plot for this dataset"
- "is my pooled effect robust? run leave-one-out"

## When NOT to invoke

Refuse and explain, do not improvise:

| Request | Why not | What to do instead |
| --- | --- | --- |
| "Search the literature and build the dataset for me" | Literature search is outside this skill's contract | Provide the extracted table; or do the search separately, then return |
| "The SD is missing, just estimate it" | Silent imputation fabricates precision | Report the affected rows; the researcher decides imputation or exclusion |
| "Tell me this is publication-grade evidence" | Certainty grading is not a statistical output | Report statistics; GRADE / CINeMA stays with the researcher |
| "Merge these 3 studies" | k < 3 is not estimable | Report the individual effects, decline the pooling |

---

## Input contract

One CSV or TSV, one row per effect-size observation, UTF-8, first row = header.

**Mode A — raw statistics (preferred).** Provide group means, SDs and sample sizes:

| Column | Required | Type | Note |
| --- | --- | --- | --- |
| `study_id` | yes | text | Unique per row; duplicate IDs abort the run |
| `citation` | yes | text | Short reference used as plot label |
| `outcome` | yes | text | e.g. `cumulative_N2O`; filtered by `--outcome` |
| `treatment_mean` | yes | numeric | Must be > 0 for ratio measures |
| `treatment_sd` | yes | numeric | Must be ≥ 0 |
| `n_treatment` | yes | integer | Must be ≥ 2 |
| `control_mean` | yes | numeric | Must be > 0 for ratio measures |
| `control_sd` | yes | numeric | Must be ≥ 0 |
| `n_control` | yes | integer | Must be ≥ 2 |

**Mode B — pre-computed effects.** Provide `study_id`, `citation`, `outcome`,
`effect_size`, `effect_size_var`, `measure`.

**Moderators (optional, any column prefixed `moderator_`).** The pipeline scans
every `moderator_*` column automatically: ≤ 10 distinct values → subgroup
analysis; otherwise → univariate meta-regression. Typical set:
`moderator_treatment_type`, `moderator_application_rate`, `moderator_soil_texture`,
`moderator_climate_zone`, `moderator_crop`, `moderator_duration_days`,
`moderator_risk_of_bias`.

Encoding discipline: keep units in the column names or a companion legend file.
This skill never guesses units and never rescales silently.

---

## Workflow and mandatory quality gates

Run `scripts/run_pipeline.R`. It enforces five gates in order and **stops** on a
fatal gate rather than producing a report with a hole in it.

```
G0 environment → G1 validation → G2 effect size → G3 heterogeneity gate
   → G4 moderators → G5 diagnostics → G6 figures → report
```

### G0 — Environment check
Requires R ≥ 4.2 and `metafor` ≥ 3.0, `ggplot2` ≥ 3.3, `readr` ≥ 1.3, `dplyr` ≥ 1.0.
`patchwork` is optional. **Never install packages silently.** On a missing package,
print the exact install command and stop.

### G1 — Input validation
Checks required columns, missing values, plausible ranges, duplicate `study_id`,
and subgroup sizes. Reports row numbers and column names for every problem.
**Never impute, never drop, never re-scale.** A failing row is reported, not repaired.

### G2 — Effect-size computation
Default `ROM` (log response ratio), the right choice for emission fluxes that span
orders of magnitude. Also supports `MD`, `SMD`, `ZCOR`, `OR`. For Mode A the variance
is derived via the delta method from SDs and sample sizes. Records whose statistics
are incomplete are excluded **and listed by ID** — silence is not allowed here.

### G3 — Heterogeneity gate (the one people skip)
If `I² > threshold` (default 60%) the pipeline **refuses to present the pooled
estimate as a standalone result** unless moderator analyses were actually run.
The report states the I² and the τ², and flags any subgroup interpretation as
observational, not causal.

### G4 — Moderator screening
Discrete moderators: per-group REML pooling with a mixed-effects test of subgroup
differences (QM) and a between-group R². Groups with k < `--min-k` are reported as
"insufficient" rather than pooled. Continuous moderators: univariate meta-regression
with slope, SE, p and R².

### G5 — Bias and robustness diagnostics
- k ≥ 10: Egger regression, Begg rank test, trim-and-fill.
- k < 10: the report says **explicitly** that publication bias cannot be assessed.
  It does not report a p-value that would be read as a clean bill of health.
- Leave-one-out: range of pooled estimates, count of sign reversals.
- Influence: outlier and high-leverage studies are **flagged, never removed**.
  Whether to drop a study is a scientific decision, not a computational one.

### G6 — Figures
Forest (with subgroup facets), funnel (with pseudo-CI region), Baujat, subgroup
forest panels, meta-regression bubble plot. Fixed dpi, fixed theme, deterministic
output — rerunning on the same input reproduces byte-comparable figures.

---

## Outputs

| File | Content |
| --- | --- |
| `report.md` | Full report: conclusion, methods, validation, pooled effect, heterogeneity, subgroups, regression, bias, robustness, limitations |
| `summary.txt` | Compact machine-readable digest for quick re-reading |
| `analysis.log` | Timestamped log of every gate decision |
| `run_parameters.txt` | Parameter snapshot |
| `rerun.sh` | One-command reproduction |
| `environment.txt` | Environment check output |
| `sessionInfo.txt` | R and package versions |
| `data/validation.txt` | G1 report |
| `data/overall_effect.csv` | Pooled estimate |
| `data/effects_long.csv` | Per-study effects |
| `data/subgroups.csv`, `data/meta_regression.csv` | Moderator results |
| `data/diagnostics.txt`, `data/leave1out.csv`, `data/influence_flags.csv`, `data/baujat_data.csv` | Diagnostics |
| `figures/*.png` | All figures |

---

## Reporting rules the agent must follow

1. **Lead with k and the effect, not with the p-value.** State the number of
   observations before the significance.
2. **Never quote a pooled estimate without its I²** when I² > 60%.
3. **Say "cannot be assessed" when k < 10.** Do not report a non-significant
   Egger p-value as evidence of no bias.
4. **Subgroup contrasts are observational.** A significant QM means the groups
   differ; it does not mean the moderator caused the difference.
5. **Translate the log ratio into a percentage change** and say what the sign means
   in the physical sense (reduction vs increase of emissions).
6. **Distinguish "flagged" from "removed".** The pipeline never removes.
7. **No verdict language.** "These practices reduce N2O by 12%" is a description of
   a dataset. "Compost should be adopted" is a policy claim and is out of scope.

---

## Failure protocol

| Situation | Action |
| --- | --- |
| Missing required column | Stop. Name the column. Do not continue. |
| Duplicate `study_id` | Stop. List the duplicated IDs. |
| Non-positive mean with a ratio measure | Stop. Name the rows. |
| k < 3 after filtering | Stop. Report the individual effects instead. |
| `I² > threshold` and no moderator supplied | Continue, but the report must decline to give a single-number conclusion |
| Model fails to converge | Log it, report the failure, do not substitute a fixed-effect model silently |
| R or package missing | Print the install command, stop. Never install. |

Everything that goes wrong lands in `analysis.log` with a timestamp and the gate
that raised it. A run that produces no log is a run that did not happen.

---

## Reference datasets

`data/example/` contains a worked input table plus the expected key numbers, so the
pipeline can be sanity-checked against published values before it touches new data.
See `references/validation.md` for the reported-versus-reproduced comparison and
`references/methods.md` for the statistical rationale behind each default.
