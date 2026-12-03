# WECC 240-bus test system

This is the rebuilt Cascades case with 240 buses, 136 generator rows and 448 branches. It replaces the earlier WECC preparation. The folder was called `WECC_rebuilt` during the calibration runs and was renamed `WECC` on 2 December 2026; saved run configurations retain the historical name.

## Credits

The Cascades case is based on the reduced Western Electricity Coordinating Council (WECC) network, baseline generation resources and 2004 hourly profiles published by J. E. Price and J. Goodin. [Paper (2011)](https://doi.org/10.1109/PES.2011.6039476) · [Grid and hourly profiles (ZIP)](https://documents.pserc.wisc.edu/documents/publications/reports/2010_reports/WECC240%20data%20for%20IEEE%20PES%202011GM0942.zip)

The historical blackout statistics come from North American disturbance records compiled by the NERC Disturbance Analysis Working Group for 1984–2006. P. Hines, J. Apt and S. Talukdar published a compilation of these records that includes the western region. [Paper (2009)](https://doi.org/10.1016/j.enpol.2009.07.049) · [Blackout records (CSV)](https://phines.w3.uvm.edu/publications/2009/raw_blackout_data2.csv)

The underfrequency load-shedding (UFLS) input follows the main scheme in the [WECC Off-Nominal Frequency Load Shedding Plan](https://www.wecc.org/wecc-document/1801), section E.1a, page 8 (2011; approved in 2012). The same plan's load-sensitivity assumption is used for the study setting below.

For the earlier Cascades calibration methodology, cite B. Gjorgiev, B. Li and G. Sansavini, “Calibration of cascading failure simulation models for power system risk assessment,” ESREL 2019, pp. 1911–1918. The selected run described below uses the current implementation and the rebuilt inputs; it is a new calibration, not a reproduction of that paper's numerical results. MATPOWER should also be credited for the hourly DC OPF preparation: R. D. Zimmerman, C. E. Murillo-Sánchez and R. J. Thomas, “MATPOWER: Steady-State Operations, Planning, and Analysis Tools for Power Systems Research and Education,” IEEE Transactions on Power Systems 26(1), pp. 12–19, 2011, [doi:10.1109/TPWRS.2010.2051168](https://doi.org/10.1109/TPWRS.2010.2051168).

### Other public distributions and source terms

The [IM3 WECC archive](https://github.com/patdan10/IM3_WECC/tree/master/Archive), associated with PNNL and NC State, includes the original `WECC240 data for IEEE PES 2011GM0942.xls` workbook. [Eudoxys WECC240](https://github.com/eudoxys/wecc240) distributes a PYPOWER conversion of the Price–Goodin model and later variants, with an [MIT repository licence](https://github.com/eudoxys/wecc240/blob/main/LICENSE).

These are related public distributions. This Cascades preparation used the PSERC source package linked above; it did not import the IM3 or Eudoxys versions. Their existence and licences do not establish redistribution rights for this entire package. The PSERC archive has no standalone data licence and its RAW header says “PRELIMINARY DRAFT, RESEARCH ONLY.” Hines's [data page](https://phines.w3.uvm.edu/publications/2009/blackouts.html) permits research use with citation but specifies no open redistribution licence. Preserve these source notices and credits. Cascades' software licence does not establish additional rights over upstream data.

## Data files

The folder provides the network in MATPOWER format (`System.m`), hourly bus demand (`hourlyDemandBus.mat`), hourly dispatchable and non-dispatchable generation (`powerOutputDI.mat`, `powerOutputND.mat`), and historical blackout references (`refDL_Data.mat`). Supporting files `coordinates.mat` and `disMethod.mat` provide bus coordinates and the dispatch-method label. Cascades loads `System.m` and reads the separate MAT files for the hourly profiles.

The optional `refHC_train.mat` contains a reusable sample of 90 operating hours with 200 initiating contingency sets per hour for later experiments. It is not the original selected Case 4 sample. A contingency set may contain multiple initiating outages. This sample depends on the case's branch numbering.

`generatorMapping.csv` identifies each generator row, its source resource, technology, local bus, source capacity and source worksheet row/profile column. Rows 1-50 are the existing gas aggregates. Rows 51-136 are the 86 baseline non-gas components at 41 buses, in the same order as `powerOutputND.mat`. Separate source components are retained even when they share a bus. Their nameplate capacities replace the old 1,000 MW placeholders. Cascades continues to treat these scheduled non-gas components as non-dispatchable for frequency response.

The MAT profile arrays have buses/generators in rows and the 8,784 hours in columns. In `System.m`, `mpc.gencost` uses standard MATPOWER encoding: model 1 rows contain gas piecewise-linear point pairs; model 2 rows contain non-gas linear cost coefficients.

## Rebuild scope and source corrections

This case represents approximately the source model's 2005-2010 period, using its 2004 hourly chronology. The earlier Cascades preparation has been removed from the active dataset collection. The rebuild retained the network topology, branch ratings, UFLS table and frequency-control participation rules. The source's planned 2015-2020 `New` generation is excluded.

Generation profiles are matched to resource names and original source bus IDs, then translated to Cascades bus numbers. This corrects the shifted profiles (including Coulee hydro previously assigned to Craig), restores missing components, and includes baseline resources at buses 22 and 215.

The regional demand profiles and their bus participation factors are retained. The source's separate California Department of Water Resources (DWR) pumping demand is included using its published allocation (`Introduction`, row 107):

| Local bus | Source node | Share of DWR demand |
| --- | --- | --- |
| 38 | MESA CAL 20, 2438 | 51.2% |
| 116 | MIDWAY 20, 3835 | 26.0% |
| 151 | TESLA 20, 3933 | 22.8% |

The Introduction labels MIDWAY 20 as 3845; the source network and generator tables identify that node as 3835. The name and network mapping are used to resolve this source typo. DWR is water-pumping demand, not a new pumped-storage generator. It adds 9.347 TWh to the regional load total, giving 853.245 TWh over the year.

For 16 baseline wind/solar profiles, the final day's values equal the preceding day plus the corresponding `New` resource profile, within 0.1 MW rounding. Those 31 December profiles are replaced by their 30 December baseline values. One final-hour ROUND MT hydro value of -1 MW is replaced by the preceding valid value, 739.2 MW. The remaining source profiles are retained. The source explains that hydro profiles are outputs of PLEXOS simulations (`Introduction`, rows 77-81 and 90-91).

## Hourly dispatch

The supplied schedules were recalculated with standard MATPOWER DC OPF and its MATLAB Optimization Toolbox solver (`opf.dc.solver = 'OT'`). All 8,784 hourly solutions satisfy power balance, generator limits and the existing branch ratings, without demand shedding. The supplied MAT files are used during normal Cascades runs, so this offline solver choice does not change Cascades' solver configuration.

Gas costs use the source incremental heat-rate curves and its $5/GJ fuel-price assumption. The source assigns dispatch-priority heat rates of 1 to renewables/coal/nuclear and 5 to hydro, giving $5/MWh and $25/MWh respectively (`Introduction`, rows 44-46). Coal, nuclear, biomass, geothermal and generic renewable outputs are fixed. Wind and solar may be curtailed. Hydro may decrease to its source minimum stable output, or to its hourly profile when that profile is already below the minimum. The objective is economic dispatch, not an explicit minimum-curtailment objective.

The source base case commits all generators on (`Introduction`, rows 63-66). That assumption is retained: gas units with positive minimum output remain online, and there is no hourly unit-decommitment step. The resulting headroom is available to Cascades under the existing participation rules; it is not a separately procured reserve schedule. Unit commitment, inter-hour ramping and water-storage optimisation are outside this variant.

Annual non-gas output reduction is 3.459 TWh (0.505% of available energy). At hour 115, gas supplies 26.053 GW and transformer 207-206 carries 2.412 GW. These quantities describe the prepared operating point; the cascade calibration below leaves these schedules unchanged.

Separate source pumped-storage, fixed HVDC-transfer and interface-market features have not been introduced. The source also cautions that individual branch ratings inherited from the earlier reduced model are approximate (`Introduction`, rows 114-124). Further topology or protection calibration should use this corrected dataset as its starting point.

## Selected calibration and results

The selected result is the original **Case 4**, completed on 1 December 2026. Its local result package is [Results/WECC/Selected](../../Results/WECC/Selected), with:

- `Cascades_MC_DC_GA_01-Dec-2026_13-22.mat`: the saved uncalibrated and calibrated results;
- `configStandAlone.m` and `opti_23219742.log`: the original configuration and execution log;
- `RiskCurves/Selected_risk_curves.png` and `.fig`: the comparison with historical blackouts;
- `RiskCurves/comparison.csv`: descriptive scores and fitted thresholds.

The eight subsequent results from 2 December are retained in [Results/WECC/Additional_20261202](../../Results/WECC/Additional_20261202). These result folders remain local and Git-ignored; they are not part of the public dataset by default.

The GA fits voltage-dependent branch-tripping multipliers using 90 randomly selected operating hours and 200 initiating contingency sets per hour: 18,000 simulated events per candidate. The same hours and contingencies are used throughout that GA run. The population has 36 individuals and the search runs for 30 generations. The 115 and 287 kV multipliers are fixed at 1.3; the 230, 345 and 500 kV multipliers are searched over [1.0, 1.4]. The separate uncalibrated baseline uses 1.0 at every voltage level.

The objective is the one-dimensional Wasserstein distance between the empirical distributions of `log10(DNS / 1 MW)` for simulated and historical blackout events. The MW reference contains 191 positive blackout sizes. Event DNS below 0.1 MW is reported as zero before computing derived statistics. Zeros remain in the complete event results but are excluded from the blackout-only distribution comparison. Thus the plotted exceedance probability is conditional on a blackout; it is not an annual blackout probability.

| Quantity | Uncalibrated | Selected calibration | Historical reference |
| --- | ---: | ---: | ---: |
| Positive blackout events | 671 of 18,000 | 394 of 18,000 | 191 records |
| Log10 Wasserstein distance [decades] | 0.59363949 | 0.24139286 | — |
| Linear Wasserstein distance [MW] | 2,869.9432 | 287.4522 | — |
| Median blackout size [MW] | 1,392.2461 | 160.1368 | 300 |

The fitted objective decreases by 59.34% on this calibration sample. The selected thresholds are:

| Branch voltage [kV] | Multiplier | Search status |
| --- | ---: | --- |
| 115 | 1.300000000000000 | Fixed |
| 230 | 1.197285305670339 | Fitted |
| 287 | 1.300000000000000 | Fixed |
| 345 | 1.012706830426891 | Fitted |
| 500 | 1.000971175060592 | Fitted |

These are calibration-sample results. The fit does not establish unique parameters, a global optimum, or predictive accuracy. The median and parts of the tail still differ from the historical reference. In particular, the 500 kV threshold is only about 0.097% above the branch rating; it is an empirical fit, not a validated protection margin. The aggregate network, all-online gas assumption and settled-frequency treatment also limit physical interpretation.

Use `plotWECCEulerRiskCurves` to regenerate the selected plot from the saved results, or `plotWECCDecemberResults` to regenerate all eight additional comparisons and the selected plot. Both functions are in `14_Support_functions/Display_Saved_Results` and perform no cascade simulation. Scores from different calibration samples must not be treated as a controlled comparison.

## Run-specific parametrization

Select `lfName = 'WECC'` in a working configuration. The archived Case 4 configuration still says `WECC_rebuilt`, its name at execution. Run this dataset with the DC model; its data are unsuitable for AC studies. The following settings describe the selected run rather than the earlier common-threshold study.

| Setting | Value | Meaning |
| --- | --- | --- |
| `cp.symMod` | `'DC'` | DC cascade model. |
| `cp.f0` | `60` | Nominal frequency in Hz. |
| `cp.D_coeff` | `2.5` | Load sensitivity: percent of load per Hz. |
| `cp.S_area` | `0` | Calculate the frequency characteristic from the modelled system. |
| `cp.reservIn` | `0` | No reserve schedule is supplied; use available capability. |
| `cp.fcMethod` | `1` | Regional frequency control. |
| `cp.ocMethod` | `1` | Corrective overload redispatch disabled. |
| `cp.btr` | `[1 1 1 1 1]` before calibration | The baseline in the saved run. For a calibrated CFS study, use the fitted vector below. |
| `cp.branTripType` | `0` | Deterministic overload tripping. |
| `cp.branFailMethod` | `1` | Trip all overloaded branches simultaneously. |
| `cp.bfp` | `0.001` | Study sampling assumption, not an estimated WECC failure rate. |
| `cp.comRef` | `{'refDL_Data', ''}` | Compare with the historical blackout reference. |
| `cp.useResidualDNS` | `false` | Total demand not served (DNS), consistent with the reference. |
| `cp.dnsResType` | `2` | Compare DNS in MW. |
| `cp.distM` | `7` | Wasserstein distance. |
| `cp.logDNS` | `true` | Apply the distance to log10 blackout sizes. |
| `cp.dnsCutoffMW` | `0.1` | Set aggregate event DNS below 0.1 MW to zero in post-processing. |

The original copied configuration does not explicitly assign `distM`, `logDNS` or `dnsCutoffMW`; the saved result records their effective values above. Set them explicitly when recreating these study settings with the current implementation. Reading that configuration alone is therefore insufficient to reconstruct the effective objective.

| Calibration/sampling setting | Value |
| --- | --- |
| `cp.selMethod`, `cp.calPar`, `cp.SOA` | `2`, `1`, `'GA'` |
| `cp.nH`, `cp.nC` | `90`, `200` |
| `cp.hourSel`, `cp.contSel` | `1`, `2` (random hours; a separate contingency list per hour) |
| `cp.contBranchSel`, `cp.contGenSel`, `cp.contGenSelDer` | `1`, `0`, `0` (branch initiating outages only) |
| `cp.contGeog`, `cp.hidFail` | `0`, `0` |
| `cp.niter`, `cp.popsize` | `30`, `36` |
| `cp.btrb` | `[1.3 1.3; 1 1.4; 1.3 1.3; 1 1.4; 1 1.4]` |
| `cp.btrOPF`, `cp.seasonalRateType` | `0`, `0` |
| `cp.parall` | `2` (parallel event evaluation) |
| `cp.zoneCoeff`, `cp.zones`, `cp.zoneRes` | `10`, `[]`, `2` |
| `cp.addDcLine`, `cp.combReservs` | `0`, `0` |
| `cp.legacyMatpower`, `cp.enforceQLims`, `cp.oltc.enable` | `1`, `0`, `0` |
| `cp.saveRef.HC`, `cp.saveRef.DL` | `0`, `0` |

For a CFS evaluation with the selected calibration, select the CFS workflow (`cp.selMethod = 1`) and use:

```matlab
cp.btr = [1.3 1.197285305670339 1.3 1.012706830426891 1.000971175060592];
```

Thresholds are ordered by ascending branch voltage: 115, 230, 287, 345 and 500 kV. A contingency set may contain more than one initiating branch outage; the sampler redraws sets with no initiating outage. The sampling parameter `bfp` therefore does not make the positive-event fraction an observed annual failure rate.

No RNG seed or original Case 4 `refHC` file is retained in this package. The saved results reproduce the figure exactly; a fresh GA run with the same counts need not reproduce the original hours, outages or optimum. The separate `refHC_train.mat` sample should not be substituted and described as an exact Case 4 replay.

The plan assumes a 1.5% load change per 1% frequency change. At 60 Hz, this gives `D_coeff = 1.5 * 100 / 60 = 2.5` percent per Hz. This is a study assumption, not a measured coefficient for the reduced case. Retain the current bounded frequency formula and unit-participation rules.

For paired comparisons, reuse the same operating hours and initiating contingencies. The historical reference contains blackout events only, so distribution comparison uses positive simulated DNS; saved outcomes and overall statistics retain safe events.

## UFLS data and scope

The rows of `mpc.UFLStable` in `System.m` contain the lower and upper frequency-drop limits in Hz below nominal, followed by the share of original load retained:

```matlab
% Drop from (Hz), drop to (Hz), share of original load retained
[0.9  1.1  0.947;
 1.1  1.3  0.888;
 1.3  1.5  0.823;
 1.5  1.7  0.756;
 1.7  2.5  0.689]
```

The first stage starts at a 0.9 Hz drop (59.1 Hz). Retained shares are cumulative from the original demand: for example, `0.888` retains 88.8% after shedding the first two blocks.

This representation applies the main fast-block scheme uniformly. Regional schemes, relay delays, delayed shedding and automatic load restoration are not represented. The final 2.5 Hz cutoff retains the Cascades convention; it is not a published WECC collapse threshold. Frequency is a settled estimate, not a simulated transient minimum.

