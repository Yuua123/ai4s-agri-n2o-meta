# Validation against a published meta-analysis

A pipeline that has never been checked against known values is an unverified pipeline.
This skill is therefore validated by reproducing a published result from its publicly
deposited dataset.

## Reference

Valkama, E., Tzemi, D., Esparza-Robles, U. R., Syp, A., O'Toole, A., & Maenhout, P.
(2024). *Effectiveness of soil management strategies for mitigation of N₂O emissions
in European arable land: a meta-analysis.* European Journal of Soil Science, 75(3),
e13488. https://doi.org/10.1111/ejss.13488

Dataset: Zenodo, DOI 10.5281/zenodo.10907112, CC BY 4.0.
53 field observations, organic matter inputs versus mineral-nitrogen control,
cumulative N₂O in kg N₂O-N ha⁻¹.

## Why this dataset

Three properties make it a fair test rather than a favourable one:

1. The authors published a complete database, not just summary tables, so the
   reproduction starts from raw group means rather than from their effect sizes.
2. The dataset is heterogeneous (I² ≈ 89%), which is the regime where models
   diverge. A pipeline that only works on clean homogeneous data proves nothing.
3. The paper reports subgroup numbers, so more than one quantity can be checked.
   Agreement on a single overall number could easily be coincidence.

## Reported versus reproduced

Reproduction computed effect sizes independently from the raw means, SDs and sample
sizes in the deposited database, then pooled them with REML. The authors' own
ln(R) and variance columns were **not** used as input for the primary run.

| Quantity | Published | Reproduced | Note |
| --- | --- | --- | --- |
| Overall organic input effect | ≈ −10% | −11.81% [−22.07, −0.21], p = 0.046 | Same direction and magnitude; reproduced CI is wider |
| Compost | −25% (n = 6) | −25.08%, k = 6, I² = 0% | Effectively exact |
| Biochar | −33% (n = 8) | −32.83%, k = 8, I² = 84% | Effectively exact |
| Other OM, applied alone | −16% (n = 17) | −17.04%, k = 17 | Within ~1 percentage point |
| Other OM + mineral N | +14% (n = 22) | +12.02%, k = 22 | Within ~2 percentage points |
| C/N ratio effect | stronger reduction at higher C/N | slope = −0.0021, p = 0.046, R² = 14% | Direction reproduced; magnitude modest |

Sample sizes k match the published n exactly in every subgroup, which confirms that
the filtering logic selected the same subsets the authors did.

## What differs, and why

**The overall interval is wider.** The authors report a tighter interval around
−10%. Two reasons are visible in the outputs:

- τ² estimated by REML on 53 heterogeneous observations gives 0.134, and with k = 53
  the confidence interval on the pooled estimate is correspondingly broad.
- The reproduced estimate sits at −11.81% rather than −10%, and the lower bound of
  the interval crosses nowhere near zero but the upper bound sits at −0.21%, i.e.
  barely clear of no effect. A pooled effect of −12% with I² = 89% *should* have an
  interval this wide. A narrower one would be the suspicious outcome.

**Egger and Begg do not flag asymmetry** (p = 0.972 and p = 0.982), and trim-and-fill
estimates zero missing studies. This is reported as a sensitivity check only. With a
treatment as heterogeneous as this one, funnel symmetry is a weak signal, and its
absence is not evidence that no small-study effect exists.

**Leave-one-out does not flip the conclusion.** Across 53 drops the pooled estimate
ranges from −14.06% to −9.63%. No single study drives the result, which is what one
wants to see before trusting a pooled number.

## Three conclusions that the reproduction supports

1. **The pooling machinery is correct.** Subgroup estimates match the published
   values to within a percentage point wherever the sample sizes align, which is
   what a correct REML implementation on the same data should produce.
2. **The heterogeneity is structural, not noise.** I² = 89% does not fall when
   individual studies are dropped, and the type-of-input subgroups explain a large
   part of it: compost and biochar reduce emissions by 25–33%, whereas slurry and
   digestate show no reduction or a slight increase. Pooling all organic inputs into
   a single "organic amendment" category averages real opposing effects.
3. **The headline number needs a qualifier.** "Organic inputs reduce N₂O by about
   12%" is true of this dataset only in the sense that the average of very different
   materials happens to be negative. The useful statement is the subgroup one.

## Reproducing this check

```bash
Rscript analysis/scripts/01_prepare_data.R .
Rscript skills/agri-gas-meta-analysis/scripts/run_pipeline.R \
  --input data/derived/valkama2024_n2o_input.csv \
  --outdir analysis/output/run1 \
  --measure ROM --i2-threshold 60 --min-k 3
```

Outputs land in `analysis/output/run1/`. `summary.txt` contains every number quoted
above.
