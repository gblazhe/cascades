# Cascades

Cascades is an open-source platform for power system security analysis and grid expansion planning. It is intended for power system researchers and industry practitioners interested in stress-testing the security of current and future power grids. In particular, Cascades enables users to evaluate system behavior under a wide range of operating conditions and grid outage scenarios, thereby quantifying systemic responses. Through these analyses, Cascades can provide insights into the system’s susceptibility to cascading failures, identify vulnerabilities (such as transmission lines, transformers, and power plants), and evaluate existing or proposed grid expansion plans. Furthermore, it can also be used to assess the adequacy of dispatchable reserves, identify buses requiring additional voltage support due to frequent under- or over-voltage conditions, examine existing under-frequency and under-voltage loadshedding schemes, and evaluate component tripping thresholds. Finally, Cascades supports the evaluation of the system security implications of policy-driven generation expansion plans stemming from the energy transition.

## Contents
- [Description](#description)
- [Installation](#installation)
- [Usage](#usage)
- [Example test systems](#example-test-systems)
- [How to contribute](#how-to-contribute)
- [Contributors](#contributors)
- [To cite](#to-cite)
- [Disclaimer](#disclaimer)
- [License](#license)

## Description 
Cascades consists of:
- Cascading failure simulation (CFS) model;
- Transmission system expansion planning (EP) method;
- Power system vulnerability (SV) method;
- Method for calibration of the CFS model (MC).

The CFS model is the core of the platform. All the methods use the CFS to evaluate their objectives. Detailed description of the models and methods, and example results, you will find in the [Cascades platform description](Cascades_Platform_Description_v4)).

### Cascading failure simulation (CFS) model
The model simulates the evolution of cascading failures in a power system following initial contingencies. It is characterized by the following functions:
- Simulates failure scenarios which may trigger a cascading event;
- Identifies if there is an island operation in the system;
- Deploys generating reserves to restore the power generation/consumption balance in the case of a power imbalance in the system or the islands generated;
- Conduces load shedding when the frequency exceeds the acceptable threshold or the voltage magnitude at a bus is under a predefined limit;
- Identifies blackout conditions in island operation when the power imbalance in the island is so large that it causes frequency instability;
- Computes the load flow change on the transmission lines using power flow methods;
- Disconnects lines/transformers when line rating is reached;
- The CFS is performed for either 1) a [single-zone system](https://www.sciencedirect.com/science/article/pii/S0378779621006660) or 2) a [multi-zonal system](https://ietresearch.onlinelibrary.wiley.com/doi/full/10.1049/gtd2.12565).

The model provides various system security metrics, such as the demand nod served (DNS), risk curve, cascading failure risk, the distribution of line/transformer failure occurrences, cascade development, i.e., cascading stages, and the impact of branches (lines/transformers) on cascade development, branch overload frequency, over/undervoltage, etc.

Three cascading failure simulation (CFS) models are available to choose from:
- AC model - uses Matpower for the AC power flows and AC-OPF; Stochastic options are available, only within the branch tripping mechanism and hidden failures.
- DC model - uses Matpower for the DC power flows and DC-OPF; Stochastic options are available, only within the branch tripping mechanism and hidden failures.
- AC Stochastic - fully stochastic model, including sampling for wind and solar, performing stochastic AC power flows (linearized), performing stochastic frequency control, and stochastic tripping thresholds are also available. NOTE: This model is not yet fully implemented in Cascades.

## Installation
Detailed description on how to setup the code, structure your data, and use cascades is provided in the [User Manual](Cascades_User_Manual_v1)).

### MATLAB
Cascades is developed in MATLAB 2016a through 2025b. However, it is not verified whether the latest code updates remain viable in older versions of MATLAB. Therefore, we recommend a newer version of MATLAB (2024a - 2025b).

### MATPOWER
Cascades relies on MATPOWER for PF and OPF. MATPOWER is an open-source platform for PF and OPF analyses, among others. Before starting with Cascades, download it from the [MATPOWER website](https://matpower.org/) and install it on your PC (the installation allows adding paths to MATLAB). Cascades works with both MATPOWR versions 7 and 8. However, our tests show that the execution speed is significantly better with version 7. Nevertheless, Cascades can be set to use the legacy code when using version 8. This means that although version 8 is installed, the model will use version 7 functionalities. In configStandAlone.m/configNexuse.m, the user can set the Matpower settings. Please note that slight inconsistencies may occur when using different versions of MATPOWER/MATLAB. Usually, there is nothing noticeable. However, if you notice something, we encourage you to investigate and contact us with your findings.

### OPTI
A useful open-source toolbox to have is [OPTI](https://github.com/jonathancurrie/OPTI). It allows you to solve the OPF using other solvers, such as IPOPT, in addition to the default MIPS solver. Our analyses show that in certain edge cases, `IPOPT' can perform better. Cascades enables the utilization of MIPS, Fmincon, IPOPT, Knitro, MINOPF, and 'TSOPF' for AC OPF and MIPS, IPOPT, Gurobi, CLP, CPLEX, MOSEK, and BPMPD for DC OPF. The user can select the preferred solver. Then, the code checks if the item is available and, if not, proceeds to the next available item on the list above. Note, you need to have the installation/licenses for these solvers in order to use them. For more details, check runSolvACOPF.m and runSolvADCOPF.m in 02\_CFS\_model\_AC\_\&\_DC folder for AC and DC simulations, respectively.

## Usage 

### Standalone
In a standalone mode, Cascades is executed via the runCascades.m script. The script contains several flags, allowing the user to choose: 1) the execution type (full or test mode) and 2) the data source (Local, MySQL, or combined). The full execution of Cascades allows the user to configure the model run through the configStandAlone.m script, which serves as a configurator. The script allows the user to select from the various run options available to the model. The user can choose to run the CFS (AC or DC) or any of the aforementioned methods. The user must select the system to run by typing the name of the folder containing the input data. The script provides a detailed description of all the input parameters. Therefore, read them carefully. If there is an inconsistency between the selected parameters and the available data, the model will provide a warning or a descriptive error with accompanying instructions. The test mode enables users to add a set of contingencies for a specific loading condition and observe their impact.

### Interfaced
Besides the standalone version, Cascades can be run in an interfaced mode, where data is exchanged with other models (as in Nexus-e~\cite{gjorgiev2022nexuse}). In this mode, the link is established through the wrapper class (CascadesModule.m) in 1\_Run\_models\_methods. The model run is configured via the configNexuse.m script.

## Example test systems
In the Cascades repository (under 10\_Power\_systems), we store several test case systems, including IEEE24, IEEE39, IEEE118, IEEE118\_RRE, IEEE300, and PEGASE. The IEEE118 is the most comprehensive system with potential data that Cascades can utilize. Therefore, it is recommended for new users to get started with the platform. Nevertheless, it can serve as a template for formatting and setting your dataset. The IEE118\_RRE is a highly modified version of the IEEE118 system. It comprises a diverse range of dispatchable and non-dispatchable power sources. Additionally, the dispatch is provided in the System.xlsx file, allowing Cascades to use it without running the OPF. The dispatch is produced with an electricity market model, after which a re-dispatch is executed to produce an N-secure power grid. A detailed description is provided for both IEEE118 versions in their respective folders. Cascades have been utilized on real systems; however, due to NDAs, these data can not be open-sourced.

## How to contribute
This page describes the typical workflow of developing a new feature for Cascades.

Start with an issue
Gitlab issues are used to design and discuss a potential feature, or a fix. When starting working on a development, make sure to have a corresponding open issue. You can pick an existing issue to start working on it or you can create an issue corresponding to your needs.

[Fork the repository](https://docs.gitlab.com/user/project/repository/forking_workflow/):
We ask contributors to fork the repository and work from them.

Create a new branch: 
Create a new branch out of the latest master branch. Name the branch such that it's relevant to the issue you are working on.

Open a Merge Request:
Open a merge request for your branch into the master branch and make sure your code has been reviewed. If relevant, please provide a database name to be used to see the effects of your branch. You can then merge your branch, congratulations!

## Contributors 
This repository came with a clean commit history so as to remove elements we were not willing to share. Nevertheless, Cascades has been built commit after commit by the following contributors:

Developed by:
- Blazhe Gjorgiev

Major contributors:
- Andrej Stankvski

Other contributors: 
- Behnam Akbari
- Bing Li
- Joe Wengler
- Alexander David, 
- Giovanni Sansavini. 

Additional contributors are acknowledged within the individual functions/scripts, where their specific contributions are indicated.

Contact:            
- Blazhe Gjorgiev,    gblazhe@ethz.ch
- Andrej Stankovski,  andrejst@ethz.ch
- Giovanni Sansavini, sansavig@ethz.ch

## To cite
Please cite one or multiple of the following papers:

- Gjorgiev, B., Sansavini G., (2022) Assessing power system vulnerability using cascading failure analysis. Reliability Engineering & System Safety, vol. 204. [available here](https://www.sciencedirect.com/science/article/pii/S0951832021005834)

- Gjorgiev, B., David, A.E., & Sansavini, G. (2022). Cascade-risk-informed transmission expansion planning of AC electric power systems. Electric Power System Research, vol. 217. [available here](https://www.sciencedirect.com/science/article/pii/S0378779621006660) 

- Stankovski, A., Gjorgiev, B., & Sansavini, G. (2022) Multi‐zonal method for cascading failure analyses in large interconnected power systems. IET Generation, Transmission & Distribution, vol. 16. [available here](https://ietresearch.onlinelibrary.wiley.com/doi/full/10.1049/gtd2.12565)

- Raycheva, E,*., Gjorgiev, B,*., Hug, G., Sansavini, G., & Schaffner, C. (2023). Risk-informed coordinated generation and transmission system expansion planning: A net-zero scenario of Switzerland in the European context. Energy, vol. 280. [available here](https://www.sciencedirect.com/science/article/pii/S0360544223014846)

- Gjorgiev, B., Garrison, J.B., Han, X., Landis, F., van Nieuwkoop, R., Raycheva, E., Schwarz, M., Yan, X., Demiray, T., Hug, G., Sansavini, & G., Schaffner, C. (2022). Nexus-e: a platform of interfaced high-resolution models for energy-economic assessments of future electricity systems. Applied Energy, vol. 307. [available here](https://www.sciencedirect.com/science/article/pii/S030626192101463X)

## Disclaimer
The Cascades platform and its associated scripts are provided under an open-source license. The developers and contributors do not guarantee the accuracy, completeness, or suitability of the software for any specific purpose. Users are responsible for verifying results, validating outputs, and ensuring appropriate application of the platform. Neither the project owners nor contributors can be held liable for errors, misinterpretations, or any consequences arising from the use or misuse of this software.

## License
This project is licensed under the [Apache License 2.0](LICENSE).

