function [ data, cp ] = CentIv2Cascades( obj, interData )
% EMARKTOCASCADES converts the data given from the CentIv module into Cascades suitable data
% First, the data is ordered based on the bus number of each generator in 
% ascending order. Second, the data is reordered based on dispatchable 
% and non-dispatchable units.

% Inputs:
% obj           the the Cascades object

% Outputs:
% data          a data structure containing all system data including the power dispatch if it exists

%% History of changes/modifications/upgrades
% When              % Who               % What
% 15.01.2020        B. Gjorgiev         Created / Some code from the eMark
%                                       module is used (by Philipp Fortenbacher and Jared Garrison)
% 00.11.2025        B.Gjorgiev          Updated for robustness. Allows, better checking 
%                                       of the correctness/formatting of the interface data.
% 09.12.2025        B.Gjorgiev          Updated for clarity.

    %% Initialize
    conn = obj.cp.conn;
    cp  = obj.cp;
    
    % Run variable index descriptions 
    defineConstants; % from Matpower, modified for this algorithm
    
    %% Fetch network data
    Data = fetch(conn,['SELECT name,idScenario,idNetworkConfig,idMarketsConfig,idGenConfig,idLoadConfig,JSON_PRETTY(runParamDataStructure) as runParamDataStructure FROM scenarioconfiguration WHERE idScenario=',int2str(obj.cp.scenId),';']);
    idNetworkConfig = Data.idNetworkConfig;
    idGenConfig     = Data.idGenConfig;
    %idLoadConfig   = Data.idLoadConfig;
    idScenario      = Data.idScenario;
    
    %% Get and update the gen data with the new units
    % Get generator data from database
    genInfoTable = getGenData(conn, idGenConfig);
    
    % Load raw Generation table
    genPositions = convertvars(interData.Generation, @iscellstr, "string");
    genPositions = double(genPositions{4:end,2:end})';
    genPositions(abs(genPositions) < 1e-3) = 0;

    % Reorder generator output table to match genInfoTable based on power plant name
    % [~, genPositions ]= reorderGenOutput(genInfoTable, Generation);
    % Set gen positions
    % genPositions = genPositions';
    % genPositions(abs(genPositions) < 1e-3) = 0;
    
    % Get new generators
    newGen = interData.NewGenInvest;
    
    % Update genTable with the new build generator (neGen)
    [tf, loc] = ismember(newGen.GenName, genInfoTable.GenName); 
    % Update only matched rows
    rows = loc(tf);
    % Update gen list (change candidate unit status to 0)
    genInfoTable.CandidateUnit(rows) = 0;
    % Update Pmax and Pmin (continues variables used in GEP)
    genInfoTable.Pmax(rows)          = newGen.Pmax(tf);
    genInfoTable.Pmin(rows)          = newGen.Pmin(tf);

    % Find candidate units in gen info
    canUnit = genInfoTable.CandidateUnit == 1;
    % Remove candidate units from gen info
    genInfoTable(canUnit,:) = [];
    % Remove candidate units from gen positions (zero power output)
    genPositions(canUnit,:) = [];

    % % Find units in hydro-cascades that are not used (aggregated vs detailed hydro models)
    % maskHydroCas = strcmp(genInfoTable.Country, 'CH') & strcmp(genInfoTable.GenType, 'Hydro') & genInfoTable.HydroCHCasc == 0;
    % % Remove units in hydro-cascades that are not used from gen info
    % genInfoTable(maskHydroCas,:) = [];
    % % Remove units in hydro-cascades that are not used from gen positions 
    % genPositions(maskHydroCas,:) = [];
    
    %% Set the gen parameters for the mpc structure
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
    
    %% Set the bus demand matrix (Load realizations)
    hourlyDemandBus = convertvars(interData.Demand, @iscellstr, "string");
    hourlyDemandBus = double(hourlyDemandBus{3:end,2:end})';

    diffLoadTotal = sum(hourlyDemandBus,1) - sum(genPositions,1);
    violationsTotal = sum(abs(diffLoadTotal) > 1);
    if violationsTotal > 0
        disp(['Warning: In ',num2str(violationsTotal),' hours demand-generation mismatch found in the system!'])
    end

    %% Get grid data from database (bus and branch)
    data = dataBase2mpc(idScenario,idNetworkConfig,conn);
    data = MPTool.ensureBranchColumns(data);
    
    % Change the in-service status of all candidate lines (if any) to zero
    data.branch(logical(data.branchInfoTable.Candidate),BR_STATUS) = 0;
    data.branchInfoTable.Status(logical(data.branchInfoTable.Candidate)) = 0;
    
    %% Add newly build branches from CentIv
    if cp.iter~=1 && isfield(interData,'NewLineInvest') && ~isempty(interData.NewLineInvest) %... && ismember('Candidate',data.branchInfoTable.Properties.VariableNames)
        
        % Remove lines that are build with capacity lower then 50%
        % NOTE: this operation is executed when CentIv performs linearized
        % TEP, in which case the instead of binary performs continuous decisions. 
        if any(startsWith(interData.NewLineInvest.Properties.VariableNames, 'NewInvestment'))
            tepInvest = interData.NewLineInvest;
            tepInvest = tepInvest(tepInvest.NewInvestment>=0.5,:);
            interData.NewLineInvest = tepInvest;
        end
        
        % Get the branch index of newly build branches
        nlIdx = find(ismember(data.branchInfoTable.LineID,interData.NewLineInvest.LineName)); 
        
        % Get the branches
        branchNew = data.branch(nlIdx,:);
        branchNewTable = data.branchInfoTable(nlIdx,:);
        
        % Update the branch status in branch and branch info table
        branchNew(:,BR_STATUS) = 1;
        %branchNewTable.Status = ones(length(branchNewTable.Status),1);
        
        % Append the new branches to old
        data.branch = [data.branch; branchNew];
        data.branchInfoTable = [data.branchInfoTable; branchNewTable];
        [data.branch, nlIdx] = sortrows(data.branch, [1 2]);
        data.branchInfoTable = data.branchInfoTable(nlIdx,:);
        
        % Keep a copy of the CentIv branches in the data structure
        data.brnachFromCentive = branchNew;
        
        % NOTE: The following (commented) part of the code will be used if 
        % there are candidate branches in the database table. Currently we 
        % are only using all existing branches from which Cascades composes 
        % a priority (candidate) list. Modifications will be needed!
        
        % Update the branch status in branch and branch info table
        % data.branch(nlIdx,11) = 1;
        % data.branchInfoTable.Status(nlIdx) = 1;
        
        % Update the branch candidate status
        % data.branchInfoTable.Candidate(nlIdx) = 0;
        
        % Remove candidate branches from branch data
        % data.branch(logical(data.branchInfoTable.Candidate),:) = [];
        % data.branchInfoTable(logical(data.branchInfoTable.Candidate),:) = [];
        
        % busNs = table2array(interData.NewLineInvest(:,2:3));
        % reap1 = find(ismember(data.branch(:,1:2),busNs,'rows'));
        % reap2 = find(ismember(data.branch(:,1:2),fliplr(busNs),'rows'));
    end
    
    % Keep a copy of the original branch data
    branchAll = data.branch; 
    
    %% Add the generator and load data to the data structure
    data.gen             = gen;
    data.gencost         = gencost;
    data.genInfoTable    = genInfoTable;
    data.genPositions    = genPositions;
    data.hourlyDemandBus = hourlyDemandBus;
    
    %% Check grid data for islands
    % Check for isolated buses
    [~, isolated] = find_islands(data);
    if isolated > 0
        disp(['Warning: Isolated buses found: ' num2str(isolated)])
    end
    % Check for islands
    islands = length(extract_islands(data));
    if islands > 1
        disp(['Warning: The grid is split into ' num2str(islands) ' islands!'])
    end
    
    %% Restructure generator input data for Cascades
    % Perform bus mapping
    [ bnF, bnK, bnR, brToSwis ] = nodeMaping( data, ZONE, F_BUS, T_BUS, BUS_I );
    % bnF - foreign buses
    % bnK - nodes outside Switzerland connected to nodes in Switzerland (to keep)
    % bnR - foreign nodes connected to foreign nodes (to remove)
    % brToSwis - branches connecting Swiss with neighboring countries nodes

    %% Impose the flows to the X nodes (neighboring country nodes)
    % If flows are given (needed for the European CentIv model)
    if isfield(interData, 'FlowsXnode')
        % Get the flow table
        flowsXnodeTab = interData.FlowsXnode;
        
        % Get node X names
        brnachNames = string(flowsXnodeTab{2, :});        
        nodeXnames  = extractBefore(brnachNames, "--");   

        % Map the X-node names to their bus numbers
        [~, nodeXidx] = ismember(nodeXnames, string(data.busInfoTable.NodeID));
        nodeXnums = data.busInfoTable.NodeNum(nodeXidx);
        [~, sortIdx] = sort(nodeXnums, 'ascend');
        
        % Convert into numeric matrix the flows of X-nodes
        rest = table2cell(flowsXnodeTab(3:end,:));             
        flowsXnode = str2double(rest)';  
        % The net nodal injection to nodes outside of Switzerland (X-node)
        busNI = flowsXnode(sortIdx,:);
    
    % If flows are not given (only neighboring countries)
    else
        % Run DC PF for all hours
        [ branchFlow ] = computeDCFlow( data, PD, PG );
        
        % Compute overloads for the entire system
        %[ overLoadT, lineLoadingT, nOverLoadT, lineLoadedRT, nlineLoadedT ] = computeOverloads( data.branch, branchFlow, RATE_A );

        % Determine the net nodal injection to nodes outside of Switzerland
        % connected to nodes within Switzerland
        busNI = zeros(length(bnK),size(branchFlow,2));
        for i = 1 : length(bnK)
            busNI(i,:) = sum(branchFlow(brToSwis{i},:),1);
        end
    end
    
    %% Reconfigure the system (keep one node per negligible)
    % Replace the loading conditions of the calculated net injections. This
    % will replace all the existing generators and loads at each foreign bus
    % connected to Switzerland.
    data.hourlyDemandBus(ismember(data.bus(:,BUS_I),bnK),:) = busNI;

    % Remove the loading conditions on the buses not connected to Switzerland
    data.hourlyDemandBus(ismember(data.bus(:,BUS_I),bnR),:) = [];
    
    % Remove the dispatch of the generators not part of Switzerland
    data.genPositions(ismember(data.gen(:,GEN_BUS), bnF),:) = [];
    
    % Remove the reserves procurement of the generators not part of Switzerland
    % FCRprocurement(ismember(data.gen(:,1), bnF),:) = [];    %positive primary
    % posFRRprocurement(ismember(data.gen(:,1), bnF),:) = []; %positive secondary
    % negFRRprocurement(ismember(data.gen(:,1), bnF),:) = []; %negative secondary
    
    % Remove generator info for generators not part of Switzerland
    %data.geninfo(ismember(mpc.gen(:,1),bnF),:) = [];
    data.genInfoTable(ismember(data.gen(:,1),bnF),:) = [];
    
    % Remove generators and their costs connected to all foreign buses
    data.gencost(ismember(data.gen(:,GEN_BUS),bnF),:) = []; %generator costs
    data.gen(ismember(data.gen(:,GEN_BUS),bnF),:) = []; %generators
    
    % Save the branches that are connected to neighboring nodes, which are not directly connected to Switzerland
    mpcRem.branch  = data.branch(ismember(data.branch(:,F_BUS),bnR)|ismember(data.branch(:,T_BUS),bnR),:);
    % Update branch info table
    data.branchInfoTable(ismember(data.branch(:,F_BUS),bnR)|ismember(data.branch(:,T_BUS),bnR),:) = []; %lines & transformers
    % Remove lines not connected to Switzerland, between foreign countries
    data.branch(ismember(data.branch(:,F_BUS),bnR)|ismember(data.branch(:,T_BUS),bnR),:) = []; %lines & transformers
    
    % Save branches that are not connected to Switzerland but are
    % connecting neighboring nodes. These nodes are connected to Switzerland.
    mpcRem.branch  = [mpcRem.branch; data.branch(ismember(data.branch(:,1),bnK)&ismember(data.branch(:,T_BUS),bnK),:)];
    % Update branch info table
    data.branchInfoTable(ismember(data.branch(:,F_BUS),bnK)&ismember(data.branch(:,T_BUS),bnK),:) = [];
    % Remove branches among buses that are connected to Switzerland
    data.branch(ismember(data.branch(:,F_BUS),bnK)&ismember(data.branch(:,T_BUS),bnK),:) = [];
    
    % Update the contingencies list
    if cp.iter~=1 && isfield(interData,'NewLineInvest') && ~isempty(interData.NewLineInvest) && cp.contType == 1
        nlIdxnew = find(ismember(data.branchInfoTable.LineID,interData.NewLineInvest.LineName));
        nlIdxnew(1:2:end) = []; 
        
        idx = 1 : size(data.branch,1)-size(interData.NewLineInvest,1);
        j   = 1;
        for i = 1 : size(data.branch,1)-size(interData.NewLineInvest,1)
            if j <= length(nlIdxnew)
                if i == nlIdxnew(j)
                    idx = [idx(1:i) idx(i+1:end)+1];
                    j   = j + 1;
                end
            end
        end
        
        % Correct the contingencies
        for n = 1 : length(cp.simHours)
            contBranchListN = cp.contBranchList{n};
            for j = 1 : length(contBranchListN)
                sSet = contBranchListN{j}; % single contingency set
                for k = 1 : length(sSet)
                    sSet(k) = idx(sSet(k)); % update the indexing of the set
                end
                contBranchListN{j} = sSet; % update the set in the list
            end
            cp.contBranchList{n} = contBranchListN; % update the list for each hour
        end
    end
    
    % Update bus info table
    data.busInfoTable(ismember(data.bus(:,BUS_I),bnR),:) = [];
    % Remove the foreign buses not connected to Switzerland
    data.bus(ismember(data.bus(:,BUS_I),bnR),:) = [];
    
    %% Check violations in Swiss power balance
    diffLoadCH   = sum(data.hourlyDemandBus,1) - sum(data.genPositions,1);
    violationsCH = sum(abs(diffLoadCH) > 1);
    if violationsCH > 0
        disp(['Warning: In ',num2str(violationsCH),' hours demand-generation mismatch found in the system!'])
    end

    %% Update the generator data 
    % Codify unit type
    % If available, add the generation technology in a codified form:
    % 1 - Fossil/Thermal, 2 - Hydro/Storage, 3 - Nuclear, 4 - Solar, 5 - Wind, 6 - Other
    genType = data.genInfoTable.Technology;
    code = typicalValues.codifyPowerPlantType(genType, size(data.gen,1));
    data.gen(:,U_TYPE) = code; % Assign codified unit types to the data structure

    % Add the ramp rates of dispatchable non-hydro units
    data.gen(:,RUP) = data.genInfoTable.RU;       % ramp up MW/min
    data.gen(:,RDO) = data.genInfoTable.RD;       % ramp down MW/min
    
    % For all data.gen(:,RUP) == 0, assign values using the typical values
    % given in rampRateTable (find in typicalValues.m). The first row,
    % contains the unit code (placed in data.gen(:,U_TYPE)) and the second
    % row the ramp rate in %/min. The ramp rate in MW/min is computed by
    % multiplying data.gen(:,PMAX) with the ramp rate in %/MW. 
    rampRateTable = typicalValues.rampRateValues; % Load ramp rate table
    for i = 1 : size(data.gen, 1)
        if data.gen(i,RUP) == 0
            unitCode = data.gen(i,U_TYPE);
            % Get the ramp rate from the rampRateTable for unitCode
            rampRatePercent = rampRateTable(rampRateTable(:,1)==unitCode,2); % ram rate %/MW
            % Compute the ramp rate MW/min
            data.gen(i,RUP) = data.gen(i,PMAX) * (rampRatePercent/100); % Convert to MW/min
            data.gen(i,RDO) = data.gen(i,PMAX) * (rampRatePercent/100); % Convert to MW/min
        end
    end
    
    % Set the Qmax and Qmin for the generators
    for i = 1 : size(data.gen, 1)
        if data.gen(:,QMAX) == 0
           pfGDI = 0.80;  % cosine fi for dispatchable units
           pfGND = 0.95;  % cosine fi for non-dispatchable units
           data.gen(data.gen(:,DIS)==1,QMAX) = tan(acos(pfGDI)) * data.gen(data.gen(:,DIS)==1,PMAX);
           data.gen(data.gen(:,DIS)==0,QMAX) = tan(acos(pfGND)) * data.gen(data.gen(:,DIS)==0,PMAX);
           data.gen(:,QMIN) = -data.gen(:,QMAX);
        end
    end

    % Remove the initial active and reactive power
    data.gen(:,PG:QG)    = 0;  
    
    % Sort the gen data according to bus number and get sorting index
    [data.gen, idxGen] = sortrows(data.gen,1);

    % Find dispatchable and non-dispatchable units
    idxDI              = data.gen(:,DIS)==1;
    idxND              = data.gen(:,DIS)==0;

    % Create dispatchable and non-dispatachable data fields in the mpc
    data.genDI         = data.gen(idxDI,:); %dispatchable units
    data.genND         = data.gen(idxND,:); %non-dispatchable units

    % Reorder gen costs
    data.gencost       = data.gencost(idxGen,:);
    costDI             = data.gencost(idxDI,:);
    costND             = data.gencost(idxND,:);

    % Combine the gen data (first dispatchable and then non-dispatchable units)
    data.gen           = [data.genDI; data.genND];

    % Combine the gen costs (first dispatchable and then non-dispatchable units)
    data.gencost       = [costDI; costND];
    
    % Sort the gen dispatch according to gen order
    data.genPositions  = data.genPositions(idxGen,:);
    
    % Add the generation dispatch into the mpc structure
    data.powerOutputDI = data.genPositions(idxDI,:);
    data.powerOutputND = data.genPositions(idxND,:);
    
    % Combine the gen positions
    data.genPositions = [data.powerOutputDI; data.powerOutputND];
    
    %% Update the bus structure
    % Correct the bus type
    data.bus(:,BUS_TYPE) = 1; %PQ buses
    data.bus(ismember(data.bus(:,BUS_I),data.gen(:,GEN_BUS)),BUS_TYPE) = 2; %PV buses

    % Make slack bus selection automatic, only in Switzerland
    ldm = strcmp(data.genInfoTable.Technology,'Dam') & strcmp(data.genInfoTable.Country,'CH')==1; % all dams in Switzerland
    pm = data.genInfoTable.Pmax; % the Pmax column from the table
    pm(~ldm) = 0;                % set Pmax to zero of all gen's that are not a hydro dam in Switzerland
    [~, b] = max(pm);            % get the index of the hydro dam with the largest Pmax
    data.bus(data.bus(:,BUS_I)==data.genInfoTable.idIntBus(b),BUS_TYPE) = 3;  % Slack bus, Switzerland
    
    % Set the initial bus voltage magnitude, if they are not given
    data.bus(data.bus(:,VM) == 0, VM) = 1; % Replace all zero elements in bus(:,VM) with ones
    
    % Get typical bus voltage limits
    voltLimit = typicalValues.voltLmitValues;

    % Set bus voltage limits
    % Check and correct the Vmin
    % If Vmin = 0 / data does not exist
    data.bus(data.bus(:,VMIN)==0,VMIN)  = voltLimit(1);
    % If Vmin > 0.92 / larger then what is expected
    % data.bus(data.bus(:,VMIN)>0.92,VMIN) = 0.92;
    
    % Check and correct the Vmax
    % If Vmax = 0 / data does not exist
    data.bus(data.bus(:,VMAX)==0,VMAX)  = voltLimit(2);
    % If Vmax < 1.1 / smaller then what is expected
    % data.bus(data.bus(:,VMAX)<1.1,VMAX) = 1.1;

    % NOTE: When no data is given about Vmin and Vmax, the default values
    % are set (see typicalValues.voltLmitValues).
    % Nevertheless, even if the data exist you can fix it according to a  
    % desired rule (e.g., VMIN>0.92). For the this uncomment the lines above.
    
    %% Add the dispatch / power flow type
    data.disMethod = interData.FlowType;
    
    %% Identify overloaded branches
    if exist('branchFlow', 'var')
        remIn = ismember(branchAll(:,F_BUS:T_BUS),mpcRem.branch(:,F_BUS:T_BUS),'rows'); %index of the removed lines and transformers
        branchFlow(remIn,:) = [];
    else
        % Run DC PF for all hours
        [ branchFlow ] = computeDCFlow( data, PD, PG );
    end
    [ overLoad, lineLoading, nOverLoad, lineLoadedR, nlineLoaded ] = computeOverloads( data.branch, branchFlow, RATE_A );
    
    % Create a new data structure for the line loading and the removed
    % lines/buses/data from the mpc received with the interface
    lineCond.overLoad    = overLoad;
    lineCond.lineLoading = lineLoading;
    lineCond.nOverLoad   = nOverLoad;
    lineCond.lineLoadedR = lineLoadedR;
    lineCond.nlineLoaded = nlineLoaded;
    lineCond.mpcRem      = mpcRem;
    
    % Add the line condition info to the data
    data.lineCond = lineCond;
    
    %% Update branch and generator failure probability lists
    % % Load branch failure probabilities from a file if any
    % if isfile(strcat(cp.fPath,'\',cp.contBranchFileName))
    %     failBranchParams = readmatrix(cp.contBranchFileName);
    % else
    %     failBranchParams = [];
    % end
    % % Get the branch probability list
    % [ cp.bfpList ] = setBranchProbabilityList( data.bus, data.branch, cp.bfp, failBranchParams, cp.contBranchSel, ZONE );
    % 
    % % Set the parameters    
    % [gfpSize, gdpSize, gfpSizeType, gdpSizeType, genSizes, ~, ~, genTypes] = genProbSetup(cp.failGenParams, cp.contGenSel);
    % [ cp.gfpList, cp.gdpList ] = setGeneratorProbabilityList( data.gen, cp.gfp, cp.gfpDer, ...
    %         gfpSize, gdpSize, gfpSizeType, gdpSizeType, genSizes, cp.contGenSel, genTypes );

    %% Add the reserves procurement acording to reserve type
    % Sort reserves order according to gen order
    % FCRprocurement       = temp.FCRprocurement(idxGen,:);
    % posFRRprocurement    = temp.posFRRprocurement(idxGen,:);
    % negFRRprocurement    = temp.negFRRprocurement(idxGen,:);

    % Get from input data
    % Rone_pos             = FCRprocurement(idxDI,:);
    % Rone_neg             = Rone_pos;
    % Rtwo_pos             = posFRRprocurement(idxDI,:);
    % Rtwo_neg             = negFRRprocurement(idxDI,:);
    % Rthr_pos             = [];
    % Rthr_neg             = [];

    % Create reserves structure
    % reserves.Rone_pos    = Rone_pos;
    % reserves.Rone_neg    = Rone_neg;
    % reserves.Rtwo_pos    = Rtwo_pos;
    % reserves.Rtwo_neg    = Rtwo_neg;
    % reserves.Rthr_pos    = Rthr_pos;
    % reserves.Rthr_neg    = Rthr_neg;

    % Add the reserves into the mpc structure
    % data.reserves        = reserves;
    
    data.reserves        = [];
    % NOTE: If the reserves are not available set them as empty
    % vector, i.e. data.reserves = [];
    
    %% Remove unused fields from the data structure
    if isfield(data, 'busInfoTable'),  data = rmfield(data, 'busInfoTable');  end
    % if isfield(data, 'branchInfoTable'),  data = rmfield(data, 'branchInfoTable');  end
    if isfield(data, 'genInfoTable'),  data = rmfield(data, 'genInfoTable');  end
    if isfield(data, 'genInfo'),  data = rmfield(data, 'genInfo');  end
    
    %% Comments
    % The data.gen consists of 34 columns, 21 columns for the 
    % default data.gen data and results (Kuhn-Tucker) of MATPOWER 
    % and 9 columns for the additional data: DIS - dispatchable/non-dispatchable; 
    % RUP - ramp-up; RDO - ramp-down; R1_POS - reserve type 1 (positive);
    % R1_NEG - reserve type 1 (negative); R2_POS - reserve type 2 (positive); 
    % R2_NEG - reserve type 2 (negative); R3_POS - reserve type 3 (positive);
    % R3_NEG - reserve type 3 (negative).
    % Currently the cascading model supports only two reserve types
    % (look above).
end


%% FUNCTIONS
%% Perform bus mapping
function [ bnF, bnK, bnR, brToSwis ] = nodeMaping( data, ZONE, F_BUS, T_BUS, BUS_I )
    % Identify buses (bus number) belonging to zone
    bnS = data.bus(data.bus(:,ZONE) == data.SwissZoneNum, BUS_I); %buses in Switzerland
    bnF = data.bus(data.bus(:,ZONE) ~= data.SwissZoneNum, BUS_I); %foreign buses
    
    % Filter 1: Determine the connectivity of the foreign nodes to Switzerland
    % Filter 2: Determine the lines connecting the foreign nodes with Swiss nodes
    bnK = []; bnR = []; %initialize
    brToSwis = {}; %branch index
    l = 1; %counter
    for i = 1 : length(bnF)
        idxBr = find(bnF(i) == data.branch(:,F_BUS) | bnF(i) == data.branch(:,T_BUS));
        if sum(ismember(data.branch(idxBr,F_BUS),bnS))>0 || sum(ismember(data.branch(idxBr,T_BUS),bnS))>0
            bnK = [bnK; bnF(i)]; %to keep: nodes outside Switzerland connected to nodes in Switzerland             
            brToSwisI = [];
            for n = 1 : length(idxBr)
                if ismember(data.branch(idxBr(n),F_BUS),bnS)>0 || ismember(data.branch(idxBr(n),T_BUS),bnS)>0
                    brToSwisI = [brToSwisI; idxBr(n)]; %indices of lines connected between Swiss and foreign nodes
                end
            end
            brToSwis{l} = brToSwisI; %branches connecting Swiss with neighboring countries nodes
            l = l + 1;
        else
            bnR = [bnR; bnF(i)]; %to remove: foreign nodes connected to foreign nodes
        end
    end
end

%% Reorder Gen Output Table to mach the order for genInfoTable from the database
function [genTable_reordered, genData_reordered] = reorderGenOutput(genInfoTable, Generation)
% Reorder generation data to match genInfoTable by generator name
% Keeps names so the user can verify correctness manually
%
% Outputs:
%   genTable_reordered: table with names + numeric data (easy to inspect)
%   genData_reordered: numeric matrix [time x generators] for OPF

    % Extract names from Generation
    rawNames = string(Generation{1, :}); 
    
    % De-duplicate names in Generation
    [uniqueNames, ~, idxGen] = unique(rawNames, 'stable');
    countsGen = accumarray(idxGen, 1, [numel(uniqueNames) 1]);
    namesGen = rawNames;
    for i = 1:numel(uniqueNames)
        if countsGen(i) > 1
            dupIdx = find(idxGen == i);
            for j = 1:length(dupIdx)
                namesGen(dupIdx(j)) = uniqueNames(i) + "#" + string(j);
            end
        end
    end
    
    % De-duplicate names in genInfoTable
    rawInfoNames = string(genInfoTable.GenName);
    
    [uniqNamesInfo, ~, idxInfo] = unique(rawInfoNames, 'stable');
    countsInfo = accumarray(idxInfo, 1, [numel(uniqNamesInfo) 1]);
    namesInfo = rawInfoNames;
    for i = 1:numel(uniqNamesInfo)
        if countsInfo(i) > 1
            dupIdx = find(idxInfo == i);
            for j = 1:length(dupIdx)
                namesInfo(dupIdx(j)) = uniqNamesInfo(i) + "#" + string(j);
            end
        end
    end
    
    % Map columns 
    idxMap = zeros(height(genInfoTable),1);
    for k = 1:height(genInfoTable)
        matchCol = find(namesGen == namesInfo(k), 1, "first");
        if isempty(matchCol)
            error("Generator '%s' not found in Generation.", namesInfo(k));
        end
        idxMap(k) = matchCol;
    end
    
    % Extract numeric rows 
    numTable = cell2table(Generation{2:end, 1:end});
    numTable = convertvars(numTable, @iscellstr, "string");
    genData = double(table2array(numTable));
    
    % Reorder
    genData_reordered = genData(:, idxMap);
    
    % Build reorder-check table
    genTable_reordered = table;
    genTable_reordered.GenName = genInfoTable.GenName;
    genTable_reordered.MappedName = namesGen(idxMap)';
    genTable_reordered.NumericData = num2cell(genData_reordered', 2);

end

%% Compute the DC power flow for each hour
function [ branchFlow ] = computeDCFlow( data, PD, PG )
    branchFlow = zeros(size(data.branch,1), size(data.genPositions,2));
    for i = 1 : size(data.genPositions,2)
        data.bus(:,PD) = data.hourlyDemandBus(:,i); %fill the active load demand at time step i
        data.gen(:,PG) = data.genPositions(:,i); %fill the active power generation at time step i
        dcpf = MPTool.runDcPF(data, mpoption('VERBOSE', 0, 'OUT_ALL',0)); %run DC PF at time step i
        branchFlow(:,i) = dcpf.branch(:,14); %record the power flow "from bus"
    end
end

%% Compute branch overloads
function [ overLoad, lineLoading, nOverLoad, lineLoadedR, nlineLoaded ] = computeOverloads( branch, branchFlow, RATE_A )
    rateA = branch(:,RATE_A);                   
    overLoad = abs(branchFlow) > (rateA + 0.1);  % 0.1 MW is used as a tolerance (due to numerical rounding)
    lineLoading = 100 * abs(branchFlow ./ rateA);
    nOverLoad = sum(overLoad,1);      %number of overloaded lines at each time step
    lineLoadedR = lineLoading > 80;   %lines with loading larger then 80%
    nlineLoaded = sum(lineLoadedR,1); %number of lines with loading larger then 80%
end