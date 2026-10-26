# Verification and study runs

The automated verification suite is provided in [`runCascadesTests.m`](runCascadesTests.m). From the repository root, open this file in MATLAB and click **Run** to execute all tests. A successful run reports `202 passed, 0 failed, 0 incomplete`.

Longer validation is available separately. `runDNSModeStudies('IEEE118_RRE')`
runs the complete study sample (at least 18,000 events) in both DNS modes and
both AC/DC models; pass another installed system name to repeat it there.
WECC runs in DC only because its supplied data are unsuitable for AC testing.
`runDNSPlanningStudies` runs list EP, GA, Jaya, NSGA-II and calibration using
all 56 intact/N-1/N-2 branch configurations at three load levels on case9
with an added radial load. Its optimizer searches use 12 iterations and 12
candidates, and each selected plan is replayed.
`runDNSFullEPStudy(data,cp)` runs strategy 4 to its normal stopping condition
in both modes, using at least 18,000 supplied events per candidate and a
reference with ratings multiplied by 1.3. It also replays each final plan.
These functions retain their
inputs, results and summaries in a temporary output folder, or a folder
supplied by the caller. They do not overwrite system reference files.
The suite uses the frozen [`Test_Fixture`](../10_Power_system/Test_Fixture/README.md), analytical small networks and MATPOWER's bundled `case9`, `case39` and `case118`. `Test_Fixture` is reserved for automated testing and should not be modified for a study or used as a template for other power systems.

The public suite does not require CentIv or the private vulnerability implementation. It tests interface contracts with local fixtures and public result display with a small result structure. Private vulnerability checks are maintained and run separately in the ignored vulnerability folder, with their own summary.

Shortlist checks can run separately with `results = runtests('15_Test/testListEPShortlist.m'); assertSuccess(results)`. They cover candidate diversity and limits, fractional/tied tails, normalized DNS, interconnector exclusions, affordability, exact circuit mappings, both risk policies, successive AC expansion steps, DC execution and unchanged legacy strategies. These verify behaviour, not global optimality or improvement on every study.

Test scratch files and relative reporting outputs use unique system temporary folders and are removed automatically. Tests do not require write access to the checkout. Tests that exercise plotting still require MATLAB graphics support.

The iterative UFLS checks can also run independently without graphics or MATPOWER: `results = runtests('15_Test/testIterativeUFLS.m'); assertSuccess(results)`. They use a temporary copy of `performUFLS.m` with only the function name and method selector changed; the production default remains stepwise UFLS.

The analytical AC/DC checks and larger-network replays can run without graphics using `results = runtests({'15_Test/testCFSCore.m','15_Test/testCFSBenchmarks.m'}); assertSuccess(results)`, with MATPOWER on the path. They cover islanding, reserve shortfalls, successive protection trips, AC voltage shedding, failed/recovered AC power flows and event-order independence. Missing benchmark thermal ratings use explicitly synthetic test-only limits; these tests do not establish real-network resilience.

Corrective OPF checks run separately with `results = runtests('15_Test/testCorrectiveOPF.m'); assertSuccess(results)`. They cover zonal dispatch and shedding, procured reserve accounting, the 200 mHz threshold and reserve carryover across stages, failed-correction fallback, complete AC/DC cascades, and 39/118-bus dispatch with independent nodal power-balance checks. They use real MATPOWER solvers and require no figures or saved outputs.

Inter-zone reserve checks run with `results = runtests('15_Test/testInterzoneReserves.m'); assertSuccess(results)`. They cover national/hybrid control, unavailable or exhausted donors, tie limits, successive stages and operation without procured reserves. The 39/118-bus checks use synthetic high line ratings to isolate reserve accounting from congestion.

Protection and mixed-link checks run with `results = runtests('15_Test/testProtectionMixedLinks.m'); assertSuccess(results)`. They cover seeded tripping, hidden failures, island caching, converter limits and losses, repeated PF/OPF calls, and synthetic HVDC additions to case39/case118. See the [configuration guide](../16_Documentation/Configuration_guide.md#operating-conditions-and-cascade-controls) for loss accounting.

Sampling and risk checks run with `results = runtests('15_Test/testSamplingRisk.m'); assertSuccess(results)`. They cover conditional sampling probabilities, generator derating distributions, hour/list alignment, distinct-scenario risk and empirical mean/CVaR, including case39/case118 sampling.

Additional sampling checks run with `results = runtests('15_Test/testSamplingPaths.m'); assertSuccess(results)`. They cover generator size/type fallbacks, branch probability mapping, geographical eligibility and connectivity, and seasonal calendar-day peaks. Seasonal random draws exclude the selected peaks so that duplicate replacement does not change the seasonal allocation.

Geographical feasibility checks run with `results = runtests('15_Test/testGeographicalFeasibility.m'); assertSuccess(results)`. They check outage-count preservation, feasible starting lines, weighted replacement, and descriptive errors. See the [configuration guide](../16_Documentation/Configuration_guide.md#geographical-contingency-sampling) for the sampling rule.

Planning and calibration checks run with `results = runtests('15_Test/testPlanningCalibration.m'); assertSuccess(results)`. They cover tournament selection, crossover pairs, calibration probability vectors and bounds, saved ratings, optimizer output alignment, analytical case9 workflows, and expanded case39/case118 topology replay. Jaya and NSGA-II suppress progress figures when `cp.dispRe = 0`. Calibration keeps HVDC transfer/reactive limits fixed; it scales the AC rating columns and calibrates the configured branch-failure probabilities. These checks verify software behavior, not a fit to observed blackout data or global optimizer convergence.

Platform consistency checks run with `results = runtests('15_Test/testPlatformConsistency.m'); assertSuccess(results)`. They verify that system inputs, reference results and probability tables come from the selected folder even when other folders contain files with the same names. They also cover saving retained contingency lists, standalone AC/DC execution, temporary MAT-file round trips on case9/case39/case118, and selection of another saved NSGA-II expansion plan. The latter keeps branch topology, tripping ratings and summary metrics aligned. Spreadsheet tests use XLSX; ODS and live database access are not covered by the automated suite.
