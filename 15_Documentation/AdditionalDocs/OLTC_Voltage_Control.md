# OLTC Voltage Control

This document describes the optional on-load tap changer (OLTC) voltage-control
model added to the AC cascading-failure workflow in Cascades. The code is
original Cascades code, developed with the help of Codex. No external OLTC code
was copied into the project.

The implementation is intended for quasi-static cascading-failure simulations.
It wraps the AC power-flow call with a discrete tap-control loop that uses MATPOWER's existing transformer tap
ratio model [1], [2].

## Scope

The OLTC model has three purposes:

- preserve the original Cascades behavior when OLTC is disabled;
- allow local transformer voltage regulation during AC power-flow simulations;
- support an optional voltage-stability blocking rule for stressed source-side
  conditions.

The implementation is intentionally non-intrusive. With `cp.oltc.enable = 0`,
the AC PF wrapper follows the normal MATPOWER path and no tap-control action is
performed. DC cascading simulations do not use OLTC voltage regulation.

## Branch Format

The OLTC fields are stored directly in `mpc.branch`, after the existing
Cascades AC/DC branch columns. This keeps transformer control data attached to
the branch row during island extraction, AC/DC branch splitting, and AC/DC branch
joining.

| Column | Field | Meaning |
| --- | --- | --- |
| 41 | `OLTC_ENABLED` | 1 if OLTC control is active for the branch |
| 42 | `OLTC_REG_BUS` | regulated bus number |
| 43 | `OLTC_V_SET` | regulated voltage setpoint in p.u. |
| 44 | `OLTC_DEADBAND` | voltage deadband in p.u. |
| 45 | `OLTC_TAP_STEP` | discrete tap step in p.u. ratio |
| 46 | `OLTC_TAP_MIN` | minimum tap ratio |
| 47 | `OLTC_TAP_MAX` | maximum tap ratio |
| 48 | `OLTC_DVDTAP` | local voltage sensitivity to tap movement |
| 49 | `OLTC_TAP_MOVES` | cumulative tap moves in the current simulation state |
| 50 | `OLTC_LAST_MOVE` | last tap move direction, -1, 0, or 1 |

Input MATPOWER cases are not required to include these columns. Missing branch
columns are initialized to zero by `MPTool.ensureBranchColumns()`. This is the
same style used elsewhere in Cascades for optional extended data.

MATPOWER itself defines transformer off-nominal tap ratios in branch column 9,
`TAP`, and branch flow outputs in columns 14-17 [1], [3]. Cascades therefore
uses `TAP` as the physical variable changed by the OLTC controller, while the
new columns store controller metadata and diagnostics.

## Minimum Data

The minimum data for the default inferred model are:

- branch endpoints, status, and `TAP`;
- bus numbers and voltage magnitudes;
- bus base-kV values, if lower-voltage-side regulated-bus inference is used;
- bus `VMIN` values, if HV-side tap blocking is enabled.

If explicit OLTC data are available, they should be stored directly in the
branch columns listed above. If no explicit OLTC data are available, the default
candidate rule treats in-service AC branches with non-unit tap ratios as
possible OLTC transformers. This is a practical approximation for public test
systems where fixed off-nominal transformer ratios and controllable OLTCs are
not always distinguished.

`10_Power_system/IEEE118_RRE/System.xlsx` provides an example of the extended
format. The in-service non-unit tap transformers are marked as illustrative OLTC
rows. These rows are useful for testing and demonstration, but they should not
be interpreted as verified utility OLTC data.

## Default Configuration

The main config files define the experiment switches:

```matlab
cp.oltc.enable = 0;
cp.oltc.mode = 'limited';
cp.oltc.maxSteps = 2;
cp.oltc.maxPfCalls = Inf;
cp.oltc.diagnostics = 'summary';
cp.oltc.candidateMode = 'tap_nonunit';
cp.oltc.regBusMode = 'lower_voltage';
cp.oltc.vSetMode = 'initial_voltage';
cp.oltc.useSensitivity = 1;
cp.oltc.minAbsDvdTap = 1e-4;
cp.oltc.disableWeakSensitivity = 1;
cp.oltc.strictProvidedSensitivity = 0;
cp.oltc.useFallbackSensitivity = 1;
cp.oltc.blockLowHvRaise = 0;
```

`typicalValues.oltcValues()` stores engineering defaults used only when
transformer-specific OLTC data are missing:

