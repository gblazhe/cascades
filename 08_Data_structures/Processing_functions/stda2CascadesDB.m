function [ data ] = stda2CascadesDB( cp )
% DATABASE2CASCADES constructs the system data structure using the Nexus-e 
% database. the data structure is set in accordance to Cascades input format.
%
% Both options of the Cascades algorithm utilization are covered, i.e., the
% Integrated and the Stand-alone operation. For more info on the required
% data inputs open readSys.m script and closely follow the given instructions.
% 
% The function is also updating the input parameters, i.e. is loading the  
% reference data and is selecting the list of hours and contingencies.
% Additionally performs parameter correction based on the selected
% simulation requirements

% Inputs:
% cp            the algorithm control parameters

% Outputs:
% data          a data structure containing all system data including the power dispatch if it exists

%% History of changes/modifications/upgrades
% When              % Who               % What
% 15.01.2020        B. Gjorgiev         Created / Some code from the eMark
%                                       module is used (by Philipp Fortenbacher and Jared Garrison)

    %% Initialize
    % Run variable index descriptions 
    defineConstants; % from Matpower, modified for this algorithm
    
    %% Fetch network data
    conn = cp.conn;
    Data = fetch(conn,['SELECT name,idScenario,idNetworkConfig,idMarketsConfig,idGenConfig,idLoadConfig,JSON_PRETTY(runParamDataStructure) as runParamDataStructure FROM scenarioconfiguration WHERE idScenario=',int2str(cp.scenId),';']);
    idNetworkConfig = Data.idNetworkConfig;
    idGenConfig     = Data.idGenConfig;
    idLoadConfig    = Data.idLoadConfig;
    idScenario      = Data.idScenario;
    
    %% Create the gen data structure
    % Get generator data from database
    genInfoTable = getGenData(conn,idGenConfig);

    % Remove candidate units
    genInfoTable(genInfoTable.CandidateUnit == 1,:) = [];

    %% Set the gen parameters
    gen = zeros(size(genInfoTable,1),nargout('idxGen'));
    gen(:,GEN_BUS)    = genInfoTable.idIntBus; % bus index
    gen(:,QMAX)       = genInfoTable.Qmax;     % reactive power, max
    gen(:,QMIN)       = genInfoTable.Qmin;     % reactive power, min
    gen(:,VG)         = 1;                     % voltage magnitude, p.u.
    gen(:,MBASE)      = 100;                   % base MWA, for converting into p.u.
    gen(:,GEN_STATUS) = genInfoTable.status;   % generator status, available/unavailable
    gen(:,PMAX)       = genInfoTable.Pmax;     % active power, max
    gen(:,PMIN)       = genInfoTable.Pmin;     % active power, min
    gen(:,DIS)        = strcmp(genInfoTable.UnitType,'Dispatchable'); % dispatchable/nondispatchable units (1/0)
    gen(:,RUP)        = genInfoTable.RU;       % ramp up MW/min
    gen(:,RDO)        = genInfoTable.RD;       % ramp down MW/min
    
    % Set generator cost for the mpc structure
    gencost = zeros(size(genInfoTable,1),7);
    gencost(:,MODEL)  = 2;
    gencost(:,NCOST)  = 3;
    gencost(:,COST+1) = genInfoTable.TotVarCost;

    % For all data.gen(:,RUP) == 0, assign values using the typical values
    % given in rampRateTable (find in typicalValues.m). The first row,
    % contains the unit code (placed in data.gen(:,U_TYPE)) and the second
    % row the ramp rate in %/min. The ramp rate in MW/min is computed by
    % multiplying data.gen(:,PMAX) with the ramp rate in %/MW. 
    rampRateTable = typicalValues.rampRateValues; % Load ramp rate table
    for i = 1 : size(gen, 1)
        if gen(i,RUP) == 0
            unitCode = gen(i,U_TYPE);
            % Get the ramp rate from the rampRateTable for unitCode
            rampRatePercent = rampRateTable(rampRateTable(:,1)==unitCode,2); % ram rate %/MW
            % Compute the ramp rate MW/min
            gen(i,RUP) = gen(i,PMAX) * (rampRatePercent/100); % Convert to MW/min
            gen(i,RDO) = gen(i,PMAX) * (rampRatePercent/100); % Convert to MW/min
        end
    end
    
    % Set the Qmax and Qmin for the generators
    for i = 1 : size(gen, 1)
        if gen(:,QMAX) == 0
           pfGDI = 0.80;  % cosine fi for dispatchable units
           pfGND = 0.95;  % cosine fi for non-dispatchable units
           gen(gen(:,DIS)==1,QMAX) = tan(acos(pfGDI)) * gen(gen(:,DIS)==1,PMAX);
           gen(gen(:,DIS)==0,QMAX) = tan(acos(pfGND)) * gen(gen(:,DIS)==0,PMAX);
           gen(:,QMIN) = -gen(:,QMAX);
        end
    end
    
    % Remove the initial active and reactive power
    data.gen(:,PG:QG)    = 0; 

    % Sort the gen data according to bus number and get sorting index
    [gen, idxGen] = sortrows(gen,1);
    
    % Find dispatchable and non-dispatchable units
    idxDI         = data.gen(:,DIS)==1;
    idxND         = data.gen(:,DIS)==0;

    % Create dispatchable and non-dispatchable data fields in the mpc
    genDI         = gen(idxDI,:); %dispatchable units
    genND         = gen(idxND,:); %non-dispatchable units

    % Reorder gen costs
    gencost       = gencost(idxGen,:);
    costDI        = gencost(idxDI,:);
    costND        = gencost(idxND,:);

    % Combine the gen data (first dispatchable and then non-dispatchable units)
    data.gen      = [data.genDI; data.genND];

    % Combine the gen costs (first dispatchable and then non-dispatchable units)
    data.gencost  = [costDI; costND];

    %% Set the branch structure
    grid   = dataBase2mpc(idScenario,idNetworkConfig,conn);
    grid   = MPTool.ensureBranchColumns(grid);
    bus    = grid.bus;
    branch = grid.branch;
    
    %% Set the bus structure
    % Correct the bus type
    bus(:,2) = 1; %PQ buses
    bus(ismember(bus(:,1),gen(:,1)),2) = 2; %PV buses

    % Make slack bus selection automatic, only in Switzerland
    ldm = strcmp(genInfoTable.Technology,'Dam') & strcmp(genInfoTable.Country,'CH')==1; % all dams in Switzerland
    pm = genInfoTable.Pmax;        % the Pmax column from the table
    pm(~ldm) = 0;                  % set Pmax to zero of all gen's that are not a hydro dam in Switzerland
    [~, b] = max(pm);              % get the index of the hydro dam with the largest Pmax
    bus(bus(:,1)==genInfoTable.idIntBus(b),2) = 3; % Slack bus, Switzerland
    
    % Set the initial bus voltage magnitude, if they are not given
    bus(bus(:,VM) == 0, VM) = 1; % Replace all zero elements in bus(:,VM) with ones

    % Set bus voltage limits
    % Get typical bus voltage limits
    voltLimit = typicalValues.voltLmitValues;
    % Check and correct the Vmin
    % If Vmin = 0 / data does not exist
    bus(bus(:,VMIN)==0,VMIN)  = voltLimit(1);
    % If Vmin > 0.92 / larger then what is expected
    % bus(bus(:,VMIN)>0.92,VMIN) = 0.92;
    
    % Check and correct the Vmax
    % If Vmax = 0 / data does not exist
    bus(bus(:,VMAX)==0,VMAX)  = voltLimit(2);
    % If Vmax < 1.1 / smaller then what is expected
    % bus(bus(:,VMAX)<1.1,VMAX) = 1.1;

    % NOTE: When no data is given about Vmin and Vmax, the default values
    % of 0.92 and 1.1, respectively are selected. This values are based on
    % the performed literature review. 
    % In case the data exist, you can either use this data or set Vmin and 
    % Vmax to 0.92 and 1.1. For the latter uncomment the the lines above.
    
    %% Get load data from database
    loadTable = getLoadData(conn,idLoadConfig);
    nl = height(loadTable);
    % create table for load data not used in MPC
    loadParameters = cell(nl,5);
    loadParameters(:,1) = num2cell(loadTable.idProfile);             % Profile #
    loadParameters(:,2) = num2cell(loadTable.hedgeRatio);            % hedge ratio
    loadParameters(:,3) = num2cell(loadTable.meanForecastError24h);  % mean forecast error
    loadParameters(:,4) = num2cell(loadTable.sigmaForecastError24h); % sigma forecast error
    loadParameters(:,5) = num2cell(loadTable.loadFactor);            % load Factor

    % Create the load profile per bus
    nLoads = size(bus,1);
    profileTable = showProfiles(conn);
    demandBus    = zeros(nLoads,8760);
    for i = 1 : nLoads
        % Get  'unit' from this load's profile
        unit = profileTable.unit(loadParameters{i,1});
        switch unit{1}
            case 'MW'
                % Calculate the hourly loads for each node by multiplying the 
                % appropriate time series with the nodal Load Factor
                % load = loadFactor(from SQL loadconfig)*hourly profile data
                demandBus(i,:) = loadParameters{i,5}*getTimeSeriesFromDatabase(conn,loadParameters{i,1});
            case 'capacityFactor'
                % load = Pd(from SQL loaddata)*loadFactor(from SQL loadconfig)*hourly profile data
                demandBus(i,:) =  bus(i,3)*loadParameters{i,5}*getTimeSeriesFromDatabase(conn,loadParameters{i,1});
        end                 
    end

    %% Get the power outputs (timeseries) for the non-dispatchable gen
    % Index of non-dispatchable units with profile
    profIdxLog = ~isnan(genInfoTable.idProfile) & strcmp(genInfoTable.UnitType,'NonDispatchable');
    profIdx    = find(~isnan(genInfoTable.idProfile) & strcmp(genInfoTable.UnitType,'NonDispatchable'));
    % The profile value of the non-dispatchable units;
    profileDataFiles = genInfoTable.idProfile(profIdxLog);
    powerOutputND = zeros(sum(profIdxLog),8760);
    for i = 1 : sum(profIdxLog)

        % Get profile number for this generator
        profileId = profileDataFiles(i);

        % Pull time series gen profile from SQL
        varname = profileTable.type(profileDataFiles(i));
        profileDataTable = table(getTimeSeriesFromDatabase(conn,profileId),'VariableNames',varname);

        % Get gen type
        genType = char(genInfoTable.Technology(profIdx(i)));

        % Get the max output
        genMax = genInfoTable.Pmax(profIdx(i));

        % Create the power profile of unit "i"
        switch genType
            case 'Wind'
                powerOutputND(i,:) = profileDataTable.WindGen;
            case 'PV'
                powerOutputND(i,:) = profileDataTable.SolarGen;
            case {'RoR','RunOfRiver'}
                powerOutputND(i,:) = genMax * profileDataTable.Water;
        end                    
    end

    %% Set the final data structure
    data.version         = '2';
    data.baseMVA         = 100;
    data.gridName        = grid.gridName;
    data.bus             = bus;
    data.gen             = gen;
    data.branch          = branch;
    data.gencost         = gencost;
    data.genDI           = genDI;
    data.genND           = genND;
    data.powerOutputDI   = [];
    data.powerOutputND   = powerOutputND;
    data.hourlyDemandBus = demandBus;
    data.reserves        = [];

    % NOTE: If the reserves are not available set them as empty
    % vector, i.e. data.reserves = [];

    % NOTE: The data.gen consists of 34 columns, 21 columns for the 
    % default data.gen data and results (Kuhn-Tucker) of MATPOWER 
    % and 9 columns for the additional data: DIS - dispatchable/non-dispatchable; 
    % RUP - ramp-up; RDO - ramp-down; R1_POS - reserve type 1 (positive);
    % R1_NEG - reserve type 1 (negative); R2_POS - reserve type 2 (positive); 
    % R2_NEG - reserve type 2 (negative); R3_POS - reserve type 3 (positive);
    % R3_NEG - reserve type 3 (negative).
    % Currently the cascading model supports only two reserve types
    % (look above).
end