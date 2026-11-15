# Frequency control and reserve deployment

Cascades restores active-power balance after outages and island formation.
The AC and DC wrappers share `frequencyControl.m`; AC balancing also accounts
for losses. Regional control treats the island as one balancing region.
National control retains zonal balancing obligations; hybrid control also
allows support between zones through the implemented exchange corrections.
These are sequences of static calculations. Ramp rates determine participation
weights; they do not bound delivery within a simulated response time.

## Upward response

With supplied reserves and a frequency-deviation magnitude below 0.2 Hz,
the controller withdraws any existing downward response and deploys remaining
secondary capacity, followed by tertiary capacity for the shortfall.
`cp.combReservs = 1` pools supplied primary capacity with secondary; otherwise
the primary schedule is omitted from this restoration pool.
Every movement is bounded by physical headroom. Without schedules, or at a
deviation magnitude of at least 0.2 Hz, available physical capability is used.
Unresolved generation deficits result in load shedding.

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

The current national/hybrid algorithms scale the UFLS deviation by zonal
imbalance shares. Participation also uses the dispatchable flag as a proxy,
and external support uses an island-size heuristic. These remain limitations;
common island frequency, explicit participation and calibrated droop/deadbands
are deferred modelling work. See the [configuration guide](Configuration_guide.md)
for the exact current settings and the [verification guide](../Verification/Testing.md)
for analytical and complete-network checks.
