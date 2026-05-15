# OLTC Voltage Control Notes

This note documents on-load tap changer (OLTC) voltage-control changes for the
AC cascading-failure model. The implementation is original Cascades code.

## Current implementation status

The current update adds the first optional AC PF controller:

- optional OLTC columns are added to the Cascades branch format in `MPTool.brch`
- missing branch columns are initialized to zero inside `MPTool`
- branch columns after the MATPOWER branch output columns are preserved around
  `runpf`, `rundcpf`, `runopf`, and `rundcopf`
- AC/DC branch splitting preserves the full Cascades branch format instead of
  truncating AC branches at the `TYPE` column
- OLTC options are added to the main config files with `cp.oltc.enable = 0`
- typical OLTC engineering defaults are stored in `typicalValues.oltcValues()`
- `OLTCControl.initialize()` prepares candidate transformers, regulated buses,
  setpoints, and tap sensitivities after the initial operating point is known
- `MPTool.runPF()` calls the OLTC controller only when `mpc.oltc.enable = 1`
  and at least one branch has `OLTC_ENABLED = 1`

With `cp.oltc.enable = 0`, the OLTC controller is not active and the PF wrapper
uses the regular MATPOWER PF path.

## Branch columns

The OLTC fields are stored directly in `mpc.branch` after the existing Cascades
AC/DC branch columns. This keeps transformer metadata attached to the branch row
when islands are extracted or AC/DC branches are split and joined.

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

## Data policy

Input MATPOWER cases are not required to include these columns. Missing columns
are initialized to zero. When OLTC control is later enabled, missing engineering
values should be filled from `typicalValues.oltcValues()` and missing regulated
buses should be inferred using the configured rule.

The minimum data needed for the default inferred model are:

- branch endpoints, status, and `TAP`
- bus numbers and voltage magnitudes
- bus base-kV values if lower-voltage-side inference is used

If explicit OLTC data are available, they should be stored directly in the
branch columns listed above. If no explicit OLTC data are available, the default
candidate rule assumes that in-service AC branches with non-unit tap ratios are
potential controllable transformers. This is a practical approximation for test
systems where fixed off-nominal ratios and controllable taps are not separated
in the input data.

`10_Power_system/IEEE118_RRE/System.xlsx` provides an example implementation.
Its `branch` sheet is extended to the OLTC column format and the in-service
non-unit tap transformers are marked as illustrative OLTC rows. These rows are
example data for testing and demonstration; they are not verified utility OLTC
metadata.

## Default configuration

The config files define the experiment switches, while `typicalValues` stores
engineering defaults:

- `cp.oltc.enable = 0`
- `cp.oltc.mode = 'limited'`
- `cp.oltc.maxSteps = 2`
- `cp.oltc.maxPfCalls = Inf`
- `cp.oltc.diagnostics = 'summary'`
- `cp.oltc.candidateMode = 'tap_nonunit'`
- `cp.oltc.regBusMode = 'lower_voltage'`
- `cp.oltc.vSetMode = 'initial_voltage'`
- `cp.oltc.useSensitivity = 1`
- `cp.oltc.minAbsDvdTap = 1e-4`
- `cp.oltc.disableWeakSensitivity = 1`
- `cp.oltc.strictProvidedSensitivity = 0`
- `cp.oltc.useFallbackSensitivity = 1`

The recommended reference setting is `limited` with `maxSteps = 2` and
`maxPfCalls = Inf`. This preserves the original OLTC behavior: the selected
mode controls the maximum number of tap-control iterations, without an
additional PF-call cap. For this specific default, `maxPfCalls = 3` is
functionally equivalent because the wrapper can perform one base PF plus at
most two correction PF calls.

Setting `maxPfCalls = 2` gives a faster approximation: one base PF, one
simultaneous batch of tap moves if needed, and one correction PF. This can
reduce runtime on large grids, but it can also change cascade trajectories and
reported outcomes. It should therefore be treated as a sensitivity or
performance experiment, not as the default fidelity-preserving setting.

OLTC is disabled only with `cp.oltc.enable = 0`. The `cp.oltc.mode` field is
used only when OLTC is enabled and selects how many tap-control iterations are
allowed:

- `one_step`
- `limited`
- `settle`

## Why initialization is in `cfsAC`

`cfsAC` prepares the AC simulation state for one loading condition before the
contingency loop is started. This is the right place to initialize OLTC metadata
because some OLTC defaults depend on the solved pre-contingency operating point,
not only on static input data.

