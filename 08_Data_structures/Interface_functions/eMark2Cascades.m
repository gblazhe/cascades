function [ data ] = eMark2Cascades( rawData )
% EMARKTOCASCADES converts the data given from the EM module into Cascades suitable data
% First, the data is ordered based on the bus number of each generator in 
% ascending order. Second, the data is reordered based on dispatchable 
% and non-dispatchable units.

% Inputs:
% data          a data structure containing all data shared by the EM module:
%               1) generation dispatch, 2) reserves procurement, 3) system
%               data, 4) dispatch type (AC or DC)

% Outputs:
% mpcCas        the data structure according to the Cascades requirements
% mpcRem        removed data (gen, bus, branch) after restructuring (removing irrelevant neighboring data)
% lineCond      line and transformer conditions (loading, overload, number of overloaded lines, etc.)

%% History of changes/modifications/upgrades
% When              % Who               % What
% 00.10.2018        B. Gjorgiev         Created

    %% Restructure generator input data for Cascades   
    temp = rawData;
    temp.mpc = MPTool.ensureBranchColumns(temp.mpc);
    
    % Run DC PF for all hours
    branchFlow = zeros(size(temp.mpc.branch,1), size(temp.genPositions,2));
    for i = 1 : size(temp.genPositions,2)
        temp.mpc.bus(:,3) = temp.loadRealization(:,i); %fill the active load demand at time step i
        temp.mpc.gen(:,2) = temp.genPositions(:,i); %fill the active power generation at time step i
        dcpf = MPTool.runDcPF(temp.mpc, mpoption('VERBOSE', 0, 'OUT_ALL',0)); %run DC PF at time step i
        branchFlow(:,i) = dcpf.branch(:,14); %record the power flow "from bus"
    end
    
    % Identify buses (bus number) belonging to zone
    bnS = temp.mpc.bus(temp.mpc.bus(:,11) == temp.SwissZoneNum, 1); %buses in Switzerland
    bnF = temp.mpc.bus(temp.mpc.bus(:,11) ~= temp.SwissZoneNum, 1); %foreign buses
    
    % Filter 1: Determine the connectivity of the foreign nodes to Switzerland
    % Filter 2: Determine the lines connecting the foreign nodes with Swiss nodes
    bnK = []; bnR = []; %initialize
    brToSwis = {}; %branch index
    l = 1; %counter
    for i = 1 : length(bnF)
        idxBr = find(bnF(i) == temp.mpc.branch(:,1) | bnF(i) == temp.mpc.branch(:,2));
        if sum(ismember(temp.mpc.branch(idxBr,2),bnS))>0 || sum(ismember(temp.mpc.branch(idxBr,1),bnS))>0
            bnK = [bnK; bnF(i)]; %to keep: nodes outside Switzerland connected to nodes in Switzerland             
            brToSwisI = [];
            for n = 1 : length(idxBr)
                if ismember(temp.mpc.branch(idxBr(n),2),bnS)>0 || ismember(temp.mpc.branch(idxBr(n),1),bnS)>0
                    brToSwisI = [brToSwisI; idxBr(n)]; %indeces of lines connected between Swiss and foreign nodes
                end
            end
            brToSwis{l} = brToSwisI; 
            l = l + 1;
        else
            bnR = [bnR; bnF(i)]; %to remove: foreign nodes connected to foreign nodes
        end
    end
    
    % Detrmine the net nodal injection to nodes outsite of Switzerland
    % connected to nodes within Switzerland
    busNI = zeros(length(bnK),size(branchFlow,2));
    for i = 1 : length(bnK)
        busNI(i,:) = sum(branchFlow(brToSwis{i},:),1);
    end
    
    % Repalce the loading conditions of the calculated net injections. This
    % will replace all the existing generators and loads at each forign bus
    % connected to Switzerland.
    temp.loadRealization(ismember(temp.mpc.bus(:,1),bnK),:) = busNI;

    % Remove the loading conditions on the buses not connected to Switzerland
    temp.loadRealization(ismember(temp.mpc.bus(:,1),bnR),:) = [];
    
    % Remove the dispatch of the generators not part of Switzerland
    temp.genPositions(ismember(temp.mpc.gen(:,1), bnF),:) = [];
    
    % Remove the reserves procurment of the generators not part of Switzerland
    temp.FCRprocurement(ismember(temp.mpc.gen(:,1), bnF),:) = [];    %positive primary
    temp.posFRRprocurement(ismember(temp.mpc.gen(:,1), bnF),:) = []; %positive secondary
    temp.negFRRprocurement(ismember(temp.mpc.gen(:,1), bnF),:) = []; %negative secondary
    
    % Remove generator info for generators not part of Switzerland
    temp.mpc.geninfo(ismember(temp.mpc.gen(:,1),bnF),:) = [];
    temp.mpc.geninfoTable(ismember(temp.mpc.gen(:,1),bnF),:) = [];
    
    % Remove generators and their costs connected to all forign buses
    temp.mpc.gencost(ismember(temp.mpc.gen(:,1),bnF),:) = []; %generator costs
    temp.mpc.gen(ismember(temp.mpc.gen(:,1),bnF),:) = []; %generators
    
    % Save the lines to be removed
    mpcRem.branch  = temp.mpc.branch(ismember(temp.mpc.branch(:,1),bnR)|ismember(temp.mpc.branch(:,2),bnR),:);
    % Update branch info table
    temp.mpc.branchinfoTable(ismember(temp.mpc.branch(:,1),bnR)|ismember(temp.mpc.branch(:,2),bnR),:) = []; %lines & transformers
    % Remove lines not connected to Switzerland, between foreign countries
    temp.mpc.branch(ismember(temp.mpc.branch(:,1),bnR)|ismember(temp.mpc.branch(:,2),bnR),:) = []; %lines & transformers
    
    % Save lines and transformers among buses that are connected to Switzerland to be removed
    mpcRem.branch  = [mpcRem.branch; temp.mpc.branch(ismember(temp.mpc.branch(:,1),bnK)&ismember(temp.mpc.branch(:,2),bnK),:)];
    % Update branch info table
    temp.mpc.branchinfoTable(ismember(temp.mpc.branch(:,1),bnK)&ismember(temp.mpc.branch(:,2),bnK),:) = [];
    % Remove lines and transformers among buses that are connected to Switzerland
    temp.mpc.branch(ismember(temp.mpc.branch(:,1),bnK)&ismember(temp.mpc.branch(:,2),bnK),:) = [];
    
    % Update bus info table
    temp.mpc.businfoTable(ismember(temp.mpc.bus(:,1),bnR),:) = [];
    % Remove the forign buses not connected to Switzerland
    temp.mpc.bus(ismember(temp.mpc.bus(:,1),bnR),:) = [];
    
    % Correct the bus type
    temp.mpc.bus(:,2) = 1; %PQ buses
    temp.mpc.bus(ismember(temp.mpc.bus(:,1),temp.mpc.gen(:,1)),2) = 2; %PV buses
    % Make slack bus selection automatic, only in switzerland
    ldm = strcmp(temp.mpc.geninfoTable.Technology,'Dam') & strcmp(temp.mpc.geninfoTable.Country,'CH')==1; % all dams in switzerland
    pm = temp.mpc.geninfoTable.Pmax; % the Pmax column from the table
    pm(~ldm) = 0;                    % set Pmax to zero of all gen's that are not a hydrom dam in switzerland
    [~, b] = max(pm);                % get the index of the hydro dam with the largest Pmax
    temp.mpc.bus(temp.mpc.bus(:,1)==temp.mpc.geninfoTable.idIntBus(b),2) = 3;  % Slack bus, Switzerland
    
    % Find all candidate generators
    canGenIdx = table2array(temp.mpc.geninfoTable(:,'CandidateUnit')) == 1;
    % Set the gen status to all candiate units to zero (out-of-service)
    temp.mpc.gen(canGenIdx,8) = 0;
    % Alternative: remove all candidate units from the data
    % Remove all candidate generators
    % temp.mpc.gen(canGenIdx,:) = [];
    % Remove the candidate generators rows from the dispatch
    % temp.genPositions(canGenIdx,:) = [];
    % Remove the candidate generators rows form the reserves procurment
    % temp.FCRprocurement(canGenIdx,:) = [];
    % temp.posFRRprocurement(canGenIdx,:) = [];
    % temp.negFRRprocurement(canGenIdx,:) = [];
    % Remove the gen info from geninfoTable
    % temp.mpc.geninfoTable(canGenIdx,:) = [];  
    % !!!NOTE: Even if the candidate units are not removed from the data they
    % will not participate in the Frequency control because the have zero Pmax and Pmin.
    
    % Find all Oil-DNS generators and change the status from dispatchable
    % to non-dispatchable. 
    % !!!!!!! This is only temporarely, becuase eMark does not perform load shedding. !!!!!!!!!!!
    % Find Oil-DNS units
    oilDNS = strcmp(temp.mpc.geninfoTable.Technology, 'Oil-DNS');
    % Make these units as Non-dispatcahble, which will stop them at
    % participating in the Frequency control 
    temp.mpc.geninfoTable(oilDNS,'UnitType') = {'NonDispatchable'};
    
    %% Created the mpc format in acordance to the SSA module requrements
    data           = temp.mpc;
    
    % Extend the gen matrix with additional columns:
    % 21 columns is the defoult mpc.gen size, 4 for additional column used by 
    % the Matpower, 1 column for the dispatchable state, 2 columns for the  
    % ramp rates, 4 columns for the reserves
    data.gen(:,34) = 0; %add aditional columns
    data.gen(:,7)  = data.baseMVA; %base MVA
    
    % Add the ramp rates of dispatchable non-hydro units
    data.gen(:,27) = data.geninfoTable.RU;       % ramp up MW/min
    data.gen(:,28) = data.geninfoTable.RD;       % ramp down MW/min
    
    % Check for dispatchable and non-dispatchable unit data
    data.gen(:,26) = strcmp(data.geninfoTable.UnitType,'Dispatchable'); % dispatchable/nondispatchable units (1/0)
    
    % Create the ramp rates for the dispatchable hydro units. The other
    % dispatchable units already have ramp rate data.
    idxDisHy = strcmp(data.geninfoTable.Technology,'Dam') + strcmp(data.geninfoTable.Technology,'Pump'); % the index of all dispatchable hydro units
    idxDisHy(strcmp(data.geninfoTable.Country,'CH')==0) = 0; % remove the units not belonging to the swiss zone
    data.gen(:,27:28) = data.gen(:,27:28) + idxDisHy*50; % ramp rate of 50 MW/min
    
    % Set the Qmax and Qmin
    % if ~any(data.gen(:,4)~=0)
    %    pfGDI = 0.80;  % cosinus fi for dispatchable units
    %    pfGND = 0.95;  % cosinus fi for non-dispatchable units
    %    data.gen(data.gen(:,26)==1,4) = tan(acos(pfGDI)) * data.gen(data.gen(:,26)==1,9);
    %    data.gen(data.gen(:,26)==0,4) = tan(acos(pfGND)) * data.gen(data.gen(:,26)==0,9);
    %    data.gen(:,5) = -data.gen(:,4);
    % end
    
    % Remove reactive power, due to source unknown
    data.bus(:,4)      = 0;  
    
    % Sort the gen data according to bus number and get sorting index
    [data.gen, idxGen] = sortrows(data.gen,1);

    % Find dispatchable and non-dispatchable units
    idxDI              = data.gen(:,26)==1;
    idxND              = data.gen(:,26)==0;

    % Create dispatchable and non-dispatachable data filds in the mpc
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
    
    %% Set the bus structure
    % Sort buses
    [data.bus, idxb]   = sortrows(data.bus,1);
    
    % Set the initial bus voltage magnitude, for the PF, if they are not given
    if sum(data.bus(:,8)) < 0.5*length(data.bus(:,8)),  data.bus(:,8) = 1;  end
    
    % Set bus voltage limits
    % Check and correct the Vmin
    % If Vmin = 0 / data does not exist
    data.bus(data.bus(:,13)==0,13)  = 0.92;
    % If Vmin > 0.92 / larger than what is expected
    data.bus(data.bus(:,13)>0.92,13) = 0.92;
    % Check and correct the Vmax
    % If Vmax = 0 / data does not exist
    data.bus(data.bus(:,12)==0,12)  = 1.1;
    % If Vmax < 1.1 / smaller than what is expected
    data.bus(data.bus(:,12)<1.1,12) = 1.1;
    % NOTE: When no data is given about Vmin and Vmax, the default values
    % of 0.92 and 1.1, respectively are selected. This values are based on
    % the performed literature review. Also if data exists and if Vmin is
    % higher than 0.92, the given data is corrected to be 0.92. Same is
    % done for Vmax, such that if Vmax is smaller than 1.1, the given data
    % is corrected to be 1.1.

    %% Add power dispatch in to the mpc dispatchable and non-dispatchable fields
    % Sort the gen dispatch according to gen order
    genPositions         = temp.genPositions(idxGen,:);

    % Add the generation dispatch into the mpc structure
    data.powerOutputDI   = genPositions(idxDI,:);
    data.powerOutputND   = genPositions(idxND,:);

    %% Add the reserves procurment according to reserve type
    % Sort reserves order according to gen order
    FCRprocurement       = temp.FCRprocurement(idxGen,:);
    posFRRprocurement    = temp.posFRRprocurement(idxGen,:);
    negFRRprocurement    = temp.negFRRprocurement(idxGen,:);

    % Get from input data
    Rone_pos             = FCRprocurement(idxDI,:);
    Rone_neg             = Rone_pos;
    Rtwo_pos             = posFRRprocurement(idxDI,:);
    Rtwo_neg             = negFRRprocurement(idxDI,:);
    Rthr_pos             = [];
    Rthr_neg             = [];

    % Create resrves structure
    reserves.Rone_pos    = Rone_pos;
    reserves.Rone_neg    = Rone_neg;
    reserves.Rtwo_pos    = Rtwo_pos;
    reserves.Rtwo_neg    = Rtwo_neg;
    reserves.Rthr_pos    = Rthr_pos;
    reserves.Rthr_neg    = Rthr_neg;

    % Add the reserves into the mpc structure
    data.reserves        = reserves;
    
    %% Add the demand
    hourlyDemandBus      = temp.loadRealization(idxb,:);
    data.hourlyDemandBus = hourlyDemandBus;
    
    %% Add the dispatch / power flow type
    data.disMethod = rawData.FlowType;
    
    %% Remove unused fields from the data structure
    if isfield(data, 'businfoTable'),  data = rmfield(data, 'businfoTable');  end
    if isfield(data, 'branchinfoTable'),  data = rmfield(data, 'branchinfoTable');  end
    if isfield(data, 'geninfoTable'),  data = rmfield(data, 'geninfoTable');  end
    if isfield(data, 'geninfo'),  data = rmfield(data, 'geninfo');  end
    
    %% Identify overloaded branches
    remIn = ismember(rawData.mpc.branch(:,1:2),mpcRem.branch(:,1:2),'rows'); %index of the removed lines and transformers
    branchFlow(remIn,:) = [];
    overLoad    = zeros(size(branchFlow)); %overloaded lines
    lineLoading = zeros(size(branchFlow)); %line loading in (%)
    for i = 1 : size(branchFlow,2)
       overLoad(:,i)    = branchFlow(:,i) > data.branch(:,6);
       lineLoading(:,i) = 100*abs(branchFlow(:,i)./data.branch(:,6)); %in %
    end
    nOverLoad = sum(overLoad,1);      %number of overloaded lines at each time step
    lineLoadedR = lineLoading > 80;   %lines with loading larger than 80%
    nlineLoaded = sum(lineLoadedR,1); %number of lines with loading larger than 80%
    
    % Create a new data structure for the line loading and the removed
    % lines/buse/data from the mpc received with the interface
    lineCond.overLoad    = overLoad;
    lineCond.lineLoading = lineLoading;
    lineCond.nOverLoad   = nOverLoad;
    lineCond.lineLoadedR = lineLoadedR;
    lineCond.nlineLoaded = nlineLoaded;
    lineCond.mpcRem      = mpcRem;
    
    % Add the line condition data to the mpcCas
    data.lineCond = lineCond;
    
    %% Sort branches
    % minC1 = min(data.branch(:,1:2),[],2);
    % maxC2 = max(data.branch(:,1:2),[],2);
    % data.branch(:,1) = minC1;
    % data.branch(:,2) = maxC2;
    data.branch      = sortrows(data.branch);
end