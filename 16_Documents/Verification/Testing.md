# Verification and study runs

The automated verification suite is provided in [`runCascadesTests.m`](../../15_Test/runCascadesTests.m). From the repository root, open this file in MATLAB and click **Run** to execute all tests. The current suite contains 298 tests. A successful run reports `298 passed, 0 failed, 0 incomplete`.

DC-to-AC conversion checks in `testCorrectiveOPF.m` verify both MATPOWER cores,
AC nodal balance and PF replay, voltage-setpoint transfer, the 5 kW rounding
boundary, curtailment, the non-dispatchable schedule ceiling, fixed
storage schedules, reserve preservation and rejection of unsolved input.
The main suite checks automatic conversion for the selected hour. Historical
Test_Fixture risk and EP regressions explicitly retain `cp.convDCAC = 0` so
their frozen unconverted baseline remains comparable; the active-conversion
test uses the current default. No corrected input files are written.

Reserve-sizing checks run independently with `results = runtests('15_Test/testReserveSizing.m'); assertSuccess(results)`. They verify four requirement rows, full tertiary replacement, unmet response, selectable empirical coverage, zero-requirement cases, ties, saved observations and quiet handling of unavailable estimates. Expected requirements are specified independently of recorded product use. Invalid usage does not invalidate separate, valid requirement records or prevent save/reload.

The full suite verifies that `cp.reserveCoverage` controls the requirement table,
including a nondefault percentage, the 99% fallback and older raw results.
Balancing records are retained for optional analysis without a second automatic
estimate; duplicate threshold and total-coverage fields are absent.

`testScheduledReserves.m` exercises synthetic, capacity-feasible schedules in
complete AC/DC cascades. It verifies secondary-only use, secondary followed by
tertiary, tertiary-only use, unmet demand, primary combination, the 200 mHz
emergency threshold, and the resulting recorded use and percentile table.
It also checks scheduled downward use after a feeder disconnects demand and
retains unmet requirements when all generation fails.
The test network is lossless so the expected MW values can be calculated by hand.

For investigation of all three downward-control options, run
`addpath('15_Test'); [diagnostics, stages] = runReserveDiagnostics;`.
This returns 48 analytical cases with and without schedules, showing power
balance, generation, remaining reserves, recorded use and minimum-output checks.
Each row also retains the `ReserveNeeds` table calculated from its independently
specified balancing requirement, separate from recorded product use.
It uses temporary copies of the current function, changing only its name and
option selector. The production option and emergency policy remain unchanged.
The second table checks six successive-action cases: load loss followed by a
generator trip. Unscheduled headroom must remain usable. With schedules, the
surviving unit can withdraw its earlier downward response before activating
new upward procurement.

`testFrequencyControl.m` checks these diagnostics against analytical balances,
reserve use and table values. It also checks all three options for directional
reserve carryover, signed external exchanges, complete shedding, shutdown
selection, silent emergency relaxation of minimum output, and larger
generator sets from case39/case118 with synthetic limits and schedules.
The 100 MW activation example verifies secondary-then-tertiary dispatch,
physical ramp-weighted response at 0.2 Hz and the current absence of an
automatic secondary-to-tertiary handover in later balanced calls.
Run it separately with `results = runtests('15_Test/testFrequencyControl.m');
assertSuccess(results)`. These tests are included in the public suite. Option 3
deliberately permits output below minimum, so its `MinimumOutputOK` diagnostic
can be false even when the regression passes.

`testInterzoneReserves.m` also checks opposing zonal imbalances whose sum is
zero and loss of supply confined to one zone. These must not disable national
restoration or declare a blackout of the entire interconnected island.

`testSharedFrequency.m` checks shared-deficit dilution, opposing-imbalance
amplification, balanced zones, zone-label permutations, storage disconnection,
bounded-curve recalculation and the 0.2 Hz gate. AC and DC wrappers retain
separate national/hybrid obligations. HVDC checks use independently calculated
terminal balances, separate frequency signals and offline/reverse transfers.
Corrective redispatch must retain UFLS actions and use the same emergency
signal as the other controllers. The default and supplied UFLS tables are
preserved.

`testZonalControl.m` adds nonzero scheduled exchanges, internally disconnected
zone components, shuffled bus/generator order and co-located units. Its lossless
networks have independently calculated dispatches and load values. It checks
hourly schedule initialization, mixed AC/HVDC branch ordering, island-specific
exchanges, import reduction after demand loss, and post-protection local curves.
Initial AC nonconvergence is recovered before the contingencies, with both
zero and stale input flows covered. A 95 MW analytical case requires 47.5 MW
of initial shedding; later radial disconnection adds only the remaining served
load. Both DNS modes and scheduled/unscheduled reserves are checked.
A two-hour complete `runCFS` regression uses a restrictive seasonal rating to
force retention of the supplied DC setpoints, then checks retained-hour
reporting, pre-contingency demand, outages, normalized DNS, reserve
records, input preservation and saved results across all three control methods.
Overload correction is exercised in national/hybrid AC/DC control, including
opposing imbalances with zero net island imbalance. Intentional infeasible OPF
steps suppress only numerical singular-matrix warnings within that test and
restore the caller's warning settings afterward.
Accepted actions in other zones must retain their reported shedding and
generation movement when corrective OPF replaces the overloaded zone's action.

