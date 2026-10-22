
%% ====================================================================== %
%                              CASCADES                                   %
%    A PLATFORM FOR POWER SYSTEM SECURITY ANALYSYS AND GRID EXPANSION     %
%_________________________________________________________________________%
% @RRE Lab, ETH Zurich
% Developed by:       Blazhe Gjorgiev
% Major contributors: Andrej Stankovski 
% Other contributors: Behnam Akbari, Bing Li, Joe Wengler, Alexander David, 
%                     Giovanni Sansavini. Other contributors are acknowledged 
%                     within the individual functions/scripts, where their  
%                     specific contributions are indicated.
% Contact:            Blazhe Gjorgiev,    gblazhe@ethz.ch
%                     Andrej Stankovski,  andrejst@ethz.ch
%                     Giovanni Sansavini, sansavig@ethz.ch


%% Platform introduction
% The Cascades platform consists of:
% (1) Cascading failure simulation (CFS) model
% (2) Transmission system expansion planning (EP) method
% (3) Power system vulnerability method (SV)
% (4) Method for calibration of the CFS model (MC)

% The CFS model is the core of the platform. All the methods use the CFS to 
% evaluate their objective. 

%% (1) Cascading failure simulation (CFS) model
% The module simulates the evolution of cascades in a power system after initial contingencies.

% The model is characterized by the following functions:
%	* Simulates failure scenarios which may trigger a cascading event;
%	* Identifies if there is island operation in the system;
%	* Deploys generating reserves to restore the power generation/consumption 
%     balance in the case of power imbalance in the system or the islands generated;
%	* Conduces load shedding when the frequency exceeds the acceptable 
%     threshold or the voltage magnitude at a bus is under a predefined limit;
%	* Identifies blackout conditions in island operation when the power 
%     imbalance in the island causes frequency instability;
%	* Computes the load flow change on the transmission lines using power flow methods;
%	* Disconnects lines/transformers when line rating is reached;
%   * The CFS are performed for either 1) a single-zone system or 2) a multi-zonal system.

% The model is providing various system security metrics, such as the 
% demand nod served (DNS), risk curve, cascading failure risk, the   
% distribution of line/transformer failure occurrences, cascade development,   
% i.e., cascading stages, the impact of branches (lines/transformers) on  
% cascade development, the frequency of branch overload, etc.

% Three cascading failure simulation (CFS) models are available to choose from:
%   1. AC model      - uses Matpower for the AC power flows and AC-OPF;
%                      Stochastic options are available, only within the branch
%                      tripping mechanism hidden failures.
%   2. DC model      - uses Matpower for the DC power flows and DC-OPF;
%                      Stochastic options are available, only in the direction of branch
%                      tripping mechanism.
%   3. AC Stochastic - fully stochastic model, including sampling for wind and 
%                      solar, performing stochastic AC power flows (linearized),
%                      performing stochastic frequency control, and stochastic 
%                      tripping thresholds are also available.
%                      NOTE: This model is not fully implemented in Cascades at this point!

%% (2) Transmission system expansion planning methods
% The objective of the transmission system expansion planning methods is to 
% provide an expansion plan that satisfies predefined system security or  
% given budget for grid expansion. The predefined system security can be  
% either the amount of demand not served from historical data or the amount  
% of demand not served obtained by simulations for a reference system 
% configuration.
% Two expansion planning models are available:
%   1. Optimization based method – use optimization tools such as GA, NSAGAII 
%      and Jaya to perform a search for the best system configuration. The 
%      model can upgrade existing branches (lines, transformers), build new
%      branches if data is provided, and do both. This model also considers 
%      the cost of expansion planning, ether as a separate objective or as 
%      weight being imposed on each solution. If a budget is provided the 
%      solution is found within the assigned budget. Furthermore, three
%      optimization procedures are employed:
%      * Genetic Algorithm (GA);
%      * Jaya Optimization Algorithm;
%      * Non-dominated Sorting Genetic Algorithm II (NSGAII).
%      The GA and Jaya are used for single objective optimization, while
%      NSGAII is used for multi-objective optimization, i.e. the security
%      of supply and the investment cost are considered as separate objectives.
%   2. Importance list method – uses the insights from the cascading failure 
%      analyses model to derive expansion strategies, i.e. two concepts are 
%      used. The first concept is based on the branch failure impact on the 
%      DNS, for which the cascading failure model records all events where 
%      an initial contingency results in a load shedding. The second concept 
%      is based on the frequency of line overload for which the cascading 
%      failure model records all line overloads occurring after an initial 
%      contingency. Thus, three importance lists are created: failure impact
%      on the DNS, the frequency of line overload, and a hybrid list. Each 
%      list is tested to find the best expansion plan. 