```matlab
deadband = 0.015;
tapStep  = 0.00625;
tapMin   = 0.90;
tapMax   = 1.10;
```

These are default study values, not universal utility settings. Real OLTC
deadbands, tap ranges, delays, blocking rules, and regulated buses are
substation- and operator-specific.

## Initialization

`OLTCControl.initialize()` is called in `cfsAC`, after the initial AC operating
point has been prepared and before the contingency loop begins. This is the
needed because some OLTC data depend on the solved pre-contingency
state, not only on the static input case.

The initialization step:

- extends the branch matrix if optional columns are missing;
- identifies candidate OLTC branches;
- fills missing tap-control defaults;
- assigns a regulated bus if `OLTC_REG_BUS` is missing;
- assigns a voltage setpoint if `OLTC_V_SET` is missing;
- estimates `OLTC_DVDTAP` when possible;
- flags or disables weak inferred candidates according to the configuration.

No tap movement is performed during initialization. Actual tap control is
performed later inside `MPTool.runPF()` during AC PF calls in the cascade loop.

With `cp.oltc.vSetMode = 'initial_voltage'`, the solved pre-contingency voltage
at the regulated bus becomes the OLTC setpoint. This avoids artificial tap
movement in the base case when no explicit regulator setpoints are provided.

## Control Method

MATPOWER's standard power flow solves the algebraic power-flow equations and
does not automatically update transformer taps to enforce voltage or flow limits
[2]. The Cascades OLTC model adds this missing control action outside the solver:

1. solve an AC PF;
2. read each enabled transformer's regulated-bus voltage `Vreg`;
3. compare `Vreg` with the setpoint `Vset`;
4. if the voltage is outside the deadband, move the tap by one discrete step in
   the direction expected to reduce the voltage error;
5. enforce tap limits;
6. rerun AC PF if at least one tap moved and the selected control mode allows
   another PF call.

The tap-move direction is computed from the local sensitivity `OLTC_DVDTAP`:

```text
move   = sign((Vset - Vreg) * OLTC_DVDTAP)
newTap = min(max(oldTap + move * OLTC_TAP_STEP, OLTC_TAP_MIN), OLTC_TAP_MAX)
```

`OLTC_DVDTAP` is estimated by finite difference around the solved initial
operating point when possible. This avoids relying on a universal tap-sign
convention across transformer orientations. If the finite-difference PF fails,
or if a kept weak candidate has exactly zero sensitivity, a side-based fallback
direction can be used when `cp.oltc.useFallbackSensitivity = 1`.

This is a quasi-static approximation of local OLTC action. It represents the
slow voltage-control mechanism that is important in long-term voltage stability
studies [4]. Note, it is not meant to simulate the physical relay timer, mechanical
operation time, measurement filtering, or detailed
parallel-transformer coordination.

## Deadband

The deadband is the no-action interval around the voltage setpoint. In
Cascades, `OLTC_DEADBAND` is interpreted as a half-band:

```text
abs(Vset - Vreg) <= OLTC_DEADBAND  ->  no tap movement
abs(Vset - Vreg) >  OLTC_DEADBAND  ->  tap movement may be requested
```

For example, if `Vset = 1.00` p.u. and `OLTC_DEADBAND = 0.015` p.u., no tap
movement is requested while the regulated voltage remains between 0.985 p.u.
and 1.015 p.u.

The deadband is a controller setting, not a network security limit. It is used
to avoid unnecessary tap operations, hunting between adjacent tap positions, and
mechanical wear caused by small voltage fluctuations. If real regulator settings
are available, they should replace the default value.

## Bus Voltage Limits

Bus `VMIN` and `VMAX` are network acceptability or security limits. They are not
the same as the OLTC deadband.

The present implementation keeps these roles separate:

- `OLTC_DEADBAND` decides whether a local tap move is requested;
- `VMIN` and `VMAX` are checked by the existing Cascades voltage-violation
  logic after AC PF;
- MATPOWER AC PF does not enforce `VMIN` or `VMAX` as constraints [2].

The model does not use `VMIN` or `VMAX` as emergency commands to force tap
movement. That would make the transformer a corrective emergency device rather
than a normal local voltage regulator. Instead, if a regulated bus is below
`VMIN` and also outside the OLTC deadband, the ordinary deadband rule can request
a tap move. If a different bus violates `VMIN` or `VMAX` but is not a regulated
bus of an enabled OLTC, that voltage violation does not directly request a tap
movement.

## HV-Side Tap Blocking

