# Frequency control and reserve deployment

Cascades restores active-power balance after outages and island formation.
The AC and DC wrappers share `frequencyControl.m`; AC balancing also accounts
for losses. Regional control treats the island as one balancing region.
National control retains zonal balancing obligations; hybrid control also
allows support between zones through the implemented exchange corrections.
These are sequences of static calculations. Ramp rates determine participation
weights; they do not bound delivery within a simulated response time.
If all units with remaining capacity have zero ramp weights, that capacity
sets the allocation weights. Saturated units do not participate. This avoids
undefined dispatch when ramp data are absent; it does not establish delivery time.

Zonal schedules use pre-contingency tie-line flows calculated for the selected
operating hour. If the initial AC flow fails, Cascades applies its existing
convergence recovery before establishing the exchanges. The default reduces
load and generation in 5% steps and reports the affected hour and shed MW.
Successful recovery supplies the new exchange schedule; zero or stale input
flows are not substituted. Preparation shedding remains in every event's DNS,
including residual DNS, and is not contingency reserve activation. If recovery
is exhausted, the existing nonconvergence policy applies; the default sequence
reaches full shedding. No solved operating point is claimed in that case.
A line outage within a connected island does not itself cancel
the scheduled exchange. Following an island split, only exchanges whose two
endpoints remain in that island are retained. Internally disconnected parts of
one control zone retain their original bus and generator identities, including
multiple generators at the same bus. A bus isolated from its own zone receives
an individual temporary identity before the existing small-zone merger rule.
The resulting zone inherits exchanges by bus identity, including parent flows
on branches that become new zone boundaries. A fragment is never extracted as
the whole island merely because it has no internal live branch.

Infeasible exports and imports are reduced proportionally to the remaining
transfer. Corrections propagate to affected zones until no further reduction
is needed; a reduction cannot reverse a scheduled transfer. Each sweep
assesses all zones together. The existing local redispatch and shedding
procedures handle the remaining imbalance. Hybrid assistance then uses
remaining connected ties and the existing sequential donor-selection policy.
If corrective redispatch replaces one zone's proposed response, accepted
actions in other zones retain their shedding and generation-movement totals.

## Upward response

With supplied reserves and a frequency-deviation magnitude below 0.2 Hz,
the controller withdraws any existing downward response and deploys remaining
secondary capacity, followed by tertiary capacity for the shortfall.
`cp.combReservs = 1` pools supplied primary capacity with secondary; otherwise
the primary schedule is omitted from this restoration pool.
Every movement is bounded by physical headroom. Without schedules, or at a
deviation magnitude of at least 0.2 Hz, available physical capability is used.
If a deficit remains, reduce current exports at the connected single-bus
external zones in proportion to their export MW. Curtail local demand for
any MW still missing. Cascades identifies these buses in the original network
before zones split or merge. A customer bus keeps its role after a split.
DNS at an external bus measures the undelivered export.

