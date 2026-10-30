# Configuration and interpretation guide

This guide describes study choices and the interpretation of Cascades results. Set the parameters in [`configStandAlone.m`](../configStandAlone.m) or [`configNexuse.m`](../configNexuse.m); their comments describe the full set of options. The [user manual](Cascades_User_Manual_v1.pdf) covers input formats and the [platform description](Cascades_Platform_Description_v5.pdf) explains the models and methods. This guide provides detailed settings and interpretation guidance alongside those documents.

## Operating conditions and cascade controls

A study combines a grid model with selected operating hours and initiating contingencies. `cp.nH` and `cp.nC` set the numbers of hours and events per hour; `cp.hourSel` and `cp.contSel` select how they are obtained. Supplied dispatch and reserves can be used instead of calculating them within Cascades. Choose these settings to match the study question and available data.

National and hybrid frequency control currently require a positive `cp.zoneCoeff`; the recommended value is `10` (10%). Regional control also supports zero.

When demand exceeds generation, frequency falls and generators must increase output. For a frequency drop of less than 200 mHz, this increase is limited to the available procured reserves. At a drop of 200 mHz or more (49.8 Hz or lower in a 50 Hz system), all available generating headroom can be used. Emergency dispatch consumes procured primary/secondary reserves first, then tertiary reserves, before unprocured headroom. If a later stage has a smaller frequency drop, only the unused procured reserves are available again. Without a reserve schedule, available headroom is used throughout. Excess generation is handled separately by reducing generation; it does not trigger an increase in output.

`cfsAC` includes AC line losses and configured HVDC losses; `cfsDC` uses the DC approximation for the AC network, omitting AC line losses while retaining configured HVDC losses. HVDC losses are represented by MATPOWER's terminal-transfer model, without detailed converter dynamics.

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

Saved DNS results retain every simulated outcome, including zero loss, in
both modes. For complete references, all comparison methods retain zeros on
both sides. A logarithmic DNS axis cannot display zero itself, but those
events remain in the exceedance-probability denominator. Older references
with zeros removed can be reconstructed from their original `Ref.numC` and
an explicit `Ref.zeroDNSOmitted = true` declaration. Euclidean scores with
this metadata may differ from older versions that removed simulation zeros
or failed to reconstruct reference zeros.

Historical blackout records, such as the WECC data, may contain only positive
DNS with no original event count. The existing Euclidean method
(`cp.distM = 4`) supports this comparison: it uses positive-DNS simulation
events and historical blackouts, with output and figures labelled
**blackout events only**. This compares blackout sizes, not the probability
of a blackout. It does not remove safe outcomes from saved results or their
overall risk statistics. Mean/CVaR targets and methods 5-7 still require
complete event counts. A known count with unexplained missing values cannot
be repaired by assuming zeros; supply the complete reference or its verified
zero-omission metadata.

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