The zonal tests also distinguish offline internal branches from live zone
connections. They check two hanging buses merging into different neighbours,
exact fragment extraction, and exchange inheritance across the newly created
boundaries. A three-zone chain loses its final 40 MW load: the middle zone
reduces its own generation by 10 MW and propagates the remaining 30 MW
upstream. AC/DC and national/hybrid runs must produce that balance under
reversed zone labels, with and without schedules. Further analytical checks
cover a transfer cycle and a deficit exceeding the full original export.
A constrained DC dispatch checks that 36 MW of initial shedding
remains in the intact event's stage results and is counted once after a later
feeder outage, under both DNS definitions.

The main suite also replays five Test_Fixture events that previously caused
artificial zonal shedding or full blackouts. Regional, national and hybrid
control must serve all demand in these events, with and without reserve schedules.
Zero-ramp allocation checks in `testFrequencyControl.m` cover every reduction
option and capacity exhaustion during redistribution.

`testControlState.m` exercises all three reduction options through successive
AC/DC regional, national and hybrid control calls. It checks genuine withdrawal
and reactivation, partial reversal of emergency output, persistent shutdown,
state after island extraction, and corrective OPF. Independent clipped-droop
examples check headroom/minimum-output saturation, offline units, external
area characteristics, the emergency switch and UFLS. Scheduled usage records
retain per-generator/product peak activation after withdrawal.
Local protection checks include zero/near-zero load damping, a deficit rescued
by cumulative UFLS steps, a surplus requiring unit shutdown, and loss of supply
in one zone without blacking out the healthy zone.

For a broader preparation-to-results check, use
`runWorkflowStudies({'IEEE24','IEEE300','PEGASE','WECC'}, tempname, {'DC','AC'}, 1)`.
The final argument selects regional control; omit it to exercise all applicable
control methods. WECC is always restricted to DC. Other installed grid names
accepted by `setPSpath` can be supplied. Each configuration uses minimum, median
and maximum demand hours, with 18 sampled and six diagnostic events per hour.
The diagnostics include an intact network, line outages, generator loss,
derating and complete disconnection of a load-only bus. The study checks
bus/stage/aggregate DNS accounting, nondecreasing cumulative bus DNS, normalized results, an independently sorted
reserve percentile, paired DNS definitions, and save/reload. It retains
per-configuration failures and intact-event losses for investigation. Passing
these checks does not establish physical adequacy or statistical convergence;
initial shedding and large control-method differences still require scrutiny.

Run `summary = runFrequencyControlStudies` separately for paired complete
flows on IEEE39, the three-zone IEEE118 `Test_Fixture`, IEEE118_RRE, and
WECC (DC only).
All three reduction options are exercised, with and without synthetic reserve
schedules. National and hybrid control are included for multi-zone inputs.
The study uses first/peak-demand hours and seven fixed outage cases per hour;
it checks result processing, the requirement table, quiet display and save/reload.
Intermediate control actions are checked for output limits, offline status
and nonnegative procurement; peak product use must stay within its schedule.
Existing pumping/charging may retain negative output, but control cannot
create or increase that consumption.
Temporary controller copies include a marker to verify which option actually
executed. The function returns a compact comparison table and removes scratch
files; it does not modify input data or the production selector. These broad
study checks are not physical-outcome oracles: finite DNS below total demand
can still be wrong. Use them alongside the analytical zonal tests and the
Test_Fixture regression above, rather than treating case counts as correctness
evidence by themselves.

For a full speed and outcome comparison, run
`[summary,folder] = benchmarkFrequencyControl` separately. This uses the
IEEE118_RRE saved 18 hours and 1,000 contingencies per hour, comparing options
1 and 3 in AC/DC, with and without synthetic reserve schedules. Secondary and
tertiary receive 20% and 30% of each online generator's directional capability
at its supplied dispatch. These are test assumptions, not actual procurement.
Each configuration runs twice in reversed order after warm-up. Wall times
include `runCFS` postprocessing and exclude loading, pool startup, warm-up and
file writing. Repeated outcomes must agree. The benchmark uses eight process
workers when it creates its own pool; an existing pool is reused and recorded.
Inputs, compact per-case outcomes, logs and timings remain in the returned
temporary folder (or the first argument); selector copies are removed. Pass
`{'AC'}` or `{'DC'}` as the second argument to restrict the model.
AC runs use the current per-hour DC-to-AC conversion; DC runs retain the market
dispatch. Both control options receive the same conversion within each reserve
scenario. Changing procurement can also change the feasible initial AC
redispatch. The earlier unconverted benchmark is a different AC baseline.
Assess intact operating conditions separately: a normal no-outage call skips
the cascade protection loop and cannot certify its protection outcome.