In particular, `OLTCControl.initialize()` is called after:

- hourly active/reactive demand has been assigned
- dispatch or AC OPF setpoints have been prepared
- branch flows and generator setpoints have been updated from the initial solve
- the full system is still available before island extraction

At this point, the controller can consistently set the regulated bus, initial
voltage setpoint, tap limits, tap step, deadband, and `OLTC_DVDTAP`
sensitivity. With the default `vSetMode = 'initial_voltage'`, the initial solved
voltage at the regulated bus becomes the OLTC target. This avoids artificial tap
movement in the base case.

The actual tap control is not performed in `cfsAC`. It is performed later inside
`MPTool.runPF()` during AC PF calls in the cascade loop. Therefore `cfsAC`
prepares the data once, while each disturbed PF state decides whether taps need
to move.

## Method description

The implemented method is a quasi-static, local OLTC controller wrapped around
the AC power flow. It does not change the Newton-Raphson equations inside
MATPOWER. Instead, it uses MATPOWER's existing transformer tap-ratio model,
solves an AC PF, checks regulated-bus voltages, changes tap ratios by discrete
steps where needed, and reruns the AC PF. This is intentionally simple and
non-intrusive for cascading-failure studies.

MATPOWER models transformers through the branch `TAP` column as an off-nominal
turns ratio in the branch admittance model. MATPOWER's power-flow documentation
also states that `runpf` does not automatically update transformer taps or other
controls to enforce voltage or flow limits. The Cascades OLTC implementation
therefore adds the missing control loop outside MATPOWER's solver while keeping
the underlying PF equations unchanged.

The local controller uses a deadband rule. For each enabled transformer:

1. Read the regulated-bus voltage `Vreg` after a PF solution.
2. Compare it with the setpoint `Vset`.
3. If `abs(Vset - Vreg) <= OLTC_DEADBAND`, do nothing.
4. If the voltage error exceeds the deadband, move the tap by one discrete
   `OLTC_TAP_STEP` in the direction predicted to reduce the voltage error.
5. Enforce `OLTC_TAP_MIN` and `OLTC_TAP_MAX`.
6. Repeat according to `cp.oltc.mode`, subject to the hard PF-call cap
   `cp.oltc.maxPfCalls`.

The deadband is the no-action interval around the voltage setpoint. In this
implementation, `OLTC_DEADBAND` is interpreted as a half-band:

```text
abs(Vset - Vreg) <= OLTC_DEADBAND  ->  no tap movement
abs(Vset - Vreg) >  OLTC_DEADBAND  ->  tap movement may be requested
```

For example, if `Vset = 1.00` p.u. and `OLTC_DEADBAND = 0.015` p.u., the OLTC
does not act while the regulated voltage remains between 0.985 p.u. and
1.015 p.u. Some references and software tools define the deadband parameter as
the total band width instead of the half-band. The Cascades convention is
therefore stated explicitly here to avoid ambiguity.

The deadband is a controller setting, not a network security limit. Its purpose
is to prevent excessive tap operations, hunting between adjacent tap positions,
and unnecessary mechanical wear caused by small voltage fluctuations. If real
relay or voltage-regulator settings are available, they should be used. If they
are not available, the value from `typicalValues.oltcValues()` is an engineering
default for sensitivity studies, not a universal physical constant.

This corresponds to the standard local relay/deadband view of tap-changing
transformers: the device is idle inside the deadband and raises or lowers its
tap position outside it. In practice, the controller usually also includes a
time delay, blocking logic, tap limits, and sometimes line-drop compensation,
remote voltage measurement, parallel-transformer coordination, or supervisory
voltage-control commands. Operators may set the control mode, setpoint,
deadband, time delays, and blocking conditions, while individual tap steps are
often automatic when the controller is in automatic mode. Exact settings and
operator involvement are utility- and substation-dependent.

The Cascades implementation is not a detailed time-domain relay model. It is a
quasi-static approximation of delayed OLTC behavior. The `one_step`, `limited`,
and `settle` modes control how much tap action is allowed inside one AC PF call,
while `cp.oltc.maxPfCalls` bounds the computational cost. With
`maxPfCalls = 2`, the controller performs at most one batched tap update and one
correction PF, even if `mode = 'limited'` would otherwise permit more
iterations. `settle` represents a long-time response where the local OLTCs are
allowed to reach their deadbands and should be treated as a sensitivity case.