The emergency policy allows response beyond procurement. This is informed by
[ENTSO-E emergency policy C-4-2](https://eepublicdownloads.entsoe.eu/clean-documents/Publications/SOC/safa/5_-_Policy__on_Emergency_and_Restoration.pdf),
which calls for additional response from FCR-providing units subject to technical
limits. Cascades' use of all available dispatchable capability is a broader
approximation and does not establish actual delivery before protection acts.

## Downward response

`reduceGenOption` in `02_CFS_model_AC_&_DC/Common/frequencyControl.m` selects:

| Option | Procedure |
|---|---|
| **1 — default** | Use available scheduled downward secondary and then tertiary capacity when the schedule applies. Continue with physical reduction if needed. |
| 2 | Use physical reduction regardless of the downward schedule. |
| 3 | Reduce toward zero using maximum-output weights; routine minimum-output limits are ignored. |

Options 1 and 2 use ramp-rate weights for continuous turndown to minimum output,
then a simple shutdown selection when necessary. If the available selections
cannot balance the system, a silent emergency fallback permits operation below
minimum output. This is not unit-commitment optimization or proof of stable
operation below technical minimum. A selected shutdown persists in subsequent
control and corrective redispatch. Non-dispatchable generation is curtailed
when dispatchable generation alone cannot remove the surplus.
Storage already charging continues to absorb its current MW. Once local
generation reaches zero, reduce imports at external buses by the surplus
that remains.

## Optional correction of congestion

`cp.ocMethod = 1` keeps correction disabled (the default). With `2`, a newly
selected overload after frequency control triggers correction. With `3`, any
selected overload after that control action can trigger it. These checks use
the configured overload/protection settings. The selection controls **when**
the OPF runs; once called, it enforces **all** network limits in the island,
including limits on previously overloaded lines. Correction can follow either
upward or downward frequency control, including opposing zonal imbalances.

The AC and DC corrective OPFs minimize the total absolute MW departure from
the ordinary frequency-control allocation. Selected dispatchable generators
can move both up and down. Stopped units remain offline, non-dispatchable
output is fixed, and accepted actions outside selected zones are retained.
Selected zones may change their net exchanges to relieve congestion; their
accepted exchanges are recorded for balancing analysis. Thus correction can
replace the exchange allocation established by national or hybrid control.
It does not impose fixed interchange schedules in addition to network limits.

Without schedules, the available technical range is used. With schedules and
frequency deviations below 0.2 Hz, movement is limited to remaining directional
procurement plus genuine withdrawal of earlier response. Secondary/pooled
primary is tried first. If it cannot provide a feasible correction, tertiary
is also made available, without forcing secondary output on congested units.
At or above 0.2 Hz, physical capability is available. Existing emergency
operation below minimum can be retained; correction introduces no additional
charging and does not restart units. Accepted net movements replace the
provisional allocation in reserve accounting.

The first attempt retains demand and all preceding UFLS disconnections. If
it fails, a positive deficit permits at most five proportional shedding steps,
each equal to 20% of that original deficit, capped at selected positive demand.
Reactive demand follows the same proportion. For example, a 100 MW deficit
permits five 20 MW steps, even if total demand is 1,000 MW. A surplus receives
no load-shedding retries. If correction fails, the caller retains ordinary
frequency control and the cascade continues through the existing protection.

Corrective MIPS and IPOPT solves are limited to 150 iterations; IPOPT also has
a 30-second CPU-time limit. Stricter supplied limits are retained. Other solvers
retain their configured limits. These numerical limits
are not a simulated operator response time or a hard wall-clock guarantee.
Correction enabled and disabled represent different assumptions about available
congestion management, without establishing bounds on real outcomes.

## State across cascade stages

Active response, remaining procurement and peak product use are retained per
generator and travel with it through island extraction. New response consumes
secondary, then tertiary, then unprocured capability. Reversal withdraws these
in the opposite order. This reverse order is an accounting convention.
Only procurement corresponding to actual withdrawn response is restored.
Neither a new cascade stage nor restored physical headroom alone resets it.

For example, a unit initially at 50 MW supplies a 20 MW deficit and reaches
70 MW. If a later outage disconnects 20 MW of load, its output can return to
50 MW and release the corresponding 20 MW of reserve. If the deficit persists,
the response remains active. Peak-use records retain the earlier activation;
they are not the currently remaining procurement.

## Tertiary replacement

Cascades uses tertiary capacity for the remaining imbalance after secondary.
It performs no automatic transfer from secondary to tertiary at a stage boundary
or simulation termination. Thus, 60 MW secondary plus 40 MW tertiary can remain
active for a persistent 100 MW deficit. Only genuine withdrawal releases capacity.

In operation, secondary activation follows a changing request and manual reserves
can release it, as described by the
[German TSOs](https://www.regelleistung.net/en-us/Become-a-balancing-service-provider/Activation-of-reserves/automatic-Frequency-Restoration-Reserve).
Simulating that handover would require delivery-time assumptions and renewed
network/protection checks. The separate
[reserve-requirement calculation](Reserve_requirements.md) assumes eventual full
replacement for planning; it does not simulate the transfer.

## Frequency estimate and scope

Local frequency estimates use a bounded 5% droop characteristic for online
dispatchable generators and optional load damping. Configured UFLS steps or
generation reduction are assessed before declaring collapse when the local
pre-control curve has no equilibrium. The estimate is a settled value, not the
transient nadir. The supplied external-area characteristic retains separate treatment.
The local characteristic is refreshed after protection changes generation or
load, before choosing scheduled or emergency restoration in both AC and DC.

`performUFLS.m` assesses all control zones in an AC-connected area together.
The frequency deviation is not multiplied by each zone's share of the imbalance.
Zones with balanced local schedules still experience the area's frequency.
The supplied UFLS table, including the default Swissgrid table, is unchanged.
For the bounded local curve, each cumulative shedding step is applied across
all affected loads before the frequency is reassessed. Charging storage uses
the existing smallest-unit-first procedure over the whole synchronous area.
The scalar external-area characteristic retains its existing table-range
and collapse treatment; its signal is also shared across the area's zones.

`islandFrequency.m` distinguishes AC synchronism from HVDC connectivity.
Converter terminal exchanges enter the two areas' separate power balances;
the DC power-flow approximation still treats ordinary AC branches as
synchronous connections. A supplied scalar characteristic is used separately
in each AC area; its external-support interpretation remains an input assumption.
This does not add a dynamic HVDC frequency-support controller.

After protection, one frequency snapshot per AC area determines the 0.2 Hz
emergency decision in zonal exchange correction, restoration and corrective
OPF. National and hybrid control retain separate MW obligations. A control
zone spanning more than one synchronous area uses each generator's own area's
signal for capability limits. Corrective OPF retains load and storage
disconnections already applied by UFLS.

This separation follows the shared-frequency and area-control-error distinction
in [ENTSO-E's load-frequency control policy](https://eepublicdownloads.entsoe.eu/clean-documents/Publications/SOC/safa/1_-_Policy_on_Load-Frequency_Control_and_Reserves.pdf).
Applying each shedding step across the area before recalculation is Cascades'
static numerical treatment, not a prescribed relay-time simulation.

Final DNS for a given event can be higher or lower than under the former
frequency scaling. That comparison is between model versions. During one
cascade, demand already shed is not restored, and cumulative bus DNS must not
decrease between stages. Different final DNS is not evidence of improved
predictive accuracy without validation against physical observations.

Participation still uses the dispatchable flag as a proxy, and external
support uses an island-size heuristic. Explicit participation, calibrated
droop/deadbands and transient frequency remain separate modelling limitations.
See the [configuration guide](Configuration_guide.md) for current settings and
the [verification guide](../Verification/Testing.md) for analytical and
complete-network checks.
