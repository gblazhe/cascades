# Configuration and interpretation guide

This guide describes study choices and the interpretation of Cascades results. Set the parameters in [`configStandAlone.m`](../../configStandAlone.m) or [`configNexuse.m`](../../configNexuse.m); their comments describe the full set of options. The [user manual](../User_manual/Cascades_User_Manual_v1.pdf) covers input formats and the [platform description](../Platform_description/Cascades_Platform_Description_v5.pdf) explains the models and methods. This guide provides detailed settings and interpretation guidance alongside those documents.

## Operating conditions and cascade controls

Focused explanations are available for [frequency control](Frequency_control.md),
[reserve requirements](Reserve_requirements.md) and
[DC-to-AC conversion](DC_to_AC_conversion.md).

A study combines a grid model with selected operating hours and initiating contingencies. `cp.nH` and `cp.nC` set the numbers of hours and events per hour; `cp.hourSel` and `cp.contSel` select how they are obtained. Supplied dispatch and reserves can be used instead of calculating them within Cascades. Choose these settings to match the study question and available data.

For AC studies with supplied DC dispatch, `cp.convDCAC = 1` (the default) runs
`dc2acLosses` once per selected hour before its contingencies. The converter
minimizes squared MW departures from the market dispatch while satisfying AC
network, voltage and generator limits, using the selected hour's branch rating.
It transfers both MW/MVAr outputs and
voltage setpoints, then verifies them with an AC power flow. The converter first
holds non-dispatchable schedules, allowing 0.005 MW of upward input rounding
per unit to be clipped to its physical maximum. If needed, the converter can
curtail non-dispatchable generation. Each unit's hourly schedule caps its
output. Pumped storage, batteries and other units scheduled to consume power
keep their setpoints. Other online dispatchable generators can move in either
direction. This is a static redispatch, with no unit commitment or chronological
reservoir optimization.

The conversion first preserves the supplied reserve procurement. If this does
not produce a feasible point, it retries with physical limits and reduces only
procurement that no longer fits, retaining secondary before tertiary. Without
schedules, reserve columns are recalculated as physical capability. Conversion
does not record pre-event redispatch as contingency reserve activation. An
hour without a verified AC solution proceeds from the supplied DC setpoints.
The results list these hours in `dcDispatchRetainedHours`.
The market input files and DC simulations remain unchanged. Dispatch already
marked `AC` bypasses conversion. The local input loader assumes `DC` when a
supplied dispatch has no method label; label AC inputs explicitly. Set `cp.convDCAC = 0` only when intentionally
replaying the historical unconverted baseline.
Numerical retries retain the same physical problem; FMINCON is used as a last
fallback when installed. A failed MIPS solve alone does not prove infeasibility.
Previously generated AC reference distributions may use the unconverted
starting point. Regenerate them, or match the historical conversion setting,
before interpreting a difference as a change in cascade risk.

