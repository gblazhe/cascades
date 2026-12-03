# Release notes

## 1.2.0 - 2026-11-26

Release contents updated on 2026-12-03.

### Calibration and reporting

- Enabled historical blackout-only DNS comparisons across the supported distance
  methods, including DNS-only calibration with NSGA-II.
- Added optional log10 DNS comparisons and an event-level DNS reporting cutoff;
  both retain the existing linear/unfiltered defaults.
- Limited selective Q-limit extension checks to mode 3 and resolved unsupported
  requests during input preparation, avoiding repeated notes during simulations.

### Frequency control

- During a generation deficit, the simulator reduces exports at single-bus
  external zones before shedding local demand. It identifies these zones on
  the original network. During a surplus, storage units already charging
  retain their charging power.
- Selected Option 1 for surplus control, retaining scheduled downward reserves,
  minimum-output treatment and the existing emergency fallback.
- Kept primary and secondary reserves separate in the default configuration;
  pooling remains available through `combReservs`.
- Preserved genuine reserve withdrawal and reactivation, unit shutdowns and
  peak product use across control actions. No automatic tertiary handover is
  assumed at a cascade stage or at simulation termination.
- Limited local droop response by available capability and assessed configured
  corrective actions before declaring collapse. Further refinement of
  participation and external-area identification remains deferred.
- Shared one settled-frequency estimate across each AC-synchronous area while
  retaining zonal restoration obligations and separate HVDC-connected areas.
- Reassigned reference buses after generator shutdown and retained the selected
  MATPOWER core in DC cascade power flows, correcting the IEEE118 DC crash.
- Corrected zone preparation without supplied dispatch and included
  negative-demand injections in surplus reduction within multi-bus zones.
- Preserved parent-island records when stable islands change order between
  cascade stages.
- Unified AC/DC overload correction in `overloadCorrection.m`. Optional
  bidirectional redispatch minimizes changes from the frequency-control
  allocation, respects network and reserve limits, and permits withdrawal of
  earlier response. Correction remains disabled by default; bounded numerical
  attempts retain the ordinary control result if correction fails.

### Test-system data

- Added the rebuilt 240-bus WECC case for DC studies, with corrected generation
  mapping, full-year demand and dispatch, historical blackout references, and
  documented calibration settings and source terms. Inputs use `System.m` and
  MAT files. Plotting helpers read separately retained calibration results.
- Reduced positive IEEE24 generator minimum outputs by 10% in all three input
  formats, from 1,036 MW to 932.4 MW in total. Zero minima are unchanged.
- Updated the maintainer-supplied IEEE118 and IEEE118_RRE reference files.

### Reserve requirements

- Added a four-row `reserveNeeds` table based on peak directional requirements,
  including unmet response and zero-requirement cases, with selectable empirical
  coverage (99% by default). Tertiary sizing assumes eventual full replacement.
- Retained balancing observations and product-use details for optional analysis,
  without a second automatically calculated reserve estimate.

### DC-to-AC conversion

- Enabled per-hour conversion of supplied DC dispatch in AC studies. The
  converter minimizes MW changes, transfers voltage setpoints, preserves demand
  and equipment limits, and checks the resulting AC power flow.
- Preserved source market profiles and DC simulations. AC-labelled dispatch
  bypasses conversion; unlabelled supplied dispatch retains the loader's DC
  assumption. A non-dispatchable schedule within 5 kW above its limit is
  clipped to that limit. Curtailment can reduce a unit's output below its
  hourly schedule when needed.
  Unsuccessful conversion retains the supplied DC setpoints and demand for
  the contingencies and identifies the affected hours in the results.
- Included the regenerated IEEE118_RRE AC reference supplied by the maintainer.

### Documentation and verification

- Organized documentation under `16_Documents`, with focused descriptions of
  frequency control, reserve requirements and DC-to-AC conversion.
- Expanded the public suite to 311 tests and provided analytical diagnostics,
  complete-network control studies and warmed performance comparisons.

## 1.1.0 - 2026-10-26

Changes since 1.0.0.

### Models and analysis

- Added a consistent choice of total or residual demand not served (DNS)
  across simulation, planning, calibration, reporting and interface priorities.
  Total DNS remains the default. Residual DNS changes consequence accounting,
  not the physical cascade or the assumed availability of backup supply.
- Corrected frequency-control reserve accounting, including emergency
  generating headroom, subsequent use of remaining procurement, and duplicate
  upward procurement after an excess-generation event.
- Corrected HVDC terminal-loss accounting in the DC cascade and strengthened
  voltage-limit and control-zone input checks.
- Corrected scenario-risk accounting so repeated contingency sets at the same
  operating hour contribute once, using their average consequence.
- Improved distribution comparisons, retaining known zero-loss outcomes and
  explicitly identifying historical comparisons limited to blackout events.

### Planning and integration

- Added mean-DNS/CVaR planning targets, strict list-planning budget limits and
  an optional shortlist strategy for comparing distinct reinforcements.
- Added supporting branch profiles and improved saved-plan reporting and replay.
- Improved investment exchange, priority mapping and contingency alignment in
  the CentIv interface. Standalone and interfaced execution share the same
  planning implementation.
- Corrected optimizer and calibration result handling, contingency eligibility,
  seasonal hour selection and geographical sampling feasibility. Geographical
  sampling preserves the drawn outage count and reports infeasible requests.

### Documentation and verification

- Updated the platform description and user manual, reorganized the README,
  and added configuration and testing guides.
- Added a standard BibTeX citation alongside the CFF metadata and removed the
  obsolete JOSS-paper files and release-dependent citation wording.
- Expanded the public verification suite to 202 tests, including analytical
  fixtures, larger networks, AC/DC controls and interface checks. Public tests
  require neither CentIv nor private saved input folders.

### Compatibility and interpretation

- Total DNS is the default; select residual DNS explicitly. Saved results
  cannot be reused under a different DNS definition. Unlabelled legacy results
  and references are interpreted as total DNS. Incompatible references stop
  planning and calibration; CFS omits the comparison with a note.
- Scenario-risk values and some complete-reference distribution scores can
  differ from 1.0.0. Recompute results when comparing these quantities across
  versions. Historical blackout-only Euclidean comparisons remain available;
  they describe blackout severity, not blackout frequency.
- Saving a reference replaces the model's default reference file. Preserve
  separately named copies when using more than one DNS definition.
- Shortlist strategy 4 is opt-in and requires retained initiating events
  (`contType = 1`). These events cover the original circuits; independent
  assessment of the final plan, including new-circuit outages, remains needed.
- National and hybrid frequency control require a positive `zoneCoeff`;
  `10` (10%) is recommended. Regional control also permits zero.
- Software verification and saved-input interface replay do not establish
  scientific validity, optimizer convergence or a live CentIv planning cycle.

## 1.0.0 - 2026-07-22

Initial tagged public release.
