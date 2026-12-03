# Cascades

Cascades is an open-source MATLAB platform for power system security analysis and transmission expansion planning. It helps researchers and practitioners study how grids respond to component outages under different operating conditions, compare grid expansion plans, and assess the security implications of generation and dispatch choices.

The platform combines AC and DC cascading failure simulation with expansion-planning and model-calibration methods. It supports single-zone and multi-zonal systems, supplied or calculated dispatch, and standalone or interfaced studies.

Development, [issues](https://gitlab.com/gblazhe/cascades/-/issues) and [merge requests](https://gitlab.com/gblazhe/cascades/-/merge_requests) are hosted on GitLab. If you found Cascades on GitHub, please submit proposed changes on GitLab. See the [versioned source for v1.2.0](https://gitlab.com/gblazhe/cascades/-/tree/v1.2.0).

## Contents

- [Models and methods](#models-and-methods)
- [Installation](#installation)
- [Quick start](#quick-start)
- [Running a study](#running-a-study)
- [Input data and examples](#input-data-and-examples)
- [Results](#results)
- [Documentation](#documentation)
- [Testing](#testing)
- [How to contribute](#how-to-contribute)
- [Contributors](#contributors)
- [To cite](#to-cite)
- [Disclaimer](#disclaimer)
- [License](#license)

## Models and methods

### Cascading failure simulation

The CFS model follows a cascade after initiating branch or generator outages and generator deratings. It identifies islands, deploys reserves, applies frequency controls and load shedding, and recalculates power flows as branches trip. AC simulations also represent voltage constraints, under-voltage load shedding and on-load tap changers. Branch-tripping and hidden-failure options allow stochastic behavior.

Both AC and DC models use MATPOWER power flow and optimal power flow. Single-zone and multi-zonal control options support studies ranging from individual systems to interconnected grids. These are power-flow-based cascade models; they do not replace detailed dynamic stability simulations.

### Transmission expansion planning

Expansion planning evaluates network reinforcements against security objectives and investment constraints. Two approaches are available:

- **Optimization-based planning** uses GA, Jaya or NSGA-II to search existing-branch upgrades and, when supplied, candidate branches.
- **Importance-list planning** uses branch contributions to DNS and overload occurrence to propose and evaluate reinforcements.

Security objectives can use distribution comparisons or targets for mean demand not served and upper-tail conditional value at risk (CVaR). Configuration choices, budgets and candidate-selection strategies are described in the [configuration guide](16_Documents/Additional_descriptions/Configuration_guide.md#expansion-planning).

### Model calibration

Calibration adjusts selected AC branch-rating and failure-probability parameters to reduce differences between simulated and reference blackout statistics. GA and Jaya support single-objective searches, while NSGA-II supports multi-objective calibration. The CFS model supplies the simulated consequences used by both calibration and expansion planning.

The public repository includes CFS, expansion planning and calibration. The vulnerability-search method referenced in some configuration scripts is a private extension. The `ACsto` model is a placeholder and is not implemented.

## Installation

- **MATLAB:** development spans R2016a through R2025b; R2024a or R2025b is recommended. Compatibility with older releases is not assured.
- **MATPOWER:** install [MATPOWER](https://matpower.org/) and add it to the MATLAB path. Cascades supports versions 7 and 8, including the legacy formulation option in version 8.
- **Optional solvers:** Cascades uses IPOPT when available and falls back to MATPOWER's built-in MIPS solver. [OPTI](https://github.com/jonathancurrie/OPTI) provides access to IPOPT and other options. Additional solvers require their own installation and licenses; see the [AC solver wrapper](02_CFS_model_AC_&_DC/AC/runSolvACOPF.m) and [DC solver wrapper](02_CFS_model_AC_&_DC/DC/runSolvDCOPF.m) for supported choices and fallback behavior.

The [user manual](16_Documents/User_manual/Cascades_User_Manual_v1.pdf) gives installation and data-format instructions. Numerical results can vary with MATLAB, MATPOWER and solver versions; record these versions with your study.

## Quick start

1. Download or clone the repository and open its root folder in MATLAB.
2. Install MATPOWER and check that it is on the MATLAB path.
3. In [`runCascades.m`](runCascades.m), set `runType = 2` for a sample run and `datSour = 1` for local input files.
4. Keep `lfName = 'IEEE118'` in [`configStandAlone.m`](configStandAlone.m), then run `runCascades.m`.

The sample uses the hour and contingencies defined in [`configSampleRun.m`](configSampleRun.m). It is intended to demonstrate a run. Use the [verification suite](#testing) to check the installation and larger samples for a substantive study.

## Running a study

### Standalone

Use `runCascades.m` with `runType = 1` for a full run. Configure the system, AC/DC model, operating hours, contingencies and reporting in `configStandAlone.m`. `cp.selMethod` selects the workflow:

| Value | Workflow |
|---|---|
| `0` | Cascading failure simulation |
| `1` | Transmission expansion planning |
| `2` | Model calibration |

Local-file and MySQL inputs are supported. Combined local/database input is not implemented. The configuration files describe the parameter options and their data requirements.

### Interfaced

[`CascadesModule.m`](01_Run_models_&_methods/CascadesModule.m) provides the wrapper for exchanging grid, dispatch, demand, reserve and investment data with other models, as in Nexus-e. Use [`configNexuse.m`](configNexuse.m) for this workflow. Standalone and interfaced runs share the same CFS and EP implementations; CentIv is external to this repository.

The interface supports coordinated generation and transmission planning by assessing the grid and operating conditions supplied by the external model. The [configuration guide](16_Documents/Additional_descriptions/Configuration_guide.md#interfaced-studies) describes investment exchange and iteration settings.

## Input data and examples

Input data describe the buses, branches, generators and operating conditions. Cascades uses MATPOWER-style grid structures and can read local MAT/XLSX data or database inputs. Dispatch, demand profiles, reserves and component-failure probabilities can be supplied where available; the configuration determines how missing optional inputs are handled.

Example systems are stored in [`10_Power_system`](10_Power_system), including IEEE24, IEEE39, IEEE118, IEEE118_RRE, IEEE300 and PEGASE. **IEEE118** is the recommended starting example and a template for preparing a dataset. **IEEE118_RRE** provides a modified generation mix and supplied hourly dispatch in `System.xlsx`. Consult each system's documentation before using it in a study. The rebuilt [WECC case](10_Power_system/WECC/README.md) includes hourly demand and generation profiles and runs only with the DC model. Its README documents data sources, calibration settings and upstream source terms.

The frozen [`Test_Fixture`](15_Test/Fixtures/Test_Fixture/README.md) is reserved for automated tests. Confidential real-system datasets used in other studies are not distributed here.

## Results

Outputs include demand not served (DNS), exceedance-probability curves, cascade stages, branch outage and overload statistics, branch importance rankings, reserve use, AC voltage violations, and risk/resilience measures. Expansion runs also return the selected network and investment information. Reporting, plotting and saving options are controlled by the configuration files.

Use consistent operating conditions, consequence definitions and reference data when comparing studies. The [configuration guide](16_Documents/Additional_descriptions/Configuration_guide.md) explains how to select and interpret the security measures, compare simulation results with historical observations, and inspect supporting branch statistics.

Results depend on the input data, modeled controls, operating hours and sampled contingencies. Planning results should be checked on independent events and operating conditions before drawing conclusions about a final network.

## Documentation

The [documentation index](16_Documents/README.md) lists manuals, detailed functionality descriptions, verification guidance and release notes.

- [User manual](16_Documents/User_manual/Cascades_User_Manual_v1.pdf): installation, input structures and execution.
- [Platform description, v5](16_Documents/Platform_description/Cascades_Platform_Description_v5.pdf): model formulations, algorithms and case studies.
- [Configuration and interpretation guide](16_Documents/Additional_descriptions/Configuration_guide.md): detailed study options and result interpretation.
- [Verification and study runs](16_Documents/Verification/Testing.md): test coverage, individual suites and longer study helpers.
- [Release notes](16_Documents/Release_notes/CHANGELOG.md): changes and compatibility notes for each release.

## Testing

From the repository root in MATLAB, open [`15_Test/runCascadesTests.m`](15_Test/runCascadesTests.m) and run it. The suite covers CFS, controls, data handling, sampling, planning, calibration, interfaces and reporting. A successful run reports zero failures and zero incomplete tests.

Tests use controlled fixtures and small or larger MATPOWER networks. Scratch outputs use temporary folders with automatic cleanup; the checkout can be read-only. Some checks require MATLAB graphics. The public suite does not require CentIv or private vulnerability code. These checks verify software behavior, not scientific validity or global optimizer convergence. See the [testing guide](16_Documents/Verification/Testing.md) for focused suites and full-run studies.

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

- James Ciyu Qin
- Ambra Van Liedekerke
- Alexander Lindner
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
If you use Cascades in your research, please cite the software using the BibTeX entry in [`CITATION.bib`](16_Documents/Citation/CITATION.bib) and identify the version used in your study. The same citation metadata are also available in [`CITATION.cff`](CITATION.cff).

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