Overload correction is optional and disabled by default (`cp.ocMethod = 1`).
Option `2` triggers on a new overload selected after frequency control; option
`3` triggers on any selected overload after that action. Both can correct
upward or downward control and enforce all network limits once invoked.
They minimize dispatch changes rather than generation cost. For the directional
reserve bounds, zonal exchange treatment, bounded recovery and shedding rule,
see [Optional correction of congestion](Frequency_control.md#optional-correction-of-congestion).

National and hybrid frequency control currently require a positive `cp.zoneCoeff`; the recommended value is `10` (10%). Regional control also supports zero.

National and hybrid restoration respond to each zone's imbalance relative to
scheduled exchanges, even when opposite imbalances cancel across the synchronous
area. Loss of all supply in one zone does not itself black out the other zones.

When demand exceeds generation, frequency falls and generators must increase output. For a frequency drop of less than 200 mHz, new activation is limited to available procured reserves; previously activated downward response can also be withdrawn. At a drop of 200 mHz or more (49.8 Hz or lower in a 50 Hz system), available online generating headroom can be used. Emergency dispatch consumes procured primary/secondary reserves first, then tertiary reserves, before unprocured headroom. Without a reserve schedule, physical headroom is used throughout. Excess generation is handled by reducing output.

For locally modelled islands, the frequency estimate limits each online
dispatchable generator's 5% droop response by its current upward headroom or
turndown to minimum output. It solves the piecewise-linear balance between
the disturbance, generator response and load damping before UFLS and the
emergency-policy decision. This is a settled-frequency estimate, not a
transient frequency minimum. Pump disconnection remains a separate action.
When `cp.S_area` supplies a characteristic for the surrounding synchronous
area, that characteristic is retained for the connected system and islands
containing at least 95% of the original buses. Local generator limits cannot
describe unmodelled external support. Smaller islands use their local curve.

A local curve can have no equilibrium before corrective actions, especially
with zero load damping. Cascades therefore applies the configured cumulative
UFLS steps in frequency order and recomputes the local balance after each step.
If the selected load remains beyond the final UFLS band, it is disconnected;
other zones are not declared blacked out solely for that reason. Local surpluses
proceed to the selected reduction/shutdown procedure. This is a static
assessment of corrective actions, not a claim that they arrive before a real
transient collapse. The supplied external-area characteristic retains the
existing frequency-band protection calculation. The experimental iterative
UFLS selector applies to that linear calculation; local curves use the
configured cumulative steps directly.

`cfsAC` includes AC line losses and configured HVDC losses; `cfsDC` uses the DC approximation for the AC network, omitting AC line losses while retaining configured HVDC losses. HVDC losses are represented by MATPOWER's terminal-transfer model, without detailed converter dynamics.

The three generation-reduction options in `frequencyControl.m` apply to
surpluses only. Option 1 is the default. It uses scheduled downward secondary and then tertiary
reserves while the schedule applies, followed by physical turndown if needed.
Option 2 uses physical turndown directly. Both respect minimum output and select
units for shutdown when necessary. They first try the smallest minimum-output
units, retaining enough capacity to supply demand, and try the reverse order if
that selection cannot balance. This is a heuristic, not an optimal commitment
calculation. If neither selection works, emergency turndown below minimum
preserves balance. This accepted approximation is silent; it does not establish
that a real unit can operate stably below its technical minimum.
Units actually shut down retain their offline status in later control actions,
island extraction and corrective OPF. No automatic restart is represented.

Option 3 reduces generation using rated-capacity
weights, permits continuous operation down to zero, and redistributes any
reduction that would make a unit negative. All options include losses and
exchanges when curtailing non-dispatchable generation. Only importing external
nodes are reduced when imports alone exceed demand. Fixed zonal imports must
be corrected by the zonal controller. An unresolved surplus raises an error
instead of returning an unbalanced result.

All three options track signed secondary, tertiary and unprocured response per
generator. A reversal first withdraws unprocured response, then tertiary, then
secondary, reversing the activation priority. Only the procurement actually
withdrawn becomes available again. Further movement activates reserves in the
opposite direction. This ordering is a modelling convention; options 2 and 3
also use the product priority for accounting rather than dispatch selection.
For example, 20 MW of secondary used at 50-to-70 MW becomes available again
when that generator returns to 50 MW. A stage transition alone releases nothing.

Scheduled `reserveUsedAll` records the peak active MW per generator and product
direction during the case, preserving use after withdrawal without counting
repeated activation twice. Summing generator peaks need not equal a simultaneous
system peak. The requirement table uses the independently recorded case-level
balancing requirements. `powerShift` continues to accumulate absolute output
changes. Ramp rates are participation weights; no elapsed response time is
simulated.

**Tertiary deployment:** within each balancing action, secondary supplies the
request first and tertiary supplies any remaining shortfall. The active output
is carried to subsequent stages. No handover is performed between stages or
at simulation termination. If a 100 MW deficit is covered by 60 MW secondary
and 40 MW tertiary, that allocation persists while the deficit persists.
Secondary is released when its contribution is genuinely withdrawn, not because
tertiary is assumed to have arrived. The separate sizing calculation below
retains the assumption of eventual full replacement. A timed handover would
require activation and delivery times together with protection timing.

The [German TSOs' aFRR description](https://www.regelleistung.net/en-us/Become-a-balancing-service-provider/Activation-of-reserves/automatic-Frequency-Restoration-Reserve)
describes continuously changing activation requests and release of aFRR through
mFRR. [ENTSO-E's emergency policy, C-4-2](https://eepublicdownloads.entsoe.eu/clean-documents/Publications/SOC/safa/5_-_Policy__on_Emergency_and_Restoration.pdf)
requires FCR-providing units to respond beyond procurement outside +/-200 mHz,
subject to technical limits. It does not establish that every generator can
deliver all headroom immediately. Cascades retains this broader emergency
dispatch approximation and assumes 5% droop for online dispatchable generation;
it does not model qualification, governor dynamics or delivery delays.
The dispatchable flag is currently also the participation proxy: online units
at zero MW are included, non-dispatchable units are excluded, and charging
storage is handled through disconnection. These assumptions need actual
commitment and frequency-response data for calibration. Five percent is a
fallback, not a universal unit setting; the
[NERC primary-frequency guideline, Chapter 4](https://www.nerc.com/globalassets/who-we-are/standing-committees/rstc/rs/primary_frequency_control_reliability_guideline_v_4.0_clean_v3---dr.pdf)
describes technology-dependent droop and deadbands. `D_coeff` is expressed as
percent of load per Hz; zero disables load damping. The
[ENTSO-E deterministic-frequency study, page 53](https://eepublicdownloads.entsoe.eu/clean-documents/Publications/SOC/Report_Deterministic_Frequency_Deviations_final_version.pdf)
uses 1%/Hz as a study assumption, not a universally measured value.
National/hybrid control currently scales the UFLS deviation by each zone's
share of imbalance and assesses emergency reserve selection by zonal imbalance.
These are allocation approximations, not distinct physical frequencies within
one connected island. Their replacement by a common island frequency remains
a modelling change requiring separate validation.
The same ENTSO-E policy, C-6, describes stepped load disconnection to arrest
frequency decline. The local static step calculation above is a modelling
choice informed by that purpose, not a reproduction of relay dynamics.
Clipped droop in a steady-state balance is also described by
[Pandey et al., equations 1-2](https://arxiv.org/pdf/1904.11125).

## Reserve sizing from simulated events

`reserveResults.reserveNeeds` contains four requirement rows: **Secondary up**,
**Secondary down**, **Tertiary up** and **Tertiary down**, with or without reserve
schedules. Its columns remain `ReserveMW`, `CoveredCases` and `CoveragePct`.

For every simulated case, the calculation takes the peak upward and downward
balancing requirement across cascade stages, including unmet response. It sums
requirements across the current control regions within a stage, then takes the
maximum across stages. Successive stages are not added. The selected empirical
percentile across cases sizes secondary response. Tertiary receives the same
capacity, under the explicit assumption that the imbalance persists and tertiary
fully replaces secondary. These two capacities serve successive stages; they
are not added to obtain a simultaneous imbalance.

For example, a 100 MW requirement with only 60 MW delivered contributes 100 MW
to both secondary and tertiary sizing. Zero tertiary activation therefore does
not imply zero tertiary requirement. A later peak of 150 MW raises both product
requirements to 150 MW. The model has no activation timeline with which to
allocate that additional 50 MW exclusively to tertiary. Primary response is
released when restoration is complete; pooling primary with secondary in the
controller does not change the requirement labels or create an extra sizing row.

`cp.reserveCoverage` selects the percentage of cases to cover (default `99`).
Every hour-contingency case has equal weight, including zero-requirement cases.
For `N` cases and coverage `p` percent, the selected value is the observation at
rank `ceil(N*p/100)` in ascending order. Ties can give higher coverage. Coverage
applies separately to each direction, not jointly and not to operating time.

To recalculate an existing result containing balancing observations:

```matlab
r = cascadesResults.cfsResults.reserveResults;
estimate = computeReserve([], r.reserveUsedAll, 99, r.balancingRecords.events);
disp(estimate.reserveNeeds)
```

For expansion planning, use `cascadesResults.meResults`. Supplying system `data`
as the first argument also returns the existing generator-use rankings. Raw use
and those rankings remain supporting information; the table is calculated from
required MW, not from the allocation of activation between products.

Missing, disabled, invalid or incomplete balancing observations leave all four
requirements unavailable (`NaN`, `available = false`), silently. No cases are
silently dropped or treated as zero. Older usage-only files require a new
simulation to obtain requirements. Invalid raw usage suppresses usage rankings
but does not invalidate independently recorded, valid balancing requirements.

This is a contingency-based sizing approximation with full replacement, not
Swissgrid's complete dimensioning method. Network constraints and reserve
location still determine whether the required MW can be delivered. The retained
0.2 Hz emergency policy is unchanged. Controller diagnostics are available in
`15_Test/runReserveDiagnostics.m`; `15_Test/runFrequencyControlStudies.m` runs
complete paired system studies for all three reduction options.

## Optional analysis of balancing shortages

AC/DC simulations save balancing observations under
`reserveResults.balancingRecords`, in both CFS and EP assessment results.
No second reserve estimate is displayed or saved automatically. These observations
allow optional analysis of shortages: for example, a case needing 100 MW but
delivering 60 MW retains the missing 40 MW. The table assigns these requirements to both products under full replacement;
the observations themselves do not simulate that replacement or change dispatch.

The saved upward reference is the largest online generator's scheduled output
over the studied hours. `cp.reserveReferenceDownMW` supplies an optional
consumption-unit loss for this analysis; `NaN` means unspecified. Aggregated bus
demand is not assumed to be a single consumption unit. These reference values
are retained with the records; they do not change the four-row table.

To calculate a balancing-demand estimate explicitly, using the same selected
coverage as the table:

```matlab
r = cascadesResults.cfsResults.reserveResults;
b = r.balancingRecords;
estimate = computeReserveDemand(b.events, r.coveragePct, b.referenceMW);
```

In this optional estimate, `requiredMW` contains upward/downward thresholds,
`actualCoveragePct` reports coverage in each direction and `jointCoveragePct`
reports coverage in both directions simultaneously. `withReferenceMW` is the
larger of the threshold and reference in each specified direction. These are
capacity comparisons, not simulations of the reference outage or proof of
deliverability. The optional function defaults to 99% if coverage is omitted.

For each frequency-control call, the original imbalance is recorded before
underfrequency load shedding. The accounting includes prior generator response
and prior load shedding within frequency control. Changes of scheduled imports
move the requirement between control areas without adding it twice. Generation
response and shed demand follow their bus locations when islands split. At each
cascade stage, requirements are summed across the current control regions before
taking the event maximum; requirements from successive stages are not added.
Delivered response includes emergency generation changes, renewable curtailment
and pumping reductions where the model uses them; it is not a procurement-product
allocation. Unmet MW denotes the directional gap after these actions, including
shedding within the frequency/overload-control procedure. It is not necessarily
removable by buying more reserves.

Each event's `peakMW` stores required up/down, delivered up/down and unmet up/down
MW. The six peaks can occur at different stages. Each row of `records` stores:
stage, island anchor bus, control-zone identifier (0 for coordinated control),
original incremental imbalance, change of scheduled imports, then those six MW
quantities. `uncontrolledLoadMW` separately records load removed in islands/buses
that did not pass through frequency control; it is not added to reserve demand.
An island containing generators that have all failed records its lost demand as
an unmet balancing requirement, even though no frequency controller can act.
Thus, this estimate covers the observed control path, not all blackout causes.
It cannot infer reserve needs for a source-free island or reverse voltage collapse.
No full network snapshots are saved by this recorder.

Every simulated case, including zero-requirement cases, has equal weight. The
percentage is case coverage, not operating-time coverage. This follows the
principle of sizing against imbalance observations and checking a reference loss,
as described in [Swissgrid's Balancing Roadmap, page 11](https://www.swissgrid.ch/content/dam/swissgrid/about-us/newsroom/publications/balancing-roadmap-en.pdf)
and [ElCom's 2025 balancing report, page 16](https://www.elcom.admin.ch/dam/de/sd-web/EVR8p5NjOTvA/Regelleistung%20und%20Regelenergie%202025.pdf).
It does not reproduce their operating-time distribution, market model or product
dimensioning. Existing saved reserve-use arrays cannot recover these records:
new simulations are required. Invalid observations make the estimate
unavailable without warnings; the raw records remain saved.
`cp.recordReserveDemand = false` disables recording when explicitly needed.

## Expansion planning

`cp.selMethod = 1` enables expansion planning. `cp.expMethod = 1` selects optimization-based planning with GA, Jaya or NSGA-II; `2` selects importance-list planning. List planning adds parallel copies of existing branches. Optimization-based planning can also use supplied candidate branches.

`cp.epRiskPolicy = 'distance'` uses the configured distribution comparison. With `'mean-cvar'`, both mean DNS and upper-tail CVaR must meet their reference targets; `cp.cvarLevel` sets the tail level. A positive budget activates budget-driven list planning and is a strict upper limit; it requires valid positive branch cost and length data. With no budget, risk-driven planning and the configured minimum number of upgrades determine when to stop. An intermediate upgrade may worsen a security metric, and a search is not a proof of global optimality.

| List strategy (`cp.strategy`) | Candidates considered |
|---|---|
| `0` | Compare the DNS, overload and hybrid packages. |
| `1` | Follow the DNS-impact ranking. |
| `2` | Follow the overload ranking. |
| `3` | Use the hybrid ranking. |
| `4` | Compare a shortlist of distinct candidates. |

The standalone configuration selects strategy `0`; the interfaced configuration selects `1`. `cp.numNB` controls the number of circuits in each proposed alternative.

### Shortlist configuration and saved history

List EP can compare a wider set of upgrades without changing its risk objective:

```matlab
cp.selMethod = 1;       % Run expansion planning.
cp.expMethod = 2;       % List EP only; optimization-based EP is unaffected.
cp.strategy = 4;        % Opt-in shortlist; strategies 0-3 retain their behaviour.
cp.epShortlistSize = 5; % Maximum distinct alternatives evaluated per step.
cp.numNB = 1;           % Circuits added in each alternative, not shortlist size.
cp.contType = 1;        % Retain the same initiating events for all alternatives.
```

The shortlist visits the DNS and overload rankings in alternating order and
continues down them until it has enough distinct, affordable alternatives or
exhausts the rankings. With `numNB > 1`, each proposal uses consecutive entries
from its source ranking, starting at the current depth. The existing budget
check retains only the affordable leading part of that proposal. An unaffordable
proposal does not prevent other shortlist alternatives from being considered.
Interconnector exclusions (`candinterRem`) apply to every source. Identical
additions are evaluated once; there is no per-corridor cap or permanent exclusion.

With `mean-cvar`, when only the CVaR target remains unmet, an additional ranking
of initiating branches in the current upper-tail events is visited first, then
DNS and overload. It uses `cvarLevel` and `dnsResType`, includes fractional tail
mass, and distributes boundary mass equally over tied events. This attribution
proposes candidates; it does not establish that reinforcing an initiator helps.
The existing selector still chooses by mean DNS, or CVaR during tail recovery.
With `distance`, no CVaR-based proposals or constraints are introduced: the
candidate with the largest configured signed distribution difference wins.
Risk targets, the ten risk-driven iterations, positive-budget precedence and
minimum-upgrade semantics are unchanged. Intermediate worsening remains allowed.

Strategy 4 requires `contType = 1`; it fails explicitly with type 2 rather than
silently comparing independently sampled candidates. Retained events remain
attached to the original physical circuits; this mode does not add initiating
outages of newly built circuits. Independent validation of the final plan,
including new-circuit failures, remains a separate assessment. More alternatives
cost more CFS evaluations, and this local search can miss useful combinations.

Strategy 4 results include `epIterations`. Each entry records the pre-upgrade
branch matrix, baseline metrics, selection mode, candidate source, source-row
indices, added branch data, cost, mean DNS, CVaR and its level, distribution
differences, and the winning candidate index. Candidate row indices refer to
that entry's `branchBefore`, not the final expanded topology. Empty searches
have an empty history. The history is stored with ordinary saved EP results;
older strategies and saved files do not acquire it. Missing `epShortlistSize`
defaults to 5 only in strategy 4. Select strategy 4 explicitly to use the shortlist.

## DNS definition and reference comparisons

`cp.useResidualDNS` selects one DNS definition for the entire run. Its default,
`false`, retains **total DNS**, including all modeled interruption. With `true`,
**residual DNS** excludes the load lost directly when an initiating branch
outage cuts the sole supply connection to a load-only bus or connected pocket.
The pocket is identified in the dispatched network before the initiating
outages. It must have no online modeled generation with positive output or
capacity and no other modeled supply path. Adding a parallel circuit therefore
changes which disconnections qualify. Cutting several connections in a mesh
does not qualify as a single radial cut.

The flag changes consequence accounting after the physical cascade finishes.
It does not restore supply, assume backup generation, remove initiating
events, or change power flows, protection or controls. Later cascade
disconnections, frequency/voltage shedding, and pre-outage OPF shedding remain
counted. Zero outcomes remain in the event sample. Final and stage DNS,
normalized DNS, DNS importance rankings, DNS-derived risk/ENS statistics, and
method objectives and targets all use the selected definition. Only that
definition is displayed; run output and risk-curve axes name it explicitly.

Results and `Ref` files store `dnsMode` (`total` or `residual`). A reference
without this field is treated as total. A mismatched reference produces a
**NOTE** in CFS-only runs and disables its comparisons, including overlays and
risk differences. The private vulnerability extension also continues with a
NOTE and omits the comparison: its search maximizes mean or maximum DNS and
does not use a reference curve. EP and calibration stop with an error instead
of replacing an incompatible reference with a new baseline.
Calibration against observed total interruptions requires total
mode. To change mode, rerun the reference and the solutions under that mode;
renaming the metadata does not convert their consequences.

With a parallel copy of a radial line, either single-circuit outage leaves
the load connected. Losing both circuits is counted in residual mode because
the pre-event network had two supply connections. A radial cut combined with
the outage of an available generator inside the pocket is also counted.

With `cp.saveRef.DL = 1`, saving a reference replaces the system's default
`refDL_<model>.mat`; preserve the total-mode file separately if you still need
it after saving a residual reference. Reference saving is disabled by default.

For a **small-event DNS cutoff**, set `dnsCutoffMW` at the top of
`11_Post_processing/processCFSresults.m`. The default `0` disables filtering;
`0.05` reports event totals strictly below 50 kW as zero. Exactly 0.05 MW is
retained. The total is evaluated in MW before normalization, after the chosen
DNS definition. Individual bus contributions are not compared with the cutoff:
four buses losing 0.02 MW each still report 0.08 MW for the whole system.
Programmatic callers may override the local value with `cp.dnsCutoffMW`.

Whole-system and selected-area totals are filtered independently. Therefore,
separately filtered areas need not add up to the filtered whole-system total.
Events remain in the sample as zeros. Reported bus/event DNS, ENS, risk,
statistics, distribution comparisons and DNS importance lists use the filtered
values. With filtering enabled, each initiating branch receives the reported
event DNS, including any initial-dispatch shedding already in that total.
Physical trips, reserve records, raw cascade stages and worst-cascade
diagnostics retain their original values.

Results and newly generated references record `dnsCutoffMW`. Existing input
references are used as supplied and are not modified; generate simulation
references with the same cutoff when comparing results at a common reporting
resolution. Historical records retain their supplied resolution. In a
blackout-only comparison, events changed to zero leave the blackout-size
sample. Complete comparisons retain those zeros and still require linear
distance methods.

Saved DNS results retain every simulated outcome, including zero loss, in
both modes. For complete references, all comparison methods retain zeros on
both sides. A logarithmic DNS axis cannot display zero itself, but those
events remain in the exceedance-probability denominator. Older references
with zeros removed can be reconstructed from their original `Ref.numC` and
an explicit `Ref.zeroDNSOmitted = true` declaration. Euclidean scores with
this metadata may differ from older versions that removed simulation zeros
or failed to reconstruct reference zeros.

Historical blackout records, such as the WECC data, may contain only positive
DNS with no original event count. All distance methods, including the default
Wasserstein method, automatically compare positive-DNS simulation events
with historical blackouts, with output and figures labelled
**blackout events only**. This compares blackout sizes, not the probability
of a blackout. It does not remove safe outcomes from saved results or their
overall risk statistics. No additional settings or reference data are needed.
A complete reference remains complete even if all its outcomes are positive.
Overall mean/CVaR planning targets still require complete event samples.
A known count with unexplained missing values cannot
be repaired by assuming zeros; supply the complete reference or its verified
zero-omission metadata.

Calibration uses the available comparison scores. With a historical DNS
reference and only stored line-outage probabilities (as in WECC), the default
method calibrates DNS alone; the optional line-outage score is unavailable.
GA, Jaya and NSGA-II all support this case. NSGA-II also retains the line-outage
objective when the selected method and reference support it. Historical DNS
calibration fits blackout sizes; it cannot determine blackout frequency.
Candidates with no simulated blackouts retain an `Inf` score. If every
candidate has this score, the sampled events cannot establish a calibration
fit; consider simulating more events.

For a **log Wasserstein** comparison, set `logDNS = true` beside `distM = 7`
in `12_Function_difference/diffEstimation.m`. The default `false` retains the
linear comparison. Programmatic callers may override these local choices with
`cp.logDNS` and `cp.distM`; neither field is required in configuration files.
Log Wasserstein compares `log10(DNS)` values and reports distance in decades:
a tenfold shift of every blackout size has distance 1. Calibration minimizes
this unsigned distance. For Wasserstein, other workflows retain the existing
security sign based on mean DNS in its original units. Saved
`dnsMetrics.distance.logDNS` identifies the selected scale; DNS samples,
mean, CVaR, the full-support `dnsMetrics.wasserstein` diagnostic and
line-outage scores are unchanged.

The same flag also supports Euclidean (`distM = 4`) and area difference
(`distM = 6`). Log Euclidean interpolates CCDF probabilities on an evenly
spaced log10(DNS) axis, retaining the existing common-range comparison and
CCDF-based sign. Probabilities are not logged. Log area difference is the
reference mean log10(DNS) minus the simulation mean log10(DNS), or the log10
ratio of their geometric means. Calibration uses its absolute value; gaps
can cancel, so equal geometric means do not establish equal distributions.

Log mode requires strictly positive compared DNS values. It works with the
existing historical blackout-only comparison, including an `Inf` score when
there are no simulated blackouts. A complete comparison containing zero DNS
raises an error: use linear mode to retain those outcomes. No arbitrary floor
or additional zero removal is applied. Jensen-Shannon (`distM = 5`) requires
`logDNS = false`: it compares bin probabilities, and logarithmically spaced
DNS bins would be a separate modelling choice.

## Branch importance profiles

CFS and expansion-planning results contain `branchProfile.metrics`, a
table for **every assessed branch**, alongside the unchanged two-column
`lineDNSList` and `lineFreList`. The profile explains the existing ranking;
it does not change the ranking or the EP objective and selection rules.

| Column | Meaning |
|---|---|
| `BranchRow`, `FromBus`, `ToBus`, `Status` | Circuit identity within the assessed topology, including parallel and offline rows. |
| `DNSRank` | Position in the existing DNS importance list. Each initiating branch receives the scenario's full DNS. |
| `TripRank` | Position in the existing first-propagation-stage (stage 2) branch-trip list. This is not an all-stage overload count. |
| `InitiatingSamples` | Number of simulations whose initiating outage set includes this branch. |
| `MeanDNS_MW` | Average DNS in those simulations, including zero outcomes. Other initiating failures may also be present. |
| `FurtherTripPct` | Percentage of those simulations with at least one additional branch tripping after stage 1. Trips of any recorded cause count across the whole network. |

`NaN` in a rank means no entry in that importance list; `NaN` in a conditional
metric means no initiating samples. Neither implies that the branch is safe.
Ranks retain the original list order, including ties, before any EP candidate
filtering. These are descriptive sample statistics: repeated simulations count
separately, and the percentages are not annual probabilities. The conditional
mean times the initiating sample count reproduces the branch's DNS score. It
does not measure the benefit of reinforcing that branch.

`branchProfile.branch` retains the exact branch matrix used for that profile;
`simHours`, `zones` (`[]` means all zones), and `sampleCount` retain its scope.
The DNS scope matches the primary importance lists, which currently use all
zones even when displayed DNS is restricted to selected zones. Row numbers
must be read against this snapshot, not against a baseline or a later network.
The initial CFS profile describes the baseline; the EP profile describes the
selected network (the baseline if no expansion occurred). NSGA-II also stores
`branchProfileND` in the same order as `popND`, and the saved-results viewer
selects the matching profile when another plan is chosen.

Detailed text reporting (`cp.dispRe = 2`) shows the supporting profile for the
top DNS/trip-list entries directly below the overload importance list, before
the bus rankings. The printed table starts with `DNSRank` and omits `BranchRow`
and `Status`; each displayed column is explained on a separate line below it.
Brief reporting omits the profile. Saved results retain all columns.
The full table can be inspected or exported, for example:

```matlab
profile = cascades.res.cfsResults.branchProfile;
disp(profile.metrics)
writetable(profile.metrics,'branch_profile.csv')
```

Older files remain readable but do not automatically acquire these fields.
The profile does not distinguish direct load isolation from protection-driven
shedding, establish unmodelled backup supply, or assign a plan's benefit to
each selected line. Reserve and UFLS/UVLS indicators are outside this version.

## Geographical contingency sampling

Geographical sampling retains the initially drawn outage count. If the original starting line belongs to a group too small for that count, a replacement is selected from all eligible lines in sufficiently large connected groups, with probability proportional to each line's configured failure probability. A feasible original start and the existing neighbour-growth rule are unchanged. Common, category-based, component-specific and combined probability inputs remain supported. Sampling stops with a clear error if no initiating outage is possible or no eligible connected group can accommodate the drawn count. This relocation changes where outages occur; geographical inclusion frequencies are not the individual input failure probabilities.

## Scenario risk and empirical statistics

`Risk.totalRisk` sums component-probability products times mean consequences for distinct simulated contingency sets at each operating hour. Repeated draws of the same failed/derated component set contribute once; their consequences, including zeros and sampled derating severity, are averaged. Different operating hours remain separate. If random hour selection repeats the same hour, matching contingency sets across those draws are grouped under that same hour identity. This is a contribution from the scenarios covered, not an exhaustive or annualized expected-loss estimate: the existing products include only failed/derated components, and no hour weights or healthy-component factors are added. Event counts still count all simulation runs. Saved risk results without the new accounting marker are not used for risk-difference comparisons; rerun their scenarios to compare under the new rule. Empirical DNS distributions and planning mean/CVaR continue to retain all sampled outcomes.

## Calibration

`cp.selMethod = 2` enables calibration against reference DNS and/or branch-outage statistics. Calibration scales AC branch ratings and the selected branch-failure probabilities; HVDC transfer and reactive-power limits remain fixed. Use a reference compatible with the selected DNS definition and comparison method. Agreement with a calibration target does not by itself validate the model on independent observations.

## Interfaced studies

Supplied CentIv investments form part of the starting grid. With `cp.centCasIter = 1`, the first coupled iteration runs CFS only and later iterations enable Cascades EP. An initial grid without supplied investments requires an empty investment list from the coordinator. Returned investment lists must remain cumulative and consistent with the base network and line names. Standalone and interfaced execution use the same CFS and EP implementations; CentIv remains external to this repository.
