# Release notes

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
