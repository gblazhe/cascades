# DC-to-AC dispatch conversion

A DC market dispatch can satisfy its market formulation while violating AC
voltage, reactive-power or network limits. Cascades prepares an AC starting
point in memory for each selected hour before applying its contingencies.
The source market files remain unchanged; no companion dispatch file is created.

## Activation

The conversion runs in `cfsAC` when `disMethod` is `DC` and `cp.convDCAC = 1`
(the default). It runs once per selected hour, not once per contingency.
Dispatch labelled `AC` bypasses it. When dispatch is calculated internally by
AC OPF, it is marked AC and is not converted again. DC simulations are unaffected.

The local input loader accepts `AC` or `DC`. If a supplied dispatch has no method
label, it retains the existing assumption of DC. Therefore, explicitly label a
supplied AC dispatch. `cp.convDCAC = 0` retains the unconverted starting point
for an intentional historical comparison when its initial AC flow converges.
Failed flows still receive the existing convergence recovery.

## Optimization and verification

The existing `dc2acLosses.m` minimizes

\[
\sum_i (P_i-P_i^{\mathrm{market}})^2
\]

subject to AC balance, voltage limits, generator active/reactive limits and
the selected hour's branch ratings. Equal MW deviations have equal weights.
This preserves the market point as far as the optimization permits; it does
not rerun market clearing or optimize chronological unit commitment.

Online dispatchable generation can move in either direction. Non-dispatchable
output, negative-output schedules, pumped storage and battery schedules remain
fixed. Reservoir generation can move, as in the previous converter. Demand,
equipment limits and original generation costs are preserved in the returned case.

With supplied reserves, the first attempt preserves their directional capacity.
If no feasible solution is obtained, conversion retries within physical limits.
Procurement that no longer fits the corrected dispatch is reduced, preserving
secondary before tertiary. No new procurement is invented. Without a schedule,
the capability columns are refreshed from the corrected output.
Pre-contingency redispatch is not recorded as contingency reserve activation.

Both generation and voltage setpoints are transferred. An AC power-flow replay
checks the resulting point; OPF success alone is insufficient. Numerical retries
use the same physical constraints, with small voltage margins and correction of
small reference-generator residuals. FMINCON is an optional final fallback when
installed. A failed solve does not prove physical infeasibility. The converter
itself does not shed load or relax equipment limits.

If conversion cannot obtain a verified point, hour preparation reports this
and invokes Cascades' existing AC dispatch recovery: retry the available OPF
solvers, then reduce demand in 5% steps if needed. This emergency OPF can
redispatch generation using its original costs and physical limits, including
units whose market output the converter held fixed. It is distinct from the
schedule-preserving conversion. The resulting point also passes through the
existing power-flow convergence recovery before the contingencies begin.

Initial shedding is counted once in each event's DNS and stage records. It
remains counted in residual DNS, because it preceded the initiating outage.
The recovered dispatch defines the contingency reserve baseline; preparation
redispatch is not reserve activation. Source profiles and equipment limits
remain unchanged. If recovery is exhausted, the existing nonconvergence
policy applies instead of aborting the simulation.

## Study implications

Changing the initial AC point can change cascade outcomes and required reserves.
Reference distributions should use the same conversion policy, input assumptions
and DNS scope. A reference file does not by itself establish these settings.
Historical unconverted references should not be compared as if the baseline
were unchanged. Passing AC feasibility checks does not establish transient stability.

Tests verify the activation gate, selected hours and seasonal ratings, both
MATPOWER cores, independent nodal balance, fixed schedules, reserve preservation
and capping. Full-workflow tests also cover conversion failure, initial shedding,
continued outages and result save/reload. See the
[verification guide](../Verification/Testing.md) for complete network studies.