The tap-move direction is determined from `OLTC_DVDTAP`, the local sensitivity
of the regulated voltage to a tap-ratio change:

```text
move = sign((Vset - Vreg) * OLTC_DVDTAP)
newTap = min(max(oldTap + move * OLTC_TAP_STEP, OLTC_TAP_MIN), OLTC_TAP_MAX)
```

When possible, `OLTC_DVDTAP` is estimated during initialization by a small
finite-difference perturbation around the solved initial operating point. This
avoids assuming a universal sign convention for every transformer orientation.
If the perturbation PF succeeds but `abs(OLTC_DVDTAP)` is smaller than
`cp.oltc.minAbsDvdTap`, the branch is treated as having no usable local voltage
response. For inferred candidates, the branch is disabled by default when
`cp.oltc.disableWeakSensitivity = 1`. If
`cp.oltc.disableWeakSensitivity = 0`, weak candidates are kept enabled and may
move when a tap-direction sign is available. The tap-step stage then uses the
sign of `OLTC_DVDTAP`; it does not reapply the `minAbsDvdTap` threshold. This
option is useful for sensitivity studies comparing a conservative filtered OLTC
set with a broader set of possible tap-changing transformers.

Weak inferred candidates commonly appear when input data contain fixed
off-nominal transformer ratios that look like candidates because their `TAP` is
non-unit, but do not behave as effective local voltage controllers in the solved
network state. It can also occur when the inferred regulated bus is held by
another PF control, such as a PV or slack-bus voltage setpoint, so changing the
transformer tap does not produce a measurable regulated-bus voltage change in
the AC PF solution.

Explicitly provided OLTCs are treated more conservatively. If `OLTC_ENABLED = 1`
is supplied in the branch data, a weak finite-difference sensitivity is flagged
in `mpc.oltc.weakProvided`, but the branch remains enabled by default. The
diagnostic entries are stored as `[branchIndex, dVdTap]`. Weak inferred
candidates are stored similarly in `mpc.oltc.weakInferred`. This prevents
user-supplied OLTC data from being silently removed. To apply the same strict
disabling rule to provided OLTCs, set `cp.oltc.strictProvidedSensitivity = 1`.

The simple side-based sensitivity convention is used only when a
finite-difference sensitivity cannot be computed, for example because the trial
PF fails or the trial tap perturbation is not feasible, or when a kept weak
candidate has exactly zero `OLTC_DVDTAP` and therefore no movement direction.
This behavior is controlled by `cp.oltc.useFallbackSensitivity`. The distinction
is intentional: a failed sensitivity calculation means the controller lacks
information, while a successful near-zero sensitivity calculation is evidence
that the candidate has a weak local response in this operating point.

The sensitivity-related options are interpreted as follows:

- `useSensitivity = 1`: estimate missing `OLTC_DVDTAP` by finite difference.
- `useSensitivity = 0`: do not estimate missing sensitivities; rely on provided
  `OLTC_DVDTAP` or on fallback if it is enabled.
- `disableWeakSensitivity = 1`: filter weak inferred candidates during
  initialization.
- `disableWeakSensitivity = 0`: keep weak candidates enabled and allow tap
  movement if `OLTC_DVDTAP` is nonzero, or if fallback supplies a sign.
- `strictProvidedSensitivity = 0`: keep explicitly provided weak OLTCs enabled
  and flag them in diagnostics.
- `strictProvidedSensitivity = 1`: provided OLTCs follow the same weak-candidate
  filtering rule, but only when `disableWeakSensitivity = 1`.
- `useFallbackSensitivity = 1`: assign the side-based sign convention when no
  finite-difference/provided direction is available.
- `useFallbackSensitivity = 0`: candidates with missing or exactly zero
  sensitivity remain unable to move unless a nonzero `OLTC_DVDTAP` is provided.

The default setpoint mode is `initial_voltage`. With this mode, each regulated
bus uses its solved pre-contingency voltage as `Vset`. This is important for
cascading simulations because it prevents artificial tap movement in the base
case. After contingencies, load shedding, frequency-control changes, islanding,
or other cascade actions, the same setpoints are retained and tap movement can
occur if regulated-bus voltages leave their deadbands.

The method is local. A tap changer acts only on the voltage of its configured
regulated bus. If other buses have low voltage but the regulated buses remain
inside their deadbands, no tap movement is triggered. If a tap does move, the
network solution may change voltages elsewhere, but those remote voltages are
not direct control signals in the present model.

