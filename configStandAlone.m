function [ cp ] = configStandAlone(stA)
% configStandAlone is a config file that sets all control parameters (cp)
% needed to run the Cascades platform in a stand alone

% Inputs:       no inputs

% Outputs:      
% cp            a data structure containing all of the control
%               parameters/flags. Note some input data, e.g., failure
%               probabilities are present as well.

%% History of changes/modifications/upgrades
% When              % Who               % What
% 22.08.2019        B.Gjorgiev          Created
% 30.07.2026        B.Gjorgiev          Clarified mean-CVaR list expansion (assisted by Codex, Sol 5.6)
% 25.10.2026        B.Gjorgiev          Added the total/residual DNS selection (assisted by Codex, Astra 6.0)

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
%
%          INPUT PARAMETERS AND DATA FOR RUNING CASCADES
%
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
    %%
    %          PATHS AND ACCESS TO DATA
    %__________________________________________________________________________
    %% Select system
    % Select the folder containing the reference and/or the power system data 
    lfName = 'IEEE118'; % e.g., 'IEEE24', 'IEEE39', 'IEEE118', 'IEEE118_RRE', 'IEEE300', 'PEGASE'

    % Add and save the power system data path
    cp = setPSpath(lfName,stA);

    %%
    %          CASCADING FAILURE SIMULATIONS (CFS) MODEL
    %__________________________________________________________________________
    %% Select CFS model
    cp.symMod = 'AC'; 
    % 'AC'    for AC model
    % 'DC'    for DC model.
    % 'ACsto' for AC stochastic. DO NOT USE (the model is not set yet).
    
    %% System nominal frequency
    cp.f0 = 50; % Hz

    %% Simulate DC lines existing in the data
    cp.addDcLine = 0;
    % 0 for No
    % 1 for YES

    %%
    %          METHODS: EXPANSION, VULNERABILITY, CALIBRATION
    %__________________________________________________________________________
    %% Select method
    cp.selMethod = 0;
    % 0 do not perform additional action
    % 1 perform expansion planning (EP)
    % 2 perform CFS model calibration (MC)
    % 3 perform power system vulnerability assessment (SV)
    %   This option requires the non-public SV implementation and is
    %   unavailable in the public repository.

    %%
    %          TRANSMISSION EXPANSION PLANNING (TEP)
    %__________________________________________________________________________
    %% Select expansion planning model
    cp.expMethod = 2;
    % 1 use Optimization based expansion planning routine
    % 2 use Importance list based expansion planning routine

    %% Expansion with new branches
    cp.expType = 1;
    % 1 upgrade existing branches only
    % 2 select from a list of candidate branches only (existing or new corridors)
    % 3 upgrade existing branches and select from a list of candidate branches

    % expType = 2 & 3 are only possible with the Optimization base expansion 
    % planning, i.e. expMethod = 1

    %% Expansion budget
    cp.budget = 0;
    % For list-based expansion, a positive value activates budget-driven
    % planning. Expansion is attempted even when the initial risk is adequate
    % and continues while ranked upgrades fit within the remaining budget.
    % In this mode, the risk target, noUpgs and the usual iteration limit do
    % not stop expansion. The budget remains a strict upper limit: branches
    % are considered in importance order and later cheaper branches are not
    % selected when the next ranked branch is unaffordable (strategies 0-3).
    % Strategy 4 can consider other affordable shortlist alternatives.
    % Set to 0 for risk-driven planning. An unmet noUpgs minimum also keeps
    % expansion active; risk alone can request at most ten iterations.
    % Positive budgets require finite positive branch cost and length data.

    %% Type of contingencies for expansion
    cp.contType = 1;
    % 1 use the same set of contingencies - stable convergence, reduced exploration
    % 2 use different set of contingencies - difficult convergence, increased exploration
    % NOTE! With contType = 2, candidates compared by strategy 0 currently
    % receive independently generated contingencies. Use contType = 1 when
    % candidates must be compared on exactly the same initiating events.

    %% Expansion-planning risk policy
    cp.epRiskPolicy = 'mean-cvar';
    % 'distance' uses the signed distribution difference selected in diffEstimation.
    % 'mean-cvar' requires both mean DNS and upper-tail CVaR to meet the
    % reference target. List EP ranks each iteration by mean DNS, or by CVaR
    % once only its target remains unmet. An intermediate upgrade may
    % temporarily worsen either quantity.
    % Note: The selected policy applies to list- and optimization-based expansion planning only.

    % mean-cvar policy parameters
    cp.cvarLevel = 0.99;          % upper 1% expected DNS (CVaR99)
    cp.epRisk.meanTolerance = 0;  % mean-DNS reference-target deadband
    cp.epRisk.cvarTolerance = 0;  % CVaR reference-target deadband
    cp.epRisk.minTailSamples = 20;
    % Tolerances are in MW when dnsResType = 2 and in normalized DNS units
    % when dnsResType = 1. Increase the number of events if the effective
    % CVaR tail contains fewer than minTailSamples observations.

    %%
    %          POWER SYSTEM VULNERABILITY METHOD
    %__________________________________________________________________________
    %% Set the contingencies for which max DNS search will be performed
    cp.searCon = 2;
    % NOTE! Select two or more contingencies. The algorithm will search for the
    % contingencies that will have the highest impact on the system security,
    % i.e. that will result with the highest DNS. 
    % NOTE! This number have nothing to do with the number of contingencies
    % (cp.nC) used to perform the CFS simulations.

    %% Select the type of objective function
    cp.objTypeSV = 2;
    % 1 for averaged DNS of all simulation hours
    % 2 for max DNS of all simulation hours

    %%
    %          MODEL CALIBRATION
    %__________________________________________________________________________
    %% Select calibration parameters
    cp.calPar = 1;
    % 1 for line tripping threshold (alpha) as a calibration parameter (default)
    % 2 for failure probability (p) as a calibration parameter 
    % 3 for both alpha and p as calibration parameters
    % NOTE! Read carefully the instructions given in "Branch tripping threshold"  
    % and "Branch failure probability" subsections below.
    % NOTE! Select GA or Jaya optimizers to perform single-objective optimization, 
    % i.e., the minimization of the difference between the cumulative distribution 
    % functions (CCDFs) of the reference and simulation-based DNS (min {diffD}). 
    % Select NSGA-II for multi-objective optimization, i.e., simultaneous minimization 
    % of the difference between the CCDFs of the DNS and the difference between line 
    % outage occurrence distributions (min{diffD, diffL}). The optimizers are
    % selected in "OPTIMIZATION ALGORITHM" section below.

    %%
    %          ALGORITHM PARALLELIZATION
    %__________________________________________________________________________
    %% Select parallelization mode
    cp.parall = 2;
    % 0 for no parallelization
    % 1 for parallelization based on contingencies    (Recommended when larger number of cores is available > 20)
    % 2 for parallelization based on simulation hours (Recommended when lower number of cores is available < 20)
    % 3 for parallelization based on population       (Use only when optimization is performed)

    %%
    %          ZONES
    %__________________________________________________________________________
    %% Select zones
    cp.zones = [];
    % []    simulate all zones
    % [1]   zone 1
    % [1 2] zone 1 and 2, etc.

    % NOTE: All zones are always computed the algorithm. The zone selection
    % allows you to observed only the corresponding zone results.
    
    %% Use/Print zones
    cp.zoneRes = 2;
    % 1 for all zones
    % 2 for the selected zones (Default!)

    %%
    %          RESERVES UTILIZATION
    %__________________________________________________________________________
    %% Select reserves input
    cp.reservIn = 0;
    % 0 for not using any reserves schedule in the simulation, i.e., the  
    %   algorithm will use all remaining capacity at each connected unit.
    % 1 for using the procured reserves, either stored in the input data or 
    % through an interface with another model.
    
    % Reserves utilization
    cp.combReservs = 0;
    % 0 do not combine primary and secondary reserves.  
    %   In this case, only Secondary reserves will be used by frequency control.
    % 1 combine primary and secondary reserves.  
    %   In this case, the combined amount will be used by frequency control.
    % Note: These options are valid only if reserves are available. Cascades
    % supports only two reserve types in the frequency control. The reason
    % why the option to skip primary reserves exists is because 1) they are
    % used across multiple zones simultaneously, and 2) the frequency
    % deviation is computed using the droop control. Nevertheless, this
    % requires further investigation and potential adjustments.

    % Compute the needed reserves to satisfy a reliability criterion
    cp.reserveCoverage = 99; % percentage of simulated cases covered by the reserveNeeds table
    cp.reserveReferenceDownMW = NaN; % optional consumption-unit loss for balancing analysis [MW]

    %%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
    %%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
    %%
    %          RECORD DATA FOR INPUTS
    %__________________________________________________________________________
    %% Save reference representative hours/loads and contingencies
    cp.saveRef.HC = 0;
    % 0 for no saving
    % 1 for saving

    %% Save reference DNS and line outages distributions
    cp.saveRef.DL = 0;
    % 0 for no saving
    % 1 for saving

    % The information is saved in the "10_Power_system/PS" folder, with default 
    % names "refDL_AC, refDL_DC, refDL_ACsto" for the reference blackout data 
    % (DNS and line outage probability distributions), and "refHC" for the  
    % reference hours and contingencies. The user can save them and thus re-load  
    % them into MATLAB with different names! The uploading of the reference  
    % inputs is done in the selectHC.m script.

    %%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
    %%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
    %%
    %          ALGORITHM PARAMETERS
    %__________________________________________________________________________
    %%%%%%%%% Branch and Generator failure parameters %%%%%%%%%%%%%%
    %% Branch tripping threshold
    cp.btr = [1.3];
    % The tripping threshold is used as a multiplier to the line rating,
    % i.e., if you select a value of 1.3, the line ratings will be
    % increased for 30%.
    % If 'btr' is defined as a vector, each element corresponds to a specific voltage rating. 
    % The final element represents the value used for DC lines if any.
    
    % NOTE: for WECC use: cp.btr = [1.1814	1.3860	1.3067	1.1060  1.1489]; 
    % These values are obtained with optimal model calibration.
    % The calibration is performed with the normalized data and all
    % overload branches tripped at once. Therefore, use cp.dnsResType = 1, and
    % cp.branFailMethod = 1;
    
    % Parameter bounds: only for calibration
    cp.btrb = [1.1 1.4]; % branch tripping threshold bounds

    % Multiple options for selecting branch tripping threshold(s) exist:
    % (1) Use single value, if only one branch tripping threshold is of 
    %     interest e.g. cp.btr = 1;
    % (2) Use multiple values, if multiple branch thresholds are of interest 
    %     then assign a vector of thresholds with a length equal to the voltage 
    %     levels. When transformers are involved consider only the higher voltage level.
    %     The vector should be given in the following format: 
    %     e.g. cp.btr = [ 1.2 1.1 1.3 ], where each value corresponds to a 
    %     voltage level. When given by the user they must be ordered from the 
    %     lowest voltage level to the highest.
    % (3) For calibration: 
    %     a) cp.btr = 1, if you want to consider only a single threshold 
    %     b) cp.btr = [] or same as (2), if you want to consider multiple 
    %                    thresholds (each corresponding to a unique voltage level) 

    % NOTE: If you want to use different bounds for different voltage level set
    % cp.btrb = [1 1.3; 1 1.4; 1 1.2]. The number of bounds must be equal to
    % the number of voltage levels!
    % NOTE: To determine the voltage levels in a system use volLev.m in the
    % 14_Suport_functions folder.
    % NOTE: The default value of the cp.btr is 1. If you are performing
    % calibration, keep it to one, only set the bounds.
    
    % Use the corrected tripping threshold in OPF
    cp.btrOPF = 0;
    % 0 for not using
    % 1 for using
    
    % NOTE: If you select cp.btrOPF = 1, the OPF will be calculated using
    % the corrected line ratings (i.e., the original line ratings multiplied
    % by the branch tripping threshold (btr)). Otherwise, even if btr is 
    % larger than one, the OPF will be calculated with the original line
    % ratings.
    % NOTE: By default cp.btrOPF should be set to 0, because the line
    % rating correction purpose is to allow tolerance when lines are
    % overloaded, e.g., a tolerance of 30%.
    % NOTE: Your cp.btrOPF selection will affect the methods, e.g.,
    % model calibration.
    
    %% Disconnection mechanism for overloaded branches
    % Deterministic vs stochastic branch tripping
    cp.branTripType = 0;
    % 0 for a branch is disconnected when it reaches a limit (e.g., cp.btr = 1.3)
    % 1 for a branch is disconnected stochastically (linear model)
    % 2 for a branch is disconnected stochastically (exponential model)
    
    % NOTE: When stochastic disconnection is used, a branch that is 
    % overloaded will be tripped with a probability that is proportional 
    % to the overload. Here as a lower bound we utilize the given branch
    % rating (100%) and 150%. These values are based on the available
    % literature.
    
    % Tripping mechanism
    cp.branFailMethod = 2;
    % 1 for simultaneously trip all overloaded branches
    % 2 for tripping the most overloaded branch (relative to the branch rating)
    
    % NOTE: branFailMethod is used only in case of deterministic branch
    % tripping, i.e., cp.branTripType = 0.
    % NOTE: the WECC system currently is tuned with branFailMethod = 2.
    
    %% Branch failure probability
    % A single averaged or list of averaged branch failure probabilities
    cp.bfp = [0.000593, 0.001635, 0.000499, 0.016555]; % European values
       
    % Parameter bounds: only for calibration
    cp.bfpb = [0.0001 0.005];  % line failure probability bounds
    
    % A list of individual branch failure probabilities can be proved in .xlsx.
    % The .xlsx file contains the failure probabilities of either all 
    % branches or some specific branches. It consists of three rows, 
    % From Bus, To Bus, and Failure Probability. This failure probability 
    % can be a random failure probability, or failure probability as a 
    % result of one or multiple external events (such as wind or lightning strikes).

    % Multiple options for selection of branch failure probabilities exist:
    % (1) Use single value for all transmission assets, e.g., cp.lfp = 0.001; 
    % (2) Use three/four values, e.g., cp.bfp = [0.001, 0.002, 0.003, 0.04]
    %     Each of these values represent specific type of branch:
    %     The first value is the failure probability of the internal lines
    %     The second value is the failure probability of the interconnector lines 
    %     The third value is the failure probability of the transformers
    %     The fourth value is the failure probability of the DC lines
    % (3) For Calibration single (1) or multiple (2) values. In the case of
    %     (1) use only one set of bounds (e.g., cp.bfpb = [0.0007 0.01]).
    %     In the case of (2) use three sets of bounds (e.g., cp.bfpb = 
    %     [0.0007 0.01; 0.0005 0.02; 0.0007 0.005];).
    
    % NOTE: [0.000599, 0.003833, 0.000492] are the steady state failure
    % probabilities for internal lines, interconnectors, and transformers
    % calculated using ENTSO-E data. [0.00076] is a single value for all
    % types of grid components (also calculated using the ENTSO-E data). 
    % The old single value is 0.001 (from literature).
    
    % NOTE: The algorithm can use the failure probability values provided  
    % here, the values provided in the .xlsx file, or combination of both.
    
    %% Select Generator failure probability
    % Generator forced outage probability
    cp.gfp    = 0.007765947; % Swiss average value (Europe value: 0.039082)
    % Generator forced derated state probability
    cp.gfpDer = 0.011293721; % Swiss average value (Europe value: 0.021151)
    
    % Generator failure and derated parameters can be provided in a file.
    % The .xlsx file contains the failure probabilities of the generators
    % based on capacity and type. In addition, it contains the necessary 
    % data to sample a forced derated state of a generator.

    % The algorithm can either use the single values provided here or the
    % values provided in the .xlsx document. In the latter, the failure
    % probabilities and derated states are given per technology type and
    % generator size. The selection of options is regulated by the
    % parameters in the following section.
    
    %%%%%%%% Loading and Contingency selection settings %%%%%%%%%%%%
    %% Select Loading and Contingency parameters
    % Simulation properties
    cp.nH = 18;    % number of hours to simulate
    cp.nC = 1000;  % number of contingencies/simulations per hour

    % Simulation hours selection
    cp.hourSel = 5; % the type of simulation hours selection:
    % 1 for random selection of nH hours;
    % 2 for the largest nH loads;
    % 3 for the largest nH non-repeating loads;
    % 4 for the largest nH non-repeating loads equally distributed in all four seasons;
    % 5 for the largest nH/2 non-repeating loads equally distributed in all four
    %   seasons and nH/2 random loads also equally distributed in all four seasons;
    % 6 for one random hour at each day from the simulated time period;
    % 7 for uploaded reference/pre-selected simulation hours list;
    
    % Contingencies selection
    cp.contSel = 2;
    % 1 for generated list of random contingencies, same list at each hour;
    % 2 for generated list of random contingencies, different list at each hour;
    % 3 for uploaded list of contingencies, if there is only a single
    %   list of contingencies the algorithm will repeat the same list for each hour;
    % NOTE! When running list-based expansion planning set contSel to 1 or 2. 
    % The latter is recommended!
    
    % Branch contingency setting
    cp.contBranchSel = 1;
    % 0 for not using branch contingencies in the CFS (NOT Recommended!)
    % 1 for using the averaged branch failure probabilities (single values or vector of three values)
    % 2 for using the individual branch failure probabilities provided in the .xlsx file
    % 3 for combing the averaged and individual failure probabilities
    % NOTE: Use 1 when you do not have individual failure probabilities;
    %       Use 2 when you have the individual failure probabilities that
    %       represent all failure mechanisms of the lines. In case that
    %       not all component failure probabilities are known, the
    %       algorithm will use the averaged values for these assets;
    %       Use 3 when the averaged values represent only one type of
    %       failures, e.g., random failures and the individual 
    %       probabilities represent another type of failure mechanism,  
    %       e.g., one or multiple external events. These two failure 
    %       probabilities will be summed. In case that not all individual  
    %       component failure probabilities are known, the algorithm will  
    %       use only the averaged values, e.g., cp.bfp = 0.001.
    
    % Generator contingency setting
    cp.contGenSel = 0;
    % 0 for not including generator contingencies
    % 1 for using constant generator failure probability (the single values provided above)
    % 2 for using varying generator failure probability (by size)
    % 3 for using varying generator failure probability (by size and type)
    
    % Derated states selection for generators
    % Follows the definition of the "Generator contingency setting" flag
    % If for generator failures, a constant rate is chosen, also a constant
    % rate is taken for the deratings;
    % If for the generator failures, a size varying rate is chosen, a size
    % varying rate for deratings is used;
    % If for the generator failures, a size and type varying rate is
    % chosen, the same is true for the deratings rate.
    cp.contGenSelDer = 0;
    % 0 do not use derated states for generators
    % 1 use derated states for generators
    % NOTE: if gen contingencies are note selected (cp.contGenSel = 0), no
    % derated states will be generated either.

    % Zonal selection of contingencies
    cp.contZone = [];
    % []    select contingencies from all zones
    % [1]   select contingencies from zone 1
    % [1 2] select contingencies from zone 1 and 2, etc.
    % NOTE: When a zone is selected, the contingencies are selected such
    % that at least one node belongs to the selected zone.
    
    % Geographical closeness of multiple contingencies
    cp.contGeog = 0;
    % 0 random selection, without any geographical preference
    % 1 with geographical preference, i.e. if sets of more than two contingencies 
    %   exist, they share common buses
    % NOTE: This is only valid for grid components
    
    % Hidden failures
    cp.hidFail = 0;
    % 0 do not simulate hidden failures
    % 1 simulate hidden failures
    
    % Probability of hidden failures
    cp.hidProb = 0.001;
    
    % Specify reference CCDF of DNS and probability of line outages for comparison, and 
    % Specify the simulation hours and contingencies to load
    cp.comRef = {};
    % {}                    do not specify data sets to load. In this case the comparison 
    %                       will be performed with the default data, i.e. refDL_AC, refDL_DC, 
    %                       refDL_ACsto, for the respective CFS method, if exists. The 
    %                       simulation hours and contingencies will be loaded or generated.
    % {'refDL_DC', ''}      specify reference CCDF's data file for comparison. The CCDF's of  
    %                       the simulation results will be compared with the specified data.
    % {'refDL_DC', refHC_1} specify reference CCDF's for comparison and specify the simulation 
    %                       hours and contingencies to load.
    % {'', refHC_1}         specify only a data file with the hours and contingencies to be loaded.
    % NOTE: if the selected data does not exist, the algorithm will make
    % automatic decisions, i.e. it will load the default data. If default data 
    % does not exist, in the case of the reference DNS and Line Probability 
    % distributions, no comparison will be made. In the case of the simulation
    % hours and contingencies list, they will be generated.
    % NOTE: do not live empty space between the quotation marks!
    
    %%%%%%%% Simulation, Zonal, and MATPOWER settings %%%%%%%%%%%%
    %% Set zonal- or multi- zonal simulations and frequency parameters  
    % Select zonal approach (frequency balancing)
    cp.fcMethod = 1;
    % 1 for Regional - simulates one TSO (single-zone) - reserves for frequency control are shared between all zones
    % 2 for National - simulates multiple autonomous TSOs (multi-zonal) - all control zones regulate frequency independently
    % 3 for Hybrid   - simulates multiple autonomous TSOs which communicate and share reserves when needed
    
    % Zone merger coefficient
    cp.zoneCoeff = 10;
    % Determine the threshold for merging smaller control zones as part of
    % larger ones in the event of islanding. Recommended value: 10 %.
    
    % Correcting line overloads after frequency control is executed
    cp.ocMethod = 1;
    % 1 disables correction (Default)
    % 2 triggers correction when a new overload is selected after frequency control
    % 3 triggers correction for any selected overload after frequency control
    % Both enabled options enforce all network limits and minimize dispatch changes.
    % Upward and downward control are eligible; selected zones may change exchanges.
    % See 16_Documents/Additional_descriptions/Frequency_control.md.
    
    %% Frequency/voltage parameterization
    % Set power frequency characteristic of the synchronous area [MW/Hz]
    cp.S_area = 0;
    % Option 1: Set S_area = 0 if the sync area characteristic is not known. The  frequency 
    %           deviation will always be calculated as if the grid is an independent island.
    % Option 2: Supply the external generation-response characteristic.
    %           It is retained for one island or a remnant with >=95% of buses;
    %           smaller islands use local generation. This is a size heuristic,
    %           not explicit tracking of the external connection.
    %           Historical UCTE values (15000/19500 MW/Hz) are not current calibration.

    % Set the self-regulating effect of the load [% of load per Hz]
    cp.D_coeff = 0;
    % Option 1: Set D_coeff = 0 if the self-regulating effect of the load is not of interest.
    % Option 2: Supply load damping. For example, 1 means 1% of load per Hz.
    %           Do not add it twice if a supplied S_area already includes it.
    
    %% Line rating type (unique or seasonal)
    cp.seasonalRateType = 0;
    % 0 for only one branch rating for all seasons (the data for RATE_A  
    %       must be filed for proper execution of the code)
    % 1 for separate branch rating for each season (depends on the hour of 
    %       the year, a corresponding line rating will be used)
    
    % NOTE: The Matpower data format (mpc) has three columns for the line
    % ratings. Here we use them as:
    % RATE_A - Winter line rating
    % RATE_B - Spring/Fall line rating
    % RATE_C - Summer line rating
    
    % NOTE: The Winter rating (RATE_A) is selected by default. Therefore, at
    % least this data should be available.
    
    %% MATPOWER settings
    % Convert supplied DC dispatch to an AC-feasible starting point per hour.
    cp.convDCAC = 1;
    % 0 retains the unconverted dispatch for historical comparisons only.
    % DC simulations and dispatch already marked AC are unaffected.

    % Select MATPOWER core version
    cp.legacyMatpower = 1;
    % 0 - default MATPOWER core
    % 1 - legacy core from MATPOWER 7 (Recommended for performance)
    % NOTE: 0 means that whichever version is installed it will be used
    % with its default properties). If it is 1 and you have Matpower 8, it
    % will use the legacy code (Matpower 7), otherwise it will do nothing. 

    % Enforce reactive power limits at expense of |V| (Only for AC CFS)
    cp.enforceQLims = 0;
    % 0 - do NOT enforce Q limits (MATPOWER default)
    % 1 - enforce Q limits for generators and DC lines, simultaneous bus type conversion 
    % 2 - enforce Q limits for generators and DC lines, one-at-a-time bus type conversion
    % 3 - enforce Q limits only for DC lines (Recommended setting to avoid DC line overload)
    % NOTE: Option 3 does not exists in Matpower. You need to modify the MATPOWR code 
    % to enable it. Follow the instruction in initMPOptions.m function for enabling 
    % selective Q limits (check the commented code at the end).

    %% OLTC voltage control settings (Only for AC CFS)
    cp.oltc.enable = 0;
    % 0 - do NOT use OLTC voltage control (Default)
    % 1 - use OLTC voltage control inside the AC power flow wrapper

    % Select OLTC control mode
    cp.oltc.mode = 'limited';
    % 'one_step' - at most one tap step per controlled transformer
    % 'limited'  - iterative tap control with a limited number of steps
    % 'settle'   - iterate until no tap movement is required or limits are reached

    % Maximum number of OLTC iterations when cp.oltc.mode = 'limited'
    cp.oltc.maxSteps = 2;

    % Maximum AC PF calls allowed inside one OLTC-enabled PF wrapper call.
    cp.oltc.maxPfCalls = Inf;
    % 1   - run only the base PF, without tap correction
    % 2   - one batched tap correction and one correction PF (fast approximation)
    % Inf - use the full iteration limit from cp.oltc.mode/cp.oltc.maxSteps (Default)
    % NOTE: maxPfCalls = 2 can reduce runtime, but it can also change the
    % cascading failure outcomes and should be treated as a sensitivity case.

    % Select how candidate OLTC transformers are identified when no explicit
    % OLTC columns are provided in the input data.
    cp.oltc.candidateMode = 'tap_nonunit';
    % 'provided_columns'           - use only OLTC_ENABLED from the branch matrix
    % 'tap_nonunit'                - use in-service branches with non-unit TAP (Default)
    % 'diff_basekv'                - use branches connecting different voltage levels
    % 'tap_nonunit_and_diff_basekv' - require both non-unit TAP and different voltage levels

    % Select the regulated bus when OLTC_REG_BUS is not provided.
    cp.oltc.regBusMode = 'lower_voltage';
    % 'lower_voltage' - use the lower-voltage branch endpoint (Default)
    % 'sensitivity'   - select the endpoint with stronger local voltage response

    % Select the voltage setpoint when OLTC_V_SET is not provided.
    cp.oltc.vSetMode = 'initial_voltage';
    % 'initial_voltage' - use the solved pre-contingency voltage (Default)
    % 'fixed_1pu'       - use 1.0 p.u.
    % 'branch_column'   - use OLTC_V_SET from the branch matrix

    % Estimate OLTC_DVDTAP around the solved initial operating point.
    cp.oltc.useSensitivity = 1;
    % 0 - do not compute finite-difference sensitivities
    % 1 - compute finite-difference sensitivities when possible (Default)

    % Minimum usable absolute voltage sensitivity |dV/dTap|.
    cp.oltc.minAbsDvdTap = 1e-4;

    % Disable candidates with weaker finite-difference sensitivity.
    cp.oltc.disableWeakSensitivity = 1;
    % 0 - keep weak candidates enabled and allow tap movement when direction is known
    % 1 - disable weak inferred candidates during initialization (Default)

    % Apply weak-sensitivity disabling also to explicitly provided OLTCs.
    cp.oltc.strictProvidedSensitivity = 0;
    % 0 - flag weak provided OLTCs but keep them enabled (Default)
    % 1 - disable weak provided OLTCs using the same rule as inferred candidates

    % Use side-based sensitivity convention if finite difference cannot be computed.
    cp.oltc.useFallbackSensitivity = 1;
    % 0 - do not assign fallback direction if sensitivity is missing or exactly zero
    % 1 - use side-based fallback as a last resort (Default)

    % Block voltage-raising tap moves when the HV/source side is weak.
    cp.oltc.blockLowHvRaise = 0;
    % 0 - do not block tap moves based on HV-side voltage (Default)
    % 1 - block only tap moves that would raise the regulated-side voltage
    %     while the high-voltage side is below its VMIN value

    % Select how much OLTC diagnostic data are stored in cfsResults.
    cp.oltc.diagnostics = 'summary';
    % 'off'      - store cfsResults.oltcDiagnostics as []
    % 'summary'  - compact production diagnostics (Default)
    % 'detailed' - full per-hour/per-contingency diagnostics for debugging

    % NOTE: the OLTC control can have a significant effect on computational
    % speed. Therefore, sensitivity analyses on time vs impact is recommended.

    %% Select output and display parameters
    % One DNS definition for every curve, ranking, risk and method objective.
    cp.useResidualDNS = false;
    % false: total DNS (default) 
    % true: exclude initial radial load isolation.
    % Physical cascades and later disconnections are unchanged. References
    % must use the same mode; legacy references without a mode mean total.

    % DNS output representation
    cp.dnsResType = 2;
    % 1 normalized DNS 
    % 2 DNS in MW      

    % Display results
    cp.dispRe = 2;
    % 0 do not display results
    % 1 display little results
    % 2 display most important results (Default!)
    % 3 display the simple CFS results (Use only with C_Run_CFS_SR.m script!)
    
    %%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
    %%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
    %%
    %          OPTIMIZATION ALGORITHM
    %__________________________________________________________________________  
    %% Select optimization algorithm and optimization parameters
    % Select optimization algorithm (SOA)
    cp.SOA = 'NSGAII'; 
    % Option 1: GA     - use Genetic Algorithm;
    % Option 2: Jaya   - use Jaya Optimization Algorithm;
    % Option 3: NSGAII - use Non-dominated Sorting GA for multi-
    %                    objective optimization

    % Set optimization parameters
    cp.niter   = 40;   % maximum number of iterations
    cp.popsize = 36;   % population size

    %%%%%%%%%%% Optimization based expansion %%%%%%%%%%%%%%%%%%
    %% Set expansion parameters: Optimization based
    cp.maxConnect = 8;    % maximum new connections/corridors
    cp.maxLines   = 1;    % maximum new lines per connection/corridors
    cp.penFactor1 = 10;   % penalization factor for the max number of lines/transformers to be build/upgraded
    cp.penFactor2 = 0;    % penalization factor for the investment cost constraint
    % NOTE! The maximum number of upgrades/new builds is equal to maxConnect*maxLines
    % NOTE! The penFactor2 should be set as zero if no budget is given, or 1 if
    % budget is given. In the first case the algorithm will maximize the
    % security without considering the costs. In the second, case the algorithm 
    % will maximize the security within the given budget. By selecting a value
    % between zero and one (if costs for upgrade / new build are known), a 
    % certain pressure will be given to the objective function, thus the 
    % less costly solution may have an advantage over more costly solution even
    % when they have lower security. The selection of the penalization  
    % parameter for such scenario requires careful tuning.
    % NOTE! The penFactor1 should be a higher value in order to avoid
    % infeasible solutions (number of upgrades/new builds > maxConnect*maxLines)
    % survive in the population. Lower number will allow some flexibility.

    %%%%%%%%%%% Importance list based expansion %%%%%%%%%%%%%%%%%%
    %% Set expansion parameters: Importance list based
    % Expansion size
    cp.numNB = 1; % Number of new lines/transformers, i.e. branches to be upgraded at each step;
    % The recommended expansion size is 1, this will avoid over-investment;
    % however it will result in larger calculation times if many lines are needed;
    % If you use expansion strategy 3 (below), use at least numNB = 2

    % Minimum number of upgrades
    cp.noUpgs = [];
    % [] disables the minimum, 0 sets the minimum to zero, and a
    % positive integer requests at least that many upgraded branches.
    % The selected batch size can make the final number exceed this minimum.
    % An explicit minimum can continue beyond the ten risk-driven iterations,
    % but candidate-list exhaustion can stop before the minimum is reached.
    % A positive budget does not use noUpgs as a stopping criterion.

    % Expansion strategy
    cp.strategy = 0;
    % 0 compares the available DNS, overload and hybrid packages.
    %   Budget or list exhaustion can give the packages
    %   different sizes; selection is based on the security objective.
    % 1 for using the line impact to load shedding importance list
    %   (recommended if large calculation times occur)
    % 2 for using the frequency of line overload occurrence importance list
    % 3 for using the hybrid importance list
    % 4 compares a wider shortlist from DNS and overload rankings, plus a
    %   tail ranking when only the mean-cvar CVaR target remains unmet.
    %   Requires contType = 1. Existing strategies 0-3 are unchanged.
    % If the list selected by strategy 1 or 2 is genuinely empty, that
    % iteration uses the other list. An unaffordable line does not trigger
    % this fallback when a positive budget is active.

    cp.epShortlistSize = 5; % Strategy 4: maximum distinct alternatives per step.
    % Each alternative adds up to numNB circuits; this is not a batch size.

end