`cp.oltc.blockLowHvRaise` enables an optional blocking overlay. This is not a
replacement for normal OLTC regulation. The normal deadband controller first
requests a tap move; the blocking rule can only withhold a voltage-raising
request under weak source-side conditions.

The implemented rule is:

```text
if Vreg < Vset - OLTC_DEADBAND
and HV-side voltage < HV-side bus VMIN
then block this tap-raise attempt
```

Only tap moves that would raise the regulated-side voltage can be blocked.
Voltage-lowering tap moves are not blocked. Mechanical tap limits are checked
before the blocking rule, so saturated taps are ignored in the usual way and are
not counted as blocked attempts.

The blocking threshold is the `VMIN` value of the inferred high-voltage-side bus.
If this value is missing or invalid, blocking is not applied for that tap
attempt. This avoids introducing a hidden universal voltage threshold.

The rationale is long-term voltage stability. Raising the regulated/load-side
voltage can restore load demand and increase the reactive-power burden seen from
the transmission side. In a stressed system, this can worsen source-side voltage
depression. Capitanescu et al. [5] describe a system protection scheme for the RTE
system in which distributed controllers monitor transmission voltages, block tap
changers, and shed load in zones; they also report that RTE already used
blocking/locking actions on HV/MV and EHV/HV transformers under low-voltage
condition. In [6], also an emergency tap-changer blocking as a
long-term voltage-instability countermeasure is described.

The Cascades rule is a simplified local proxy for this operational idea. Neverhteless, it is grounded in documented voltage-stability
practice.

## Control Modes

`cp.oltc.enable` is the global switch. If it is zero, OLTC control is disabled.

When OLTC is enabled, `cp.oltc.mode` controls how much tap action is allowed in
one AC PF wrapper call:

- `one_step`: one simultaneous tap step and one correction PF;
- `limited`: repeat up to `cp.oltc.maxSteps`;
- `settle`: repeat up to `cp.oltc.maxSettleSteps` or until no tap moves.

`cp.oltc.maxPfCalls` is a hard cap on AC PF calls inside one wrapper call. The
default is `Inf`, so the selected mode defines the full iteration limit. For the
default `limited` mode with `maxSteps = 2`, this means one base PF and up to two
correction PF calls.

`maxPfCalls = 2` is a faster approximation: one base PF, one simultaneous tap
batch, and one correction PF. IEEE300 testing showed a modest runtime reduction
but also changes in some cascade outcomes. It should be treated as a
speed/fidelity sensitivity, not as the default fidelity-preserving setting.

## Candidate and Sensitivity Options

`cp.oltc.candidateMode` controls how candidate transformers are selected when
explicit `OLTC_ENABLED` flags are not available:

- `provided_columns`: use only input rows with `OLTC_ENABLED = 1`;
- `tap_nonunit`: use provided rows plus in-service AC rows with non-unit `TAP`;
- `diff_basekv`: use provided rows plus branches with different endpoint base
  kV;
- `tap_nonunit_and_diff_basekv`: require both non-unit `TAP` and different base
  kV unless the row is explicitly provided.

`cp.oltc.regBusMode = 'lower_voltage'` uses the lower-voltage side as the
regulated bus when `OLTC_REG_BUS` is missing. This is a practical default for
many transmission-to-subtransmission or transmission-to-distribution
transformers. It is still an inference rule, not verified data. When both sides
have the same or unknown voltage level, `T_BUS` is used as a stable convention.

The sensitivity-related options are:

- `useSensitivity = 1`: estimate missing `OLTC_DVDTAP` by finite difference;
- `useSensitivity = 0`: rely on provided `OLTC_DVDTAP` or fallback;
- `disableWeakSensitivity = 1`: disable weak inferred candidates;
- `disableWeakSensitivity = 0`: keep weak candidates enabled if a direction is
  available;
- `strictProvidedSensitivity = 0`: flag weak provided OLTCs but keep them
  enabled;
- `strictProvidedSensitivity = 1`: apply the weak-candidate disabling rule to
  provided OLTCs when `disableWeakSensitivity = 1`;
- `useFallbackSensitivity = 1`: use a side-based direction only when no usable
  finite-difference or provided direction is available;
- `useFallbackSensitivity = 0`: do not assign a fallback direction.

Weak inferred candidates often occur because public test systems include fixed
off-nominal ratios that look like controllable transformers but do not produce a
useful local voltage response in the solved operating point.

## Diagnostics

