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

Online dispatchable generation, including reservoir generation, can move in
either direction to cover AC losses. Pumping, pumped storage and batteries
keep their active-power schedules. The converter first tries to keep each
online non-dispatchable unit at its scheduled output. A schedule rounded up
by at most **0.005 MW (5 kW) per unit** is rounded down to its applicable
limit. This is half a 0.01 MW dispatch increment. The allowance does not
raise the equipment rating or add 5 kW of available generation.

If this attempt fails, the converter permits curtailment down to the unit's
physical minimum or zero, whichever is higher. Its upper limit is the lesser
of its hourly scheduled output (`powerOutputND`) and its physical maximum.
A larger schedule excess over the equipment maximum goes through this bounded
redispatch.

With supplied reserves, the first attempt preserves their directional capacity.
If no feasible solution is obtained, conversion retries within physical limits.
Procurement that no longer fits the corrected dispatch is reduced, preserving
secondary before tertiary. No new procurement is invented. Without a schedule,
the capability columns are refreshed from the corrected output.
Pre-contingency redispatch is not recorded as contingency reserve activation.

Both generation and voltage setpoints are transferred. An AC power-flow replay
checks the resulting point, including each online non-dispatchable upper bound
to 0.000001 MW (1 W). Numerical retries
use the same physical constraints, with small voltage margins and correction of
small reference-generator residuals. FMINCON is an optional final fallback when
installed. A failed solve does not prove physical infeasibility. The converter
itself does not shed load or relax equipment limits.

If all attempts fail verification, Cascades starts that hour's contingencies
from the original DC generation and demand setpoints. The hour retains its
`DC` label. The simulation logs the hour and lists it in
`cfsResults.dcDispatchRetainedHours`. An empty list means that no attempted
conversion needed this fallback. A retained hour has no verified AC base
case. Its contingency controls handle the ensuing imbalance. Zonal and hybrid
control use DC tie-flow estimates for scheduling on that path. Preparation
does not shed load to make a supplied dispatch fit. Runs which calculate
their initial dispatch internally still use the existing AC OPF recovery.

## Study implications

Changing the initial AC point can change cascade outcomes and required reserves.
Reference distributions should use the same conversion policy, input assumptions
and DNS scope. A reference file does not by itself establish these settings.
Historical unconverted references should not be compared as if the baseline
were unchanged. Passing AC feasibility checks does not establish transient stability.

Tests verify the activation gate, selected hours and seasonal ratings, both
MATPOWER cores, independent nodal balance, fixed schedules, reserve preservation
and capping. Full-workflow tests cover a retained DC dispatch, continued
contingencies, both DNS measures and result save/reload. See the
[verification guide](../Verification/Testing.md) for complete network studies.