### Deadband, bus voltage limits, and cascading failures

The bus `VMIN` and `VMAX` columns have a different meaning from the OLTC
deadband. They are network acceptability or security limits used to judge
whether the solved operating point is acceptable. The OLTC deadband is a local
controller setting used to decide whether a transformer should move its tap.

The present implementation keeps these roles separate:

- `VMIN`/`VMAX` are checked by the existing Cascades voltage-violation logic
  after the AC PF solution.
- `OLTC_DEADBAND` is checked by the OLTC controller during the AC PF wrapper.
- MATPOWER's standard AC PF solves the algebraic power-flow equations and does
  not enforce `VMIN`/`VMAX` as constraints.

Therefore, if the regulated bus voltage violates `VMIN` or `VMAX` and is also
outside the OLTC deadband, the OLTC can move if it is enabled, has not reached
its tap limits, and the configured mode allows another step. If the regulated
bus violates `VMIN`/`VMAX` but remains inside the OLTC deadband, the present
controller does not move. If another bus violates `VMIN`/`VMAX` but it is not
the regulated bus of an enabled OLTC, that violation does not directly request a
tap movement.

An alternative emergency-oriented variant would use bus limits directly:

```text
if Vreg < VMIN, request a tap movement that raises Vreg
if Vreg > VMAX, request a tap movement that lowers Vreg
```

This can be relevant for cascading-failure studies because it gives OLTCs a
chance to reduce voltage violations before undervoltage load shedding or other
corrective actions are applied. It is not included as the default behavior
because it represents a different control philosophy. Standard OLTC controllers
normally regulate around a setpoint with a deadband; they do not necessarily
wait until a planning or emergency voltage limit is violated. Conversely, using
`VMIN`/`VMAX` directly can make the transformer act as a corrective emergency
device, which may be useful for scenario studies but should be treated as a
separate model option.

For Cascades, the recommended interpretation is:

- default OLTC model: normal automatic voltage regulation around a pre-event
  setpoint with a deadband;
- emergency OLTC model: optional future mode that uses `VMIN`/`VMAX` to try to
  reduce violations before load shedding;
- no OLTC response: baseline case where voltage violations are handled only by
  the existing cascading-failure logic.

The emergency variant should be tested carefully. Raising low-side voltage can
increase reactive-power demand seen from the transmission system and may worsen
voltage stability in some stressed conditions. This behavior is one reason why
LTC/OLTC action is important in long-term voltage-stability studies: it can be
helpful locally, but under severe stress it can also contribute to system-wide
reactive-power exhaustion. For that reason, treating the `VMIN`/`VMAX` logic as
a configurable experiment option is preferable to making it the default.

## Control modes

`cp.oltc.enable` is the global switch. If it is zero, OLTC initialization returns
neutral data and `MPTool.runPF()` follows the regular MATPOWER path.

If OLTC is enabled, `cp.oltc.mode` selects the allowed amount of tap action in
each AC PF call:

- `one_step`: solve PF, apply at most one simultaneous tap step, rerun PF
- `limited`: repeat up to `cp.oltc.maxSteps`
- `settle`: repeat up to `cp.oltc.maxSettleSteps` or until no tap moves

`cp.oltc.maxPfCalls` is an additional hard cap on the number of AC PF solves in
one wrapper call. The default value is `Inf`, so the chosen OLTC mode preserves
its full iteration limit. For the default `limited` mode with `maxSteps = 2`,
this means one base PF and up to two correction PF calls.

`maxPfCalls = 2` is a fast approximation that allows only one correction PF.
IEEE300 tests showed a modest runtime reduction, but also changed the DNS
distribution, voltage-violation counts, and some cascade paths. Use it only
when intentionally studying the speed/fidelity tradeoff.

## Control sequence

1. The initial AC operating point is prepared in `cfsAC`.
2. `OLTCControl.initialize()` fills missing columns and values.
3. If columns are not provided, transformer candidates are inferred using
   `cp.oltc.candidateMode`.
4. If the regulated bus is not provided, the lower-voltage side is used by
   default.
5. If the voltage setpoint is not provided, the solved initial voltage at the
   regulated bus is used by default.
6. During each AC PF call, the controller performs the configured number of tap
   iterations and reruns the AC PF after each simultaneous tap step.