Balancing-demand checks in `testReserveDemand.m` verify shortages, repeated actions, island splits, inter-area transfers, downward response and reference thresholds. Core and 39/118-bus tests also compare existing outputs with recording enabled and disabled. These are software checks; they do not establish operational reserve adequacy.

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
The suite uses the frozen [`Test_Fixture`](../../10_Power_system/Test_Fixture/README.md), analytical small networks and MATPOWER's bundled `case9`, `case39` and `case118`. `Test_Fixture` is reserved for automated testing and should not be modified for a study or used as a template for other power systems.

The public suite does not require CentIv or the private vulnerability implementation. It tests interface contracts with local fixtures and public result display with a small result structure. Private vulnerability checks are maintained and run separately in the ignored vulnerability folder, with their own summary.

Shortlist checks can run separately with `results = runtests('15_Test/testListEPShortlist.m'); assertSuccess(results)`. They cover candidate diversity and limits, fractional/tied tails, normalized DNS, interconnector exclusions, affordability, exact circuit mappings, both risk policies, successive AC expansion steps, DC execution and unchanged legacy strategies. These verify behaviour, not global optimality or improvement on every study.

Test scratch files and relative reporting outputs use unique system temporary folders and are removed automatically. Tests do not require write access to the checkout. Tests that exercise plotting still require MATLAB graphics support.

The iterative UFLS checks can also run independently without graphics or MATPOWER: `results = runtests('15_Test/testIterativeUFLS.m'); assertSuccess(results)`. They use a temporary copy of `performUFLS.m` with only the function name and method selector changed; the production default remains stepwise UFLS.

The analytical AC/DC checks and larger-network replays can run without graphics using `results = runtests({'15_Test/testCFSCore.m','15_Test/testCFSBenchmarks.m'}); assertSuccess(results)`, with MATPOWER on the path. They cover islanding, reserve shortfalls, successive protection trips, AC voltage shedding, failed/recovered AC power flows and event-order independence. Missing benchmark thermal ratings use explicitly synthetic test-only limits; these tests do not establish real-network resilience.

Corrective OPF checks run separately with `results = runtests('15_Test/testCorrectiveOPF.m'); assertSuccess(results)`. They cover zonal dispatch and shedding, procured reserve accounting, the 200 mHz threshold and reserve carryover across stages, failed-correction fallback, complete AC/DC cascades, and 39/118-bus dispatch with independent nodal power-balance checks. They use real MATPOWER solvers and require no figures or saved outputs.

Inter-zone reserve checks run with `results = runtests('15_Test/testInterzoneReserves.m'); assertSuccess(results)`. They cover national/hybrid control, unavailable or exhausted donors, tie limits, successive stages and operation without procured reserves. The 39/118-bus checks use synthetic high line ratings to isolate reserve accounting from congestion.

Protection and mixed-link checks run with `results = runtests('15_Test/testProtectionMixedLinks.m'); assertSuccess(results)`. They cover seeded tripping, hidden failures, island caching, converter limits and losses, repeated PF/OPF calls, and synthetic HVDC additions to case39/case118. See the [configuration guide](../Additional_descriptions/Configuration_guide.md#operating-conditions-and-cascade-controls) for loss accounting.

Sampling and risk checks run with `results = runtests('15_Test/testSamplingRisk.m'); assertSuccess(results)`. They cover conditional sampling probabilities, generator derating distributions, hour/list alignment, distinct-scenario risk and empirical mean/CVaR, including case39/case118 sampling.

Additional sampling checks run with `results = runtests('15_Test/testSamplingPaths.m'); assertSuccess(results)`. They cover generator size/type fallbacks, branch probability mapping, geographical eligibility and connectivity, and seasonal calendar-day peaks. Seasonal random draws exclude the selected peaks so that duplicate replacement does not change the seasonal allocation.

Geographical feasibility checks run with `results = runtests('15_Test/testGeographicalFeasibility.m'); assertSuccess(results)`. They check outage-count preservation, feasible starting lines, weighted replacement, and descriptive errors. See the [configuration guide](../Additional_descriptions/Configuration_guide.md#geographical-contingency-sampling) for the sampling rule.

Planning and calibration checks run with `results = runtests('15_Test/testPlanningCalibration.m'); assertSuccess(results)`. They cover tournament selection, crossover pairs, calibration probability vectors and bounds, saved ratings, optimizer output alignment, analytical case9 workflows, and expanded case39/case118 topology replay. Jaya and NSGA-II suppress progress figures when `cp.dispRe = 0`. Calibration keeps HVDC transfer/reactive limits fixed; it scales the AC rating columns and calibrates the configured branch-failure probabilities. These checks verify software behavior, not a fit to observed blackout data or global optimizer convergence.

Platform consistency checks run with `results = runtests('15_Test/testPlatformConsistency.m'); assertSuccess(results)`. They verify that system inputs, reference results and probability tables come from the selected folder even when other folders contain files with the same names. They also cover saving retained contingency lists, standalone AC/DC execution, temporary MAT-file round trips on case9/case39/case118, and selection of another saved NSGA-II expansion plan. The latter keeps branch topology, tripping ratings and summary metrics aligned. Spreadsheet tests use XLSX; ODS and live database access are not covered by the automated suite.