%% (3) Power system vulnerability method (NOT in open-source)
% The objective of the vulnerability method is to find the set of lines that will
% cause the highest DNS in the system. In other words we search for the
% double, triple, quadruple, quintuple, etc. set of lines/transformers that
% if tripped will results in the highest DNS. Two objective functions are
% available: 
% (1) maximize the average DNS over all of the simulated hours
% (2) find the maximum DNS at any hour
% The optimization problem is solved as a single objective and the 
% Genetic Algorithm (GA) and Jaya are used as optimizers.

%% (4) Method for calibration of the CFS model
% The objective of the calibration method is to minimize the difference 
% between the statistics of the real and simulated cascades for calibrating 
% the appropriate values of the tuning parameters (line failure probability 
% and line tripping threshold), which produce cascading outages that are 
% consistent with the cascading outage statistics. 
% The user can choose from a single tripping threshold or multiple thresholds.
% When choosing multiple thresholds, the algorithm automatically detects the 
% voltage level of each component and assigns the thresholds as decision 
% variables. Also, one can select to optimize based only on the thresholds
% or the failure probabilities, or both.
% Two objective functions are available: 
% (1) minimize the difference between the historical and the simulation
%     based DNS distributions;
% (2) minimize the difference between the historical and simulation
%     based line failure occurrence distributions.
% The calibration problem can be solved as a single and multi-objective
% optimization problem. The Genetic Algorithm (GA), Jaya are available to 
% deal with single objective optimization problem and NSGAII to deal with  
% multi-objective optimization problem.

%%
%          READ THE INSTRUCTIONS BEFORE BEGINNING!!!
%__________________________________________________________________________
% Read carefully the instructions provided in the config scripts, which
% configure the control parameters, before you decide to run any of the CFS 
% Models or any of the provided Methods!

% A full description on the models and methods and a brief user manual are 
% available in this folder.

% It must be clear what simulations/analyses the user wants to perform and 
% if the necessary data is available!
% Set the input parameters according to needs and available data set.
% The formatting instructions for the data set can be found in the createDS.m 
% script (08_Data_structures folder), where the available data is 
% processed before any simulations are run.

% Expect warnings and errors if the necessary data and input settings are
% not adequate. In some cases the simulations may be interrupted while in
% others the control parameters/flags are automatically adjusted and an 
% adequate warning (NOTE) is given in the MATLAB command window.
%
% ======================================================================= %

%%    USE THIS SCRIPT FOR STAND-ALONE RUN OF THE CASCADES PLATFORM       %%

%% Begin
clear
close all
strCas = tic; % timer

% Set paths
addpath(genpath(pwd))

%% Set the execution of the Cascades
runType = 1;
% 1 full execution of the Cascades: CFS model with or without any 
%   of the selected methods (e.g., expansion planning, model calibration)
% 2 test run of the CFS: test single set or multiple sets of
%   contingencies for a given hour

%% Set the data source
datSour = 1;
% 1 all system data comes form the local data folder
% 2 all system data comes from the MySQL database
% 3 hybrid local/database input is not implemented

%% Database specifications
% Database name
dbName = []; % 'nexus_disagg_nuc50'
% [] if data is not pulled from database

% Scenario number
scenNo = 1;

%% Establish connection with database
[ wspace, conn ] = estabConn( dbName, scenNo );

%% Initialize Cascades
Cascades = CascadesModule(wspace, conn, runType, datSour );

%% Run Cascades
Cascades.run();

%% Save results
cascadesResults = Cascades.res;
save(setFileFolder(Cascades,1),'cascadesResults')

%% End
disp(' ')
disp(['The execution of Cascades ended in ', num2str(toc(strCas)), ' (s).'])
disp(' ')