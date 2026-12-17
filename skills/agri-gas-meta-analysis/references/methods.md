# Statistical methods and default choices

This note records *why* each default exists. Defaults are defensible positions, not
neutral settings, so they are written down where a reviewer can argue with them.

## Effect-size measure: log response ratio (ROM)

Emission fluxes in agronomic trials routinely span two orders of magnitude within a
single dataset — a 0.4 kg N₂O-N ha⁻¹ treatment sits next to a 12 kg N₂O-N ha⁻¹
treatment. Raw mean differences (`MD`) are then dominated by the studies with the
largest absolute fluxes, and the pooled estimate becomes a statement about the
biggest field site rather than about the treatment.

The log response ratio

```
lnRR = ln(mean_treatment / mean_control)
```

is scale-free, which is what makes it appropriate here. Its variance follows from
the delta method:

```
var(lnRR) = SD_t² / (n_t · mean_t²) + SD_c² / (n_c · mean_c²)
```

Back-transformation to a percentage change is `(exp(lnRR) − 1) × 100`. This is the
number reported in the results tables, because "−11.8%" is readable where "−0.1257
log units" is not. The log-scale value is retained alongside it so the report can be
audited without re-running the model.

`SMD` (Hedges' g) is offered for outcomes measured on genuinely incomparable scales.
`MD` is offered for outcomes already on a common physical unit. Neither is a default,
because a silent switch between measures changes the question being answered.

## Model: random effects with REML

Field experiments do not share one true effect. Soil, climate, crop rotation and
measurement protocol all shift the response, so a fixed-effect model would treat
that real variation as sampling error and produce confidence intervals that are far
too narrow.

τ² is estimated by restricted maximum likelihood (REML) rather than DerSimonian–Laird.
DL is known to underestimate τ² when k is small or heterogeneity is large, and it is
exactly in that regime that the confidence interval matters most. REML trades a little
computational cost for an estimate that does not systematically understate uncertainty
at k ≈ 10–30, which is the range most agronomic meta-analyses occupy.

Heterogeneity is reported as τ² (absolute, on the log scale) and I² (proportional).
Both, because I² alone hides the magnitude: I² = 90% on a dataset with τ² = 0.01 is
a very different situation from I² = 90% with τ² = 0.5.

## Heterogeneity gate (G3)

A pooled estimate accompanied by I² = 90% is not a finding, it is an average of
things that disagree. The gate therefore requires that, above the threshold, moderator
analyses have actually been run before a single-number conclusion is presented.

The gate does **not** forbid reporting the pooled value. It forbids reporting it
*alone*. The distinction matters: hiding the pooled estimate would also hide the
fact that the literature disagrees.

## Subgroup versus meta-regression

A moderator with few distinct values (≤ 10 by default) is treated as categorical and
analysed by subgroup pooling with a mixed-effects test of subgroup differences (QM).
Treating a 4-level soil-texture factor as a continuous predictor would impose a
spurious ordering on nominal categories.

A moderator with many distinct values is treated as continuous and analysed by
univariate meta-regression. The reported R² is the proportion of between-study
variance explained, computed on the log scale.

Univariate, not multivariable, by default. With k in the tens, a multivariable model
with four moderators has almost no residual degrees of freedom, and collinearity
between application rate, total N supply and C/N ratio is the rule rather than the
exception in this literature. The report states this limitation explicitly.

Groups with k < 3 are labelled "insufficient" and not pooled. A two-study subgroup
estimate is a restatement of the two studies, dressed as a synthesis.

## Publication bias

Assessed only at k ≥ 10. Below that, the tests have almost no power, and a
non-significant Egger p-value would be reported as reassurance that the test cannot
actually provide. The report says "cannot be assessed" instead.

Three tests are run because they fail in different ways: Egger's regression is
sensitive to the number of studies, Begg's rank test is robust but low-powered, and
trim-and-fill estimates how many studies a symmetric funnel would require. Divergence
between them is itself informative and is reported rather than resolved by picking a
favourite.

Note a structural point specific to this literature: small agronomic trials with
non-significant results are less likely to be written up, and the funnel asymmetry
that produces is indistinguishable from a genuine size–effect relationship. The
diagnostics are reported as a sensitivity check, not as a correction.

## Influence and leave-one-out

Leave-one-out is a stability check, not a trimming procedure. The pipeline reports the
range of pooled estimates obtained by dropping each study in turn, and counts how many
drops would flip the sign of the effect.

Outlier and high-leverage studies are flagged using studentized residuals and Cook's
D, and then left in the model. Removing a study because it is inconvenient is a
scientific decision that requires a documented reason — a statistical criterion alone
is not one. The report lists the flagged studies so the researcher can inspect them.

## Reproducibility

Every run writes a parameter snapshot, an environment record and a `rerun.sh`. The
figures use a fixed theme, fixed dimensions and fixed resolution. The intent is that
a reviewer with the same input file obtains the same numbers, and that any difference
can be traced to a version change rather than to an undocumented click.