When OLTC is enabled, Cascades can store OLTC diagnostics in
`cfsResults.oltcDiagnostics`. The field is also present and empty when OLTC
diagnostics are not produced, which keeps downstream post-processing simpler.

The storage mode is controlled by `cp.oltc.diagnostics`:

- `off`: store `cfsResults.oltcDiagnostics = []`;
- `summary`: store compact production diagnostics;
- `detailed`: store compact diagnostics plus per-contingency and event-level
  data for validation.

The compact summary includes candidate counts, regulated buses, tap-move totals,
tap moves by hour, moved branches, and stages with tap moves.

Detailed diagnostics add:

- final tap-ratio changes by contingency;
- `tapEvents`, one row per executed tap movement;
- `blockedEvents`, one row per blocked tap-raise request when
  `cp.oltc.blockLowHvRaise = 1`.

`tapEvents` and `blockedEvents` use the same column mapping. Each row records
the hour, contingency, cascade stage, OLTC iteration, global and local branch
indices, endpoint buses, regulated bus, inferred HV/LV buses, base-kV values,
pre-move voltages, setpoint, deadband, sensitivity, tap before, requested tap
after, move direction, tap step, and tap limits.

Detailed event logs can become large in systems with many transformers,
contingencies, and hours. Use `summary` for production studies and `detailed`
for targeted validation.

## Cascades Integration

The OLTC integration points are:

- `MPTool.brch`: defines the extended branch columns;
- `MPTool.ensureBranchColumns()`: creates missing optional branch columns;
- `MPTool.runPF()`: calls the OLTC wrapper only when OLTC is enabled;
- `MPTool.runPFBase()`: calls MATPOWER directly and is used inside the OLTC
  controller to avoid recursion;
- `cfsAC`: initializes OLTC data once for each operating point;
- `cfsACrun`: records tap movements and optional event diagnostics during the
  cascade loop;
- `processCFSresults`: aggregates OLTC diagnostics across hours.

The DC model does not perform OLTC voltage control. Its only related change is
that branch-flow columns are referenced through `MPTool.brch` constants so the
extended branch format remains compatible.

## Model Limitations

The implementation should be interpreted with the following limits:

- candidate selection may infer OLTCs from non-unit tap ratios when explicit
  data are unavailable;
- the lower-voltage-side regulated-bus rule is a default assumption, not
  verified equipment data;
- no real time delay is simulated;
- tap movement is represented by discrete quasi-static PF iterations;
- HV-side blocking is local and uses the transformer's inferred HV endpoint,
  not a zonal pilot-bus protection scheme;
- the model does not coordinate OLTCs with secondary voltage control, capacitor
  switching, or load shedding beyond the existing Cascades sequence.

These limitations are acceptable for scenario-based cascading studies when the
goal is to compare baseline PF behavior, local OLTC voltage regulation, and a
documented voltage-stability blocking sensitivity.

## References

[1] MATPOWER Manual, "Branches."
https://matpower.app/manual/matpower/Branches.html

[2] MATPOWER Manual, "Power Flow."
https://matpower.app/manual/matpower/PowerFlow.html

[3] MATPOWER Reference Manual, `idx_brch`, branch column definitions.
https://matpower.org/doc/ref-manual/legacy/functions/idx_brch.html

[4] T. Van Cutsem and C. Vournas, *Voltage Stability of Electric Power
Systems*, Springer/Kluwer, 1998.
https://link.springer.com/book/10.1007/978-0-387-75536-6

[5] F. Capitanescu, B. Otomega, H. Lefebvre, V. Sermanson, and T. Van Cutsem,
"Decentralized tap changer blocking and load shedding against voltage
instability: prospective tests on the RTE system," *International Journal of
Electrical Power and Energy Systems*, 31(9), 570-576, 2009.
https://orbi.uliege.be/handle/2268/9483

[6] L. Wehenkel, "Emergency control and its strategies," PSCC, 1999.
https://orbi.uliege.be/bitstream/2268/81268/1/pscc99-lw.pdf

[7] B. Otomega, V. Sermanson, and T. Van Cutsem, "Reverse-Logic Control of
Load Tap Changers in Emergency Voltage Conditions," IEEE Bologna PowerTech,
2003.
https://doi.org/10.1109/PTC.2003.1304175

[8] M. S. Calovic, "Modeling and Analysis of Under-Load Tap-Changing
Transformer Control Systems," *IEEE Transactions on Power Apparatus and
Systems*, PAS-103(7), 1909-1915, 1984.
