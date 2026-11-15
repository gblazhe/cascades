# Reserve requirements from cascading simulations

`reserveResults.reserveNeeds` is the standard reserve estimate. It sizes the
observed balancing requirement, including unmet response, rather than the
amount of a reserve product that happened to be deployed. Generator-use
rankings and raw product-use records remain supporting results.

## Requirement observed in each case

The controller records directional imbalances before frequency-related load
shedding can hide the requirement. Accounting includes previously activated
response, earlier frequency-related shedding and changes of scheduled imports.
Response and shedding remain associated with their buses when islands split.
The same transferred imbalance is not counted twice across assisting zones.

At each cascade stage, upward requirements are summed across the current
balancing regions, as are downward requirements. Opposing regional requirements
are retained separately. Each hour-contingency case contributes the maximum of
these stage totals in each direction. Successive stages are never added.
Source-free disconnected load and voltage-related shedding remain outside this
balancing estimate. Complete loss of the generators in an island is recorded
as an unmet balancing requirement, rather than a zero requirement.

## Empirical sizing

For direction \(d\), let \(B_{j,d}\) be the peak requirement in case \(j\).
For \(N\) equally weighted cases and selected coverage \(c\) percent, the estimate is

\[
k=\lceil Nc/100\rceil, \qquad R_d=B_{(k),d},
\]

where parentheses denote the sorted observations. This is an observed order
statistic, without interpolation. Zero-requirement cases remain in the sample;
ties can make actual coverage exceed the requested percentage.
`cp.reserveCoverage` defaults to 99.

The table has four rows and three columns:

| Row | ReserveMW | CoveredCases and CoveragePct |
|---|---|---|
| Secondary up | \(R_\uparrow\) | Number and percentage of cases whose upward requirement is covered |
| Secondary down | \(R_\downarrow\) | Corresponding downward coverage |
| Tertiary up | \(R_\uparrow\) | Same upward requirement under full replacement |
| Tertiary down | \(R_\downarrow\) | Same downward requirement under full replacement |

Secondary is assumed to meet the balancing requirement initially. Tertiary is
assumed eventually to replace the full requirement if it persists. These are
successive services, so their MW requirements are not added into a simultaneous
imbalance. Equal sizing applies with and without supplied reserve schedules.
It does not imply that replacement occurred during the simulated cascade.

A case needing 100 MW but receiving only 60 MW contributes 100 MW, including
40 MW unmet, to both upward product requirements. Conversely, with 100 cases
of which 99 require zero and one requires 100 MW, 99% empirical coverage gives
zero MW. This exposes the selected coverage rule; it is not evidence that the
rare event can safely be ignored.

## Saved records and optional analysis

`reserveResults.balancingRecords.events` retains each case's observations.
`peakMW` stores required, delivered and unmet response, each as an up/down pair.
The `records` columns are stage, island anchor bus, control zone, incremental
imbalance, changed scheduled imports, then required/delivered/unmet up/down MW.
`uncontrolledLoadMW` retains disconnected load outside this estimate.

`computeReserveDemand(events, coveragePct, referenceMW)` is callable for optional
analysis. The reference vector contains the largest scheduled online-generator
output and a user-specified load-loss reference; NaN omits a reference. Its
reference floors and joint directional coverage do not alter the main table.
No separate balancing-demand estimate is automatically added to normal results.

Missing or invalid observations leave requirement estimates unavailable as NaN,
silently. Legacy files containing usage alone cannot recover the requirement.
Invalid product-use records do not invalidate independent valid observations.

## Interpretation and verification

Coverage describes the sampled cases, not operating-time reliability. Separate
upward/downward coverage does not establish their joint coverage. The table
does not optimize procurement locations, prove network deliverability, or
reproduce a TSO's complete dimensioning procedure. Its values depend on the
sampled contingencies, control policy, input schedules and consequence scope.

Analytical tests cover independently specified shortages, island splits,
assistance, withdrawal, zero cases, percentile ranks, ties and legacy files.
Complete AC/DC studies exercise collection, result processing and save/reload.
See [verification and study runs](../Verification/Testing.md) and
[frequency control](Frequency_control.md).
