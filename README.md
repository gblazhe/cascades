# Cascades

Cascades is an open-source platform for power system security analysis and transmission expansion planning. It is intended for power system researchers and industry practitioners interested in stress-testing the security of current and future power grids. In particular, Cascades enables users to evaluate system behavior under a wide range of operating conditions and grid outage scenarios, thereby quantifying systemic responses. Through these analyses, Cascades can provide insights into the system’s susceptibility to cascading failures, identify vulnerabilities (such as transmission lines, transformers, and power plants), and evaluate existing or proposed grid expansion plans. Furthermore, it can also be used to assess the adequacy of dispatchable reserves, identify buses requiring additional voltage support due to frequent under- or over-voltage conditions, examine existing under-frequency and under-voltage load-shedding schemes, and evaluate component tripping thresholds. Finally, Cascades supports the evaluation of the system security implications of policy-driven generation expansion plans stemming from the energy transition.

## Contents
- [Description](#description)
- [Installation](#installation)
- [Usage](#usage)
- [Testing](#testing)
- [Example power systems](#example-power-systems)
- [How to contribute](#how-to-contribute)
- [Contributors](#contributors)
- [To cite](#to-cite)
- [Disclaimer](#disclaimer)
- [License](#license)

## Description
The open-source Cascades repository contains:
- Cascading failure simulation (CFS) model;
- Transmission system expansion planning (EP) method;
- Method for calibration of the CFS model (MC).

References to the power system vulnerability (SV) method are retained in the configuration and orchestration scripts, but its implementation is not included in this open-source repository. The CFS model is the core of the platform, and the included EP and MC methods use the CFS to evaluate their objectives. A detailed description of the models and methods, with example results, is provided in the [Cascades platform description](16_Documentation/Cascades_Platform_Description_v5.pdf).

### Cascading failure simulation (CFS) model
The model simulates the evolution of cascading failures in a power system following initial contingencies. It is characterized by the following functions:
- Simulates failure scenarios which may trigger a cascading event;
- Identifies if there is an island operation in the system;
- Deploys generating reserves to restore the power generation/consumption balance in the case of a power imbalance in the system or the islands generated;
- Uses on-load tap changers (OLTC) for voltage control;
- Performs under-frequency load shedding and, in AC simulations, under-voltage load shedding when the corresponding thresholds are crossed;
- Identifies blackout conditions in island operation when the power imbalance in the island is so large that it causes frequency instability;
- Computes the load flow change on the transmission lines using power flow methods;
- Disconnects lines/transformers when line rating is reached;
- The CFS is performed for either 1) a [single-zone system](https://www.sciencedirect.com/science/article/pii/S0378779621006660) or 2) a [multi-zonal system](https://ietresearch.onlinelibrary.wiley.com/doi/full/10.1049/gtd2.12565).

The model provides various system security metrics, including demand not served (DNS), risk curves, cascading failure risk, cascade stages, branch outage and overload frequencies, branch impacts on cascade development, AC voltage violations, and reserve utilization.

Two cascading failure simulation (CFS) models are currently available:
- AC model - uses MATPOWER for AC power flow and AC OPF. Stochastic options are available for branch tripping and hidden failures.
- DC model - uses MATPOWER for DC power flow and DC OPF. Stochastic options are available for branch tripping and hidden failures.

A placeholder for a future stochastic AC model is retained in [`03_CFS_model_AC_stochastic`](03_CFS_model_AC_stochastic), but this model is not implemented and `ACsto` cannot be run from this repository.

## Installation
A detailed description of how to set up the code, structure input data, and use Cascades is provided in the [User Manual](16_Documentation/Cascades_User_Manual_v1.pdf).
The current geographical-sampling and scenario-risk accounting rules are documented in [Testing](#testing) below; the PDF manual and platform description have not yet incorporated these updates.

### MATLAB
Cascades was developed using MATLAB releases R2016a through R2025b. However, it has not been verified whether the latest code updates remain compatible with older MATLAB releases. Therefore, we recommend MATLAB R2024a–R2025b.

### MATPOWER
Cascades relies on MATPOWER for PF and OPF. MATPOWER is an open-source platform for PF and OPF analyses, among others. Before starting with Cascades, download it from the [MATPOWER website](https://matpower.org/) and install it on your PC (the installation allows adding paths to MATLAB). Cascades works with both MATPOWER versions 7 and 8. However, our tests show that the execution speed is significantly better with version 7. Nevertheless, Cascades can be set to use the legacy code when using version 8. This means that although version 8 is installed, the model will use version 7 functionalities. In [`configStandAlone.m`](configStandAlone.m) and [`configNexuse.m`](configNexuse.m), the user can set the MATPOWER settings. Please note that slight inconsistencies may occur when using different versions of MATPOWER/MATLAB. Usually, there is nothing noticeable. However, if you notice something, we encourage you to investigate and contact us with your findings.

### OPTI
[OPTI](https://github.com/jonathancurrie/OPTI) is optional. It allows you to solve the OPF using other solvers, such as IPOPT, in addition to the default MIPS solver. Our analyses show that in certain edge cases, `IPOPT` can perform better. Cascades supports `MIPS`, `FMINCON`, `IPOPT`, `KNITRO`, `MINOPF`, and `TRALM` for AC OPF, and `MIPS`, `IPOPT`, `GUROBI`, `CLP`, `CPLEX`, `MOSEK`, and `BPMPD` for DC OPF. `TRALM` requires the optional TSPOPF package. The user can select the preferred solver. Then, the code checks if the item is available and, if not, proceeds to the next available item on the list above. Note, you need to have the installation/licenses for these solvers in order to use them. For more details, see [`runSolvACOPF.m`](02_CFS_model_AC_&_DC/AC/runSolvACOPF.m) and [`runSolvDCOPF.m`](02_CFS_model_AC_&_DC/DC/runSolvDCOPF.m) for AC and DC simulations, respectively.

### Quick start

1. Download or clone this repository and open its root folder as the current folder in MATLAB.
2. Install MATPOWER and ensure that it is available on the MATLAB path. Cascades supports MATPOWER versions 7 and 8.
3. Open [`runCascades.m`](runCascades.m), set `runType = 2`, and retain `datSour = 1` to use the supplied local data.
4. Confirm that [`configStandAlone.m`](configStandAlone.m) selects `IEEE118`, which is the default and recommended starting example power system, and click **Run** in `runCascades.m`.

This short example executes the contingencies and simulation hour defined in [`configSampleRun.m`](configSampleRun.m). Use the [automated verification suite](#testing) to check the installation objectively. Detailed configuration and data-format instructions are provided in the [User Manual](16_Documentation/Cascades_User_Manual_v1.pdf).

## Usage

### Standalone
In a standalone mode, Cascades is executed via the runCascades.m script. The script contains several flags, allowing the user to choose: 1) the execution type (full or test mode) and 2) the data source (local files or MySQL). Hybrid local/database input is not implemented and stops with a descriptive error. The full execution of Cascades allows the user to configure the model run through the configStandAlone.m script, which serves as a configurator. The script allows the user to select from the various run options available to the model. The user can run the AC or DC CFS model and select the included expansion-planning or calibration methods. The user must select the system to run by typing the name of the folder containing the input data. The script provides a detailed description of all the input parameters. Therefore, read them carefully. If there is an inconsistency between the selected parameters and the available data, the model will provide a warning or a descriptive error with accompanying instructions. The test mode enables users to add a set of contingencies for a specific loading condition and observe their impact.

### Interfaced
Besides the standalone version, Cascades can be run in an interfaced mode, where data is exchanged with other models, as demonstrated in [Nexus-e](https://www.sciencedirect.com/science/article/pii/S030626192101463X). In this mode, the link is established through the wrapper class [`CascadesModule.m`](01_Run_models_&_methods/CascadesModule.m). The model run is configured via the [`configNexuse.m`](configNexuse.m) script.

Standalone and interfaced runs use the same CFS and expansion-planning functions; CentIv remains external to this repository. Supplied CentIv investments form part of the starting grid. With `cp.centCasIter = 1`, the wrapper runs a CFS-only first CentIv iteration and enables Cascades EP on subsequent iterations. With coupled iteration disabled, `cp.selMethod` controls EP normally. If a coupled study requires an initial grid without new investments, its coordinator must supply an empty investment list.

### Optional shortlist for list-based expansion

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
defaults to 5 only in strategy 4. The shipped study configuration is not
automatically switched to the new strategy.

### DNS definition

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

New results and `Ref` files store `dnsMode` (`total` or `residual`). A reference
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

### Branch importance profiles

New CFS and expansion-planning results contain `branchProfile.metrics`, a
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
top DNS/trip-list entries after the importance lists. Brief reporting omits it.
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

## Testing
The automated verification suite is provided in [`15_Test/runCascadesTests.m`](15_Test/runCascadesTests.m). Open this file in MATLAB and click **Run** to execute all tests. A successful run reports `201 passed, 0 failed, 0 incomplete`.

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
The suite uses the frozen [`Test_Fixture`](10_Power_system/Test_Fixture/README.md), analytical small networks and MATPOWER's bundled `case9`, `case39` and `case118`. `Test_Fixture` is reserved for automated testing and should not be modified for a study or used as a template for other power systems.

The public suite does not require CentIv or the private vulnerability implementation. It tests interface contracts with local fixtures and public result display with a small result structure. Private vulnerability checks are maintained and run separately in the ignored vulnerability folder, with their own summary.

Shortlist checks can run separately with `results = runtests('15_Test/testListEPShortlist.m'); assertSuccess(results)`. They cover candidate diversity and limits, fractional/tied tails, normalized DNS, interconnector exclusions, affordability, exact circuit mappings, both risk policies, successive AC expansion steps, DC execution and unchanged legacy strategies. These verify behaviour, not global optimality or improvement on every study.

Test scratch files and relative reporting outputs use unique system temporary folders and are removed automatically. Tests do not require write access to the checkout. Tests that exercise plotting still require MATLAB graphics support.

The iterative UFLS checks can also run independently without graphics or MATPOWER: `results = runtests('15_Test/testIterativeUFLS.m'); assertSuccess(results)`. They use a temporary copy of `performUFLS.m` with only the function name and method selector changed; the production default remains stepwise UFLS.

The analytical AC/DC checks and larger-network replays can run without graphics using `results = runtests({'15_Test/testCFSCore.m','15_Test/testCFSBenchmarks.m'}); assertSuccess(results)`, with MATPOWER on the path. They cover islanding, reserve shortfalls, successive protection trips, AC voltage shedding, failed/recovered AC power flows and event-order independence. Missing benchmark thermal ratings use explicitly synthetic test-only limits; these tests do not establish real-network resilience.

Corrective OPF checks run separately with `results = runtests('15_Test/testCorrectiveOPF.m'); assertSuccess(results)`. They cover zonal dispatch and shedding, procured reserve accounting, the 200 mHz threshold and reserve carryover across stages, failed-correction fallback, complete AC/DC cascades, and 39/118-bus dispatch with independent nodal power-balance checks. They use real MATPOWER solvers and require no figures or saved outputs.

Inter-zone reserve checks run with `results = runtests('15_Test/testInterzoneReserves.m'); assertSuccess(results)`. They cover national/hybrid control, unavailable or exhausted donors, tie limits, successive stages and operation without procured reserves. The 39/118-bus checks use synthetic high line ratings to isolate reserve accounting from congestion.

Protection and mixed-link checks run with `results = runtests('15_Test/testProtectionMixedLinks.m'); assertSuccess(results)`. They cover seeded tripping, hidden failures, island caching, converter limits and losses, repeated PF/OPF calls, and synthetic HVDC additions to case39/case118. `cfsAC` includes AC line losses and configured HVDC losses; `cfsDC` uses the DC approximation for the AC network, omitting AC line losses while retaining configured HVDC losses. HVDC losses are represented by MATPOWER's terminal-transfer model, without detailed converter dynamics.

Sampling and risk checks run with `results = runtests('15_Test/testSamplingRisk.m'); assertSuccess(results)`. They cover conditional sampling probabilities, generator derating distributions, hour/list alignment, distinct-scenario risk and empirical mean/CVaR, including case39/case118 sampling.

Additional sampling checks run with `results = runtests('15_Test/testSamplingPaths.m'); assertSuccess(results)`. They cover generator size/type fallbacks, branch probability mapping, geographical eligibility and connectivity, and seasonal calendar-day peaks. Seasonal random draws exclude the selected peaks so that duplicate replacement does not change the seasonal allocation.

Geographical feasibility checks run with `results = runtests('15_Test/testGeographicalFeasibility.m'); assertSuccess(results)`. Geographical sampling retains the initially drawn outage count. If the original starting line belongs to a group too small for that count, a replacement is selected from all eligible lines in sufficiently large connected groups, with probability proportional to each line's configured failure probability. A feasible original start and the existing neighbour-growth rule are unchanged. Common, category-based, component-specific and combined probability inputs remain supported. Sampling stops with a clear error if no initiating outage is possible or no eligible connected group can accommodate the drawn count. This relocation changes where outages occur; geographical inclusion frequencies are not the individual input failure probabilities.

`Risk.totalRisk` sums component-probability products times mean consequences for distinct simulated contingency sets at each operating hour. Repeated draws of the same failed/derated component set contribute once; their consequences, including zeros and sampled derating severity, are averaged. Different operating hours remain separate. If random hour selection repeats the same hour, matching contingency sets across those draws are grouped under that same hour identity. This is a contribution from the scenarios covered, not an exhaustive or annualized expected-loss estimate: the existing products include only failed/derated components, and no hour weights or healthy-component factors are added. Event counts still count all simulation runs. Saved risk results without the new accounting marker are not used for risk-difference comparisons; rerun their scenarios to compare under the new rule. Empirical DNS distributions and planning mean/CVaR continue to retain all sampled outcomes.

For a generation shortfall, supplied upward reserves constrain dispatch below 200 mHz. At or above 200 mHz, physical headroom is available; subsequent stages below the threshold return to the unused procured reserves. Emergency use consumes procured primary/secondary reserves first, then tertiary reserves, before unprocured headroom. With no reserve schedule, available headroom is used throughout.

Planning and calibration checks run with `results = runtests('15_Test/testPlanningCalibration.m'); assertSuccess(results)`. They cover tournament selection, crossover pairs, calibration probability vectors and bounds, saved ratings, optimizer output alignment, analytical case9 workflows, and expanded case39/case118 topology replay. Jaya and NSGA-II suppress progress figures when `cp.dispRe = 0`. Calibration keeps HVDC transfer/reactive limits fixed; it scales the AC rating columns and calibrates the configured branch-failure probabilities. These checks verify software behavior, not a fit to observed blackout data or global optimizer convergence.

Platform consistency checks run with `results = runtests('15_Test/testPlatformConsistency.m'); assertSuccess(results)`. They verify that system inputs, reference results and probability tables come from the selected folder even when other folders contain files with the same names. They also cover saving retained contingency lists, standalone AC/DC execution, temporary MAT-file round trips on case9/case39/case118, and selection of another saved NSGA-II expansion plan. The latter keeps branch topology, tripping ratings and summary metrics aligned. Spreadsheet tests use XLSX; ODS and live database access are not covered by the automated suite.

## Example power systems
In the Cascades repository (under [`10_Power_system`](10_Power_system)), we store several example power systems, including IEEE24, IEEE39, IEEE118, IEEE118\_RRE, IEEE300, and PEGASE. The IEEE118 case contains the most complete example dataset and is therefore recommended as a starting point for new users. It can also serve as a template for formatting project-specific datasets. The IEEE118\_RRE is a highly modified version of the IEEE118 system. It comprises a diverse range of dispatchable and non-dispatchable power sources. Additionally, the dispatch is provided in the [`System.xlsx`](10_Power_system/IEEE118_RRE/System.xlsx) file, allowing Cascades to use it without running the OPF. The dispatch is produced with an electricity market model, after which a re-dispatch is executed to produce an N-secure power grid. A detailed description is provided for both IEEE118 versions in their respective folders. Cascades has been used on real systems; however, because these datasets are subject to nondisclosure agreements, they cannot be open-sourced.

## How to contribute
Contributions, bug reports, feature requests, and questions are welcome.

### Reporting issues and requesting features
Use the [GitLab issue tracker](https://gitlab.com/gblazhe/cascades/-/issues) to report a problem or propose a feature. Before opening an issue, check whether a related issue already exists. For a problem report, include the Cascades commit or version, MATLAB and MATPOWER versions, the selected model and example power system, steps that reproduce the problem, the complete error message, and the expected and observed behavior. Do not attach confidential power-system data.

### Contributing code
For a substantial change, begin with an issue so that its scope and intended behavior can be discussed. [Fork the repository](https://docs.gitlab.com/user/project/repository/forking_workflow/), create a focused branch from the latest `main` branch, and make the proposed changes. Before opening a merge request, run the [automated verification suite](#testing). Submit the change through a [GitLab merge request](https://gitlab.com/gblazhe/cascades/-/merge_requests) and include a short description of the change and the test result.

### Support
For installation and usage questions, use the [GitLab issue tracker](https://gitlab.com/gblazhe/cascades/-/issues) so that answers can help other users. For matters that should not be discussed publicly, contact the project team listed under [Contact](#contact). Support is provided on a best-effort basis, without a guaranteed response time.

## Contributors
The public repository was created from a private development repository. Contributions predating the public commit history are documented below and in the source-file headers.

### Authors

- Blazhe Gjorgiev — lead developer and maintainer
- Andrej Stankovski — developer
- Giovanni Sansavini — scientific contributor

### Additional contributors

- Behnam Akbari
- Bing Li
- Joe Wengler
- Alexander David

Additional contributors are also acknowledged in individual functions and scripts, where their specific contributions are indicated.

### Contact

- Blazhe Gjorgiev, gblazhe@ethz.ch
- Andrej Stankovski, andrejst@ethz.ch
- Giovanni Sansavini, sansavig@ethz.ch

## To cite
Machine-readable citation metadata for Cascades are provided in [`CITATION.cff`](CITATION.cff). The current software version and release date are recorded there. An archival DOI will be added after the JOSS-reviewed release is created.

Please cite one or more of the following papers:

- Gjorgiev, B., & Sansavini, G. (2022). Identifying and assessing power system vulnerabilities to transmission asset outages via cascading failure analysis. Reliability Engineering & System Safety, vol. 217. [available here](https://www.sciencedirect.com/science/article/pii/S0951832021005834)

- Gjorgiev, B., David, A. E., & Sansavini, G. (2022). Cascade-risk-informed transmission expansion planning of AC electric power systems. Electric Power Systems Research, vol. 204. [available here](https://www.sciencedirect.com/science/article/pii/S0378779621006660)

- Stankovski, A., Gjorgiev, B., & Sansavini, G. (2022). Multi‐zonal method for cascading failure analyses in large interconnected power systems. IET Generation, Transmission & Distribution, vol. 16. [available here](https://ietresearch.onlinelibrary.wiley.com/doi/full/10.1049/gtd2.12565)

- Raycheva, E., Gjorgiev, B., Hug, G., Sansavini, G., & Schaffner, C. (2023). Risk-informed coordinated generation and transmission system expansion planning: A net-zero scenario of Switzerland in the European context. Energy, vol. 280. [available here](https://www.sciencedirect.com/science/article/pii/S0360544223014846)

- Gjorgiev, B., Garrison, J. B., Han, X., Landis, F., van Nieuwkoop, R., Raycheva, E., Schwarz, M., Yan, X., Demiray, T., Hug, G., Sansavini, G., & Schaffner, C. (2022). Nexus-e: a platform of interfaced high-resolution models for energy-economic assessments of future electricity systems. Applied Energy, vol. 307. [available here](https://www.sciencedirect.com/science/article/pii/S030626192101463X)

## Disclaimer
The Cascades platform and its associated scripts are provided under an open-source license. The developers and contributors do not guarantee the accuracy, completeness, or suitability of the software for any specific purpose. Users are responsible for verifying results, validating outputs, and ensuring appropriate application of the platform. Neither the project owners nor contributors can be held liable for errors, misinterpretations, or any consequences arising from the use or misuse of this software.

## License
This project is licensed under the [Apache License 2.0](LICENSE).

