# Notes on Callaway, Goodman-Bacon, and Sant'Anna (current version)

Paper: Brantly Callaway, Andrew Goodman-Bacon, and Pedro H. C. Sant'Anna, "Difference-in-Differences with a Continuous Treatment." The current manuscript is [CGBS v4, dated December 31, 2025](https://psantanna.com/files/CGBS_v4.pdf), conditionally accepted at the *American Economic Review* subject to replication checks. This note supersedes the terminology taken from the January 2024 draft.

Official implementation: [`contdid`](https://cran.r-project.org/package=contdid) 0.1.0 for R; see the authors' [package site](https://bcallaway11.github.io/contdid/) and [`cont_did()` reference](https://bcallaway11.github.io/contdid/reference/cont_did.html).

## 1. Estimands in CGBS v4

In the two-period setup, no unit is treated in period 1, some units receive a positive dose `D` in period 2, and `Delta Y = Y_2 - Y_1`. The paper distinguishes effects of a dose relative to no treatment from effects of a marginal increase in dose.

For any actual dose group `d'`,

```text
ATT(d | d') = E[Y_2(d) - Y_2(0) | D = d'].
```

The two level-effect objects most relevant here are:

- `ATT(d|d)`: the effect of moving from zero to dose `d` for municipalities that actually received dose `d`. This is local to dose group `d`.
- `ATT(d) = E[Y_2(d) - Y_2(0) | D > 0]`: the effect of assigning dose `d` to the entire treated population, not only to municipalities observed at `d`.

For a continuous dose, the corresponding average causal responses on the treated are

```text
ACRT(d | d') = partial ATT(l | d') / partial l, evaluated at l = d,
ACRT(d)      = partial ATT(d) / partial d.
```

Natural summaries use the observed dose distribution among treated units:

```text
ATT^loc  = E[ATT(D | D) | D > 0]
ATT^glob = E[ATT(D)     | D > 0]

ACRT^loc  = E[ACRT(D | D) | D > 0]
ACRT^glob = E[ACRT(D)     | D > 0].
```

The January 2024 draft used `ATT_o`, `ATE(d)`, `ATE_o`, and `ACR(d)` for related but not identical objects. In particular, its `ATE` objects averaged over a different population. Results and code in this project should use the v4 `ATT(d|d)` versus `ATT(d)` distinction and should not mix the two versions' notation.

## 2. Parallel trends determines the causal interpretation

### Standard parallel trends (PT)

CGBS's standard assumption restricts untreated potential outcomes:

```text
E[Y_2(0) - Y_1(0) | D = d]
  = E[Y_2(0) - Y_1(0) | D = 0]  for every positive d.
```

Together with random sampling, consistency, no anticipation, a mass of untreated observations, and common support/smoothness, PT identifies

```text
ATT(d | d) = E[Delta Y | D = d] - E[Delta Y | D = 0]
```

and its dose-distribution-weighted summary

```text
ATT^loc = E[Delta Y | D > 0] - E[Delta Y | D = 0].
```

PT does **not** identify a marginal causal response. Under PT alone,

```text
partial E[Delta Y | D = d] / partial d
  = ACRT(d | d) + local selection bias.
```

The selection term arises because municipalities at nearby doses can have different effects at the same counterfactual dose. Therefore, the derivative of the estimated `ATT(d|d)` curve must not be reported as a causal `ACRT(d|d)` under standard PT.

### Strong parallel trends (SPT)

CGBS v4 defines strong parallel trends as

```text
E[Y_2(d) - Y_1(0) | D > 0]
  = E[Y_2(d) - Y_1(0) | D = d]  for every d.
```

SPT permits comparisons across positive dose groups by restricting selection into the amount of treatment. Under SPT, the same observed conditional-change curve identifies `ATT(d)`, and its derivative identifies `ACRT(d)`. SPT is typically much stronger than PT, although it is not formally nested in PT. If PT is also maintained, SPT implies `ATT(d|d) = ATT(d)`.

Pre-treatment event-study coefficients can probe untreated parallel trends, but they cannot validate the extra restrictions on treated potential outcomes required by SPT. Consequently, this project's main causal interpretation will rely on PT and level effects; marginal responses will be explicitly exploratory.

## 3. Why the continuous TWFE slope is not the main estimator

The project's original specification was of the form

```text
Y_mt = alpha_m + theta_st + beta(Post2021_t x D_m) + error_mt.
```

In a two-period representation, this is a linear projection of outcome changes on dose. CGBS shows that, with heterogeneous effects, its coefficient does not generally equal a natural ATT or average causal response:

- Written as a weighted average of `ATT(d|d)`, its weights integrate to zero and include negative weights below the mean dose.
- Written in terms of causal responses, its weights can be nonnegative, but under PT the estimand also contains selection bias.
- Even under SPT, the TWFE weights need not equal the empirical dose distribution among treated units and can change with the size of the untreated group.
- In multiple-period settings, TWFE additionally inherits the familiar timing and negative-weight problems.

Thus `beta` may remain useful as a compact linear descriptive benchmark, especially for comparison with earlier project outputs, but it is not the primary causal estimand. The main results will directly target `ATT(d|d)` and `ATT^loc` using the CGBS estimator.

## 4. Estimator used in this project

For a two-period comparison, first estimate the untreated mean change and define

```text
Delta Y tilde_i = Delta Y_i - mean(Delta Y_i | D_i = 0).
```

Among municipalities with positive dose, CGBS estimates the conditional-change curve flexibly. The data-driven CCK option fits cubic B-spline series,

```text
Delta Y tilde_i = psi_K(D_i)' beta_K + error_i,
```

selects the sieve dimension by the Chen-Christensen-Kankanala procedure, and forms multiplier-bootstrap uniform confidence bands. Under PT, the fitted level curve is interpreted as `ATT(d|d)`. Its average level effect is `ATT^loc`. We do not reinterpret its derivative causally without SPT.

### Concrete FORTASEG design decision

The implementation for the main CGBS analysis is fixed as follows:

- **Fixed dose:** `D_m` is the municipality's loss of FORTASEG in 2020. It is a pre-elimination, time-invariant dose and is repeated unchanged on every row, as required by `contdid`.
- **Treated municipalities:** municipalities that received FORTASEG in 2020 and therefore have a positive loss when the program disappears.
- **Comparison municipalities:** municipalities that never received FORTASEG during the relevant program history, rather than lower-dose recipients.
- **Balanced window:** retain municipalities observed throughout 2017-2024. Collapse 2017-2020 to a balanced pre-period mean and 2021-2024 to a balanced post-period mean, yielding the two-period setup required by the data-driven CCK implementation.
- **Primary curve:** estimate `ATT(d|d)` with `dose_est_method = "cck"`, `target_parameter = "level"`, and `aggregation = "dose"`.
- **Primary scalar:** report the overall ATT as `ATT^loc`, the positive-dose versus zero-dose difference in mean pre/post changes. Under PT this is an average of the local `ATT(D|D)` effects, not `ATT^glob`.
- **Inference:** use bootstrap inference and uniform confidence bands over an interior grid of empirically supported doses. Avoid interpreting spline behavior at sparse support boundaries.
- **ACRT:** report the derivative only as an exploratory dose-gradient. Call it a causal `ACRT` only in a clearly separated sensitivity analysis that explicitly assumes SPT.
- **TWFE:** retain the municipality and state-year fixed-effects continuous DID only as a benchmark; do not present its slope as the main ATT or ACRT.

The balanced pre/post averaging is a design choice, not a staggered-adoption estimator. It matches the substantive intervention date: the 2020 allocation is observed before FORTASEG disappears, and outcomes from 2021 onward are post-elimination.

## 5. Important `contdid` limitations for interpretation

As of version 0.1.0, the official package is an alpha release. For this application:

- The CCK data-driven option is supported directly for two periods without staggered adoption, which motivates the balanced 2017-2020 versus 2021-2024 collapse.
- The dose must be time-invariant. Annual realized transfers cannot be passed as a time-varying dose; the project instead uses the fixed 2020 loss.
- The package is designed for panel data and does not currently support repeated cross-sections.
- `xformula` is present in the interface, but covariate adjustment is not currently supported.
- Consequently, the official `contdid` estimate cannot include the state-by-year fixed effects used in the benchmark TWFE model. The identifying assumption for the primary CGBS estimate is unconditional PT between 2020 recipients and never recipients.
- Externally residualizing outcomes on state-year effects would define a different procedure and is not treated here as the official CGBS estimator. Any such exercise must be labeled as a robustness check rather than silently folded into the primary result.

The lack of covariates and state-year fixed effects is a substantive limitation. It should be disclosed alongside the main estimates, and balance/pretrend diagnostics between 2020 recipients and never recipients should determine how strongly the resulting ATT estimates are interpreted.

## 6. Reporting hierarchy

The empirical tables and figures should follow this order:

1. CCK estimate of the `ATT(d|d)` curve with a uniform confidence band.
2. Overall `ATT^loc` for positive 2020 FORTASEG loss versus never recipients.
3. Support, balance, and pretrend diagnostics for the treated and comparison municipalities.
4. Exploratory derivative/dose-gradient, with the PT-versus-SPT caveat stated in the figure and text.
5. Original continuous TWFE and event study as benchmarks, not as the preferred causal estimates.

This hierarchy separates the causal object identified under standard PT from the stronger, untestable assumptions required for a marginal dose response.