7. After each island is assessed, branch flows, tap positions, and OLTC
   diagnostic columns are copied back to the full system state.

## Diagnostics

When OLTC control is enabled, Cascades can store OLTC diagnostics in
`cfsResults.oltcDiagnostics`. The diagnostics are based on the OLTC branch
columns already updated by the PF wrapper and do not affect any simulation
decision.

The storage mode is controlled by `cp.oltc.diagnostics`:

- `off`: store `cfsResults.oltcDiagnostics = []`.
- `summary`: store compact production diagnostics. This is the default.
- `detailed`: store the compact summary plus full per-hour/per-contingency
  details for debugging and validation.

The compact summary includes:

- `candidateBranch`, `regBus`, `nCandidate`, and `nRegBus`: unique OLTC
  candidates and regulated buses observed across the simulated hours.
- `nCandidateByHour` and `nRegBusByHour`: compact counts used to detect
  operating-point-dependent candidate variation.
- `tapMoves`, `tapMovesByHour`, `branchTapMoves`, and `movedBranch`: total tap
  movement activity.
- `contingenciesWithTapMoves` and `contingenciesWithTapMovesByHour`: number of
  contingencies where at least one OLTC tap moved.
- `stageTapMoves` and `stagesWithTapMoves`: cascade stages where tap movements
  occurred.

The detailed mode additionally stores `byHour`, including tap moves per
contingency and final tap-ratio changes. This can be useful for debugging, but
it may noticeably increase result-file size for large systems and many
contingencies.

The field `cfsResults.oltcDiagnostics` is always present in the final CFS
results. If `cp.oltc.enable = 0`, or if OLTC diagnostics are otherwise not
produced, the field is stored as an empty array `[]`. This keeps downstream
post-processing code simple because the same field name can always be queried.

## Relation to references

No external OLTC code was copied into Cascades. The implementation is original
Cascades code. The method follows common ideas from the references below:

- MATPOWER branch modeling: transformers are represented by the branch `TAP`
  off-nominal turns-ratio column, which is the parameter changed by the OLTC
  controller.
- MATPOWER PF limitation: the standard PF solver does not automatically update
  transformer taps to enforce voltage limits, so the control loop is placed
  outside `runpf`.
- OLTC local-control principle: tap changers operate in discrete steps and are
  commonly represented with deadband-based local voltage-control logic.
- Voltage-stability/cascade relevance: LTC/OLTC action is a slow voltage-control
  mechanism that can matter in long-term voltage stability and post-contingency
  evolution.

## References

1. MATPOWER Manual, "Branches".
   https://matpower.app/manual/matpower/Branches.html

2. MATPOWER Manual, "Power Flow".
   https://matpower.app/manual/matpower/PowerFlow.html

3. MATPOWER Reference Manual, `idx_brch`, branch column definitions.
   https://matpower.org/doc/ref-manual/legacy/functions/idx_brch.html

4. T. Van Cutsem and C. Vournas, *Voltage Stability of Electric Power Systems*,
   Springer/Kluwer, 1998. DOI: 10.1007/978-0-387-75536-6.
   https://link.springer.com/book/10.1007/978-0-387-75536-6

5. J. Medanic, M. Ilic-Spong, and J. Christensen, "Discrete Models of Slow
   Voltage Dynamics for under Load Tap-Changing Transformer Coordination,"
   IEEE Transactions on Power Systems, 2(4), 873-880, 1987.
   DOI: 10.1109/TPWRS.1987.4335266.
   https://cir.nii.ac.jp/crid/1364233269206918400

6. M. S. Calovic, "Modeling and Analysis of Under-Load Tap-Changing
   Transformer Control Systems," IEEE Transactions on Power Apparatus and
   Systems, PAS-103(7), 1909-1915, 1984.

7. B. Otomega, V. Sermanson, and T. Van Cutsem, "Reverse-Logic Control of
   Load Tap Changers in Emergency Voltage Conditions," IEEE Bologna PowerTech,
   2003. DOI: 10.1109/PTC.2003.1304175.
   https://doi.org/10.1109/PTC.2003.1304175

8. Alper Savasci, Adedoyin Inaolaji, and Sumit Paudyal, "Optimal Dead Band
   Control of Load Tap Changers in Distribution Networks," IEEE PES GTD, 2023.
   DOI: 10.1109/GTD49768.2023.00059.
   https://doi.org/10.1109/GTD49768.2023.00059
