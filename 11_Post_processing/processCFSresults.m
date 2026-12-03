function [ cfsResults ] = processCFSresults( data, cp, cfsRes )
% PROCESSCFSRESULTS is post-processing of the cascading simulation results
% and storing the results from all zones in a power system and selected
% zones in a power system. Depending on which results are required further
% (for any of the Methods or just displaying) and extra data field is
% created where the unused but potentially useful data is stored.

% Inputs:
% data          a data structure containing all of the power system data
% cp            a data structure containing all of the control parameters
% cfsRes        a raw data structure containing all outputs from the CFS

% Outputs:      
% cfsResults    a data structure containing all relevant results from the CFS

%% History of changes/modifications/upgrades
% When              % Who               % What
% 14.08.2019        B.Gjorgiev          Created
% 23.06.2023        B.Gjorgiev          Upgraded with under/over voltage of frequency list
% 17.08.2023        B.Gjorgiev          Upgraded with risk computations
% 22.07.2024        B.Gjorgiev          Upgraded with Resilience computations and vulnerability and resilience stats
% 14.05.2026        B.Gjorgiev          Added optional OLTC diagnostics
% 28.07.2026        B.Gjorgiev          Stored full-support DNS metrics
% 29.07.2026        B.Gjorgiev          Corrected selected-zone filtering and importance lists
% 22.10.2026        B.Gjorgiev          Passed operating-hour identities to scenario risk accounting (assisted by Codex, Astra 6.0)
% 23.10.2026        B.Gjorgiev          Clarified unavailable risk-reference comparisons (assisted by Codex, Astra 6.0)
% 23.10.2026        B.Gjorgiev          Added descriptive branch profiles (assisted by Codex, Astra 6.0)
% 25.10.2026        B.Gjorgiev          Tagged results and saved references with DNS mode (assisted by Codex, Astra 6.0)
% 06.11.2026        B.Gjorgiev          Added observational balancing records (assisted by Codex, Astra 6.0)
% 07.11.2026        B.Gjorgiev          Applied one configured coverage percentage to reserve results (assisted by Codex, Astra 6.0)
% 07.11.2026        B.Gjorgiev          Retained balancing records for optional analysis without a parallel estimate (assisted by Codex, Astra 6.0)
% 30.11.2026        B.Gjorgiev          Added a configurable total-event DNS cutoff (assisted by Codex, Astra 6.0)

    %% Flags
    % DNS cutoff threshold
    dnsCutoffMW = 0;
    % 0 disables filtering (Default). For example, 0.05 sets event DNS below
    % 50 kW to zero. Compare the total over the assessed area, not each bus.
    % Whole-system and selected-zone results are filtered independently.
    % Events remain in the sample; raw cascade stages remain unchanged.
    % Programmatic callers may override the local value without a config edit.
    if isfield(cp,'dnsCutoffMW'),  dnsCutoffMW = cp.dnsCutoffMW;  end
    if ~isnumeric(dnsCutoffMW) || ~isreal(dnsCutoffMW) || ~isscalar(dnsCutoffMW) || ~isfinite(dnsCutoffMW) || dnsCutoffMW < 0
        error('Cascades:InvalidDNSCutoff', 'dnsCutoffMW must be a finite nonnegative scalar in MW; 0 disables filtering.')
    end
    
    % Importance list usage
    typeOfStor = 1;
    % 1  use the importance list of all zones even when a specific zone is
    %    selected for analyses, i.e. expansion planning decisions (Importance list based EP)
    % 2  use the importance list of the selected zone(s) for expansion
    %    planning decision (Importance list based EP)
    
    %% Input parameters
    cp = checkDNSReference(cp);
    nH              = cp.nH;                  % number of simulation hours
    nC              = cp.nC;                  % number of contingencies per loading condition
    simHours        = cp.simHours;            % the simulation hours
    demandBus       = data.hourlyDemandBus;   % the power demand at each bus
    zones           = cp.zones;               % the selected zones for simulation
    zoneRes         = cp.zoneRes;             % the storing/printing of the results according to selected zones
    contBranchList  = cp.contBranchList;      % the branch contingency list
    contGenList     = cp.contGenList;         % the generator contingency list
    contGenListDer  = cp.contGenListDer;      % the generator derated contingency list
    bfpList         = cp.bfpList;             % the branch failure probability list
    gfpList         = cp.gfpList;             % the generator failure probability list
    gdpList         = cp.gdpList;             % the generator derated probability list
    Ref             = cp.Ref;                 % the reference DNS;
    resTime         = data.restorationTime;   % the restoration time for a range of power loss
    ZONE            = 11;                     % the zone column index in the bus data

    branch = data.branch;
    nBranch = size(branch, 1);
    
    %% Create a data structure from the array of cells
    cfsRes  = cat(1,cfsRes{:});
    if isfield(cfsRes,'dcDispatchRetained')
        cfsResults.dcDispatchRetainedHours = reshape(simHours([cfsRes.dcDispatchRetained]),1,[]);
    end

    %% OLTC diagnostics
    oltcDiagnostics = [];
    if cp.symMod == "AC" && isfield(cfsRes, 'oltcDiagnostics')
        oltcDiagnostics = OLTCDiagnostics.aggregateHours({cfsRes.oltcDiagnostics});
    end
    
    %% Security results: DNS
    % (1) Demand not served (DNS), All zones
    dnsBusMw = getStructField(cfsRes, 'dnsMwBus'); % raw data
    if dnsCutoffMW > 0
        if iscell(dnsBusMw)
            for hour = 1:numel(dnsBusMw)
                dnsBusMw{hour} = filterEventDNS(dnsBusMw{hour},dnsCutoffMW);
            end
        else
            dnsBusMw = filterEventDNS(dnsBusMw,dnsCutoffMW);
        end
    end
    if iscell(dnsBusMw)
        dnsConMw    = squeeze(sum(cat(3,dnsBusMw{:}),1));  % DNS per contingency, per hour
        if iscolumn(dnsConMw), dnsConMw = dnsConMw'; end
        dnsMw       = reshape(dnsConMw,[],1);              % single vector of DNS
        dnsBusConMw = squeeze(cat(2,dnsBusMw{:}));         % DNS per bus, per contingency
    else % single set of contingencies, single hour
       dnsMw       = sum(dnsBusMw)'; 
       dnsBusConMw = dnsBusMw;
    end 
    
    % (2) Normalized DNS, All zones
    demandBus(demandBus<0) = 0;                            % filter the imports from the demand
    loadTotal = sum(demandBus(:,simHours));                % total demand
    if iscell(dnsBusMw)
        dnsConNo    = dnsConMw./loadTotal;                 % normalized DNS per contingency, per hour
        dnsNo       = reshape(dnsConNo,[],1);              % single vector of normalized DNS
        dnsBusConNo = dnsBusConMw./kron(demandBus(:,simHours), ones(1, nC));  % normalized DNS per bus, per contingency
        dnsBusConNo(isnan(dnsBusConNo)) = 0;               % replace NaN with zero (nodes without demand)
    else % single set of contingencies, single hour
        dnsNo       = dnsMw./loadTotal;
        dnsBusConNo = dnsBusConMw./kron(demandBus(:,simHours), ones(1, nC)); % normalized DNS per bus, per contingency
        dnsBusConNo(isnan(dnsBusConNo)) = 0;              % replace NaN with zero (nodes without demand)
    end
    
    % (3) Demand not served (DNS), Selected zones
    % Remove the DNS of the buses not belonging at the selected zones
    dnsBusMwZ = cell(length(dnsBusMw),1);
    idxBZ = ~ismember(data.bus(:,ZONE),zones);             % buses that do not belong to the selected zones
    if iscell(dnsBusMw)
        for i = 1 : length(dnsBusMw)
           kb = cell2mat(dnsBusMw(i));                     % the DNS per bus, per contingency, for the current hour "i"
           kb(idxBZ,:) = 0;                                % remove the DNS from the buses that do not belong to the selected zone
           dnsBusMwZ{i} = kb;                              % update the cell
           if dnsCutoffMW > 0
               dnsBusMwZ{i} = filterEventDNS(kb,dnsCutoffMW);
           end
        end
        % The DNS at the selected zones
        dnsConMwZ    = squeeze(sum(cat(3,dnsBusMwZ{:}),1));   % DNS per contingency, per hour
        if iscolumn(dnsConMwZ), dnsConMwZ = dnsConMwZ'; end
        dnsMwZ       = reshape(dnsConMwZ,[],1);               % single vector of DNS
        dnsBusConMwZ = squeeze(cat(2,dnsBusMwZ{:}));
    else % single set of contingencies, single hour
        kb = dnsBusMw;
        kb(idxBZ,:)  = 0;
        if dnsCutoffMW > 0
            kb = filterEventDNS(kb,dnsCutoffMW);
        end
        dnsConMwZ    = sum(kb)';
        dnsMwZ       = sum(kb)';
        dnsBusConMwZ = kb;
    end
    
    % (4) Normalized DNS, Selected zones
    demandBusZ   = demandBus;
    demandBusZ(~ismember(data.bus(:,ZONE),zones),:) = 0;   % remove the demand from the buses that do not belong to the selected zone
    demandZ      = sum(demandBusZ(:,simHours));            % the total demand for the simulation hours
    dnsConNoZ    = dnsConMwZ./demandZ;                     % the normalized DNS at each hour
    % With no demand in a selected zone, zero DNS represents zero normalized
    % loss. Nonzero DNS divided by zero instead indicates inconsistent data.
    zeroOverZero = ~isfinite(dnsConNoZ) & dnsConMwZ == 0;
    dnsConNoZ(zeroOverZero) = 0;
    if any(~isfinite(dnsConNoZ),'all')
        error('Cascades:InvalidZonalDNSNormalization', ...
            'Selected-zone DNS cannot be normalized because its demand is zero.')
    end
    dnsNoZ       = reshape(dnsConNoZ,[],1);                % single vector of normalized DNS
    dnsBusConNoZ = dnsBusConMwZ./kron(demandBusZ(:,simHours), ones(1, nC));  % normalized DNS per bus, per contingency
    dnsBusConNoZ(isnan(dnsBusConNoZ)) = 0;                 % replace NaN with zero (nodes without demand)
    if any(~isfinite(dnsBusConNoZ),'all')
        error('Cascades:InvalidZonalDNSNormalization', ...
            'Bus-level selected-zone DNS cannot be normalized because its demand is zero.')
    end

    %% Security results: Line outage occurrence
    % (1) Line outage occurrence, All zones
    ltLine      = getStructField(cfsRes, 'numLineTripped'); % raw data
    if iscell(ltLine)
        ltCont      = squeeze(sum(cat(3,ltLine{:}),1)); % Line outage occurrences per contingency, per hour
        lineTripped = reshape(ltCont,[],1);             % single vector of Line outage occurrences
    else
        lineTripped = sum(ltLine);
    end
    % (2) Line outage occurrence, Selected zones
    [ lineTrippedZ, idxLZ ] = outOccZones( data, ZONE, zones, ltLine );
    % NOTE: The exclusion of the interconnectors is not further used, i.e.
    % the lineTrippedZ is used for comparative reasons!
    
    %% Security results: Tie line outage occurrence
    tieFail   = getStructField(cfsRes, 'tieFail'); % final status
    if iscell(tieFail)
        tieFailTot = cat(2,tieFail{:});
        tieFailTot = tieFailTot';
    else
        tieFailTot = tieFail;
    end
    
    %% Conditional value at risk
    cVar    = getStructField(cfsRes, 'cVar'); % final loading
    
    if iscell(cVar)
        
        cVarTot = cat(2,cVar{:}); % Total final loading of tie lines
        cVarTot = cVarTot';
    else
        cVarTot = cVar;
    end
    
    %% Adjacent branches
    adjFail   = getStructField(cfsRes, 'adjFail'); % final status
    if iscell(adjFail)
        adjFailTot = cat(2,adjFail{:});
        adjFailTot = adjFailTot';
    else
        adjFailTot = adjFail;
    end
    
    %% Outage impact data
    % (1) The line impact on the impact on DNS, All zones
    lineDNSOccur = cat(2,cfsRes.dnsLine);
    if dnsCutoffMW > 0
        % Rebuild the core's DNS attribution in the existing loop below,
        % using the same event totals as all other post-processed results.
        lineDNSOccur(:) = 0;
    end
    
    % (2) The frequency of line overload, All zones
    lineFreOccur = cat(2,cfsRes.freqLine);
    
    % (3) The line impact on DNS, Selected zones
    lineDNSOccurZ = zeros(nBranch,nH);
    for hour = 1:nH
        for event = 1:numel(contBranchList{hour})
            sample = (hour-1)*nC+event;
            branches = contBranchList{hour}{event};
            lineDNSOccurZ(branches,hour) = lineDNSOccurZ(branches,hour)+dnsMwZ(sample);
            if dnsCutoffMW > 0
                lineDNSOccur(branches,hour) = lineDNSOccur(branches,hour)+dnsMw(sample);
            end
        end
    end
    
    % (4) The frequency of line overload, Selected zones
    lineFreOccurZ = lineFreOccur;
    % idxO = ~(ismember(data.bus(branch(:,1),ZONE),zones) | ismember(data.bus(branch(:,2),ZONE),zones)); % index of the interconnectors
    lineFreOccurZ(idxLZ,:) = 0;
    
    %% Voltage occurrences
    if cp.symMod == "AC"
        %% Undervoltage occurrence
        busUnderOccur = cat(2,cfsRes.underVoltage); % final status

        % Remove from the statistic the buses that do not belong to the selected zone
        busUnderOccurZ = busUnderOccur;
        busUnderOccurZ(idxBZ,:) = 0;

        %% Overvoltage occurrence
        busOverOccur  = cat(2,cfsRes.overVoltage); % final status

        % Remove from the statistic the buses that do not belong to the selected zone
        busOverOccurZ = busOverOccur;
        busOverOccurZ(idxBZ,:) = 0;
    end
    
    %% Cascading stages
    [stageTotal, st, stZ] = getCasStages(cfsRes, contBranchList, idxBZ);

    % (1) Get worst cascade, all zones
    [ wos, wds ]   = getWoStage( st, data, cp, demandZ );
    % (2) Get worst cascade, selected zones
    [ wosZ, wdsZ ] = getWoStage( stZ, data, cp, demandZ );
    
    %% Reserves utilization
    % The reserves used by each unit, for each contingency (sn) and for each hour (hr)
    rvrUsedAll = getStructField(cfsRes, 'rvrUsed', true);
    
    % Store reserve output data
    coverage = 99;
    if isfield(cp,'reserveCoverage'), coverage = cp.reserveCoverage; end
    demandEvents = {};
    if isfield(cfsRes,'reserveDemand')
        demandEvents = [cfsRes.reserveDemand];
    end
    reserveResults = computeReserve(data,rvrUsedAll,coverage,demandEvents);
    if isfield(cfsRes,'reserveDemand')
        downReference = NaN;
        if isfield(cp,'reserveReferenceDownMW'), downReference = cp.reserveReferenceDownMW; end
        reference = [max([cfsRes.reserveReferenceUpMW]),downReference];
        reserveResults.balancingRecords = struct('events',{demandEvents},'referenceMW',reference);
    end

    %% Remove permanent outages from simulation results (if such lines exists)
    lineTripped = lineTripped - length(find(branch(:,11)==0));
    
    %% Create the importance lists
    % (1) Create the line importance list based on the impact on DNS
    % (2) Create the line importance list based on the frequency of line overload
    [ lineDNSList, lineFreList ]   = importanceListLine( lineDNSOccur, lineFreOccur ); % All zones
    [ lineDNSListZ, lineFreListZ ] = importanceListLine( lineDNSOccurZ, lineFreOccurZ ); % Selected zones
    
    if cp.symMod == "AC"
        % (3) Create the frequency of bus undervoltage list
        % (4) Create the frequency of bus overvoltage list
        [ busUnderList, busOverList ]   = importanceListBus( busUnderOccur, busOverOccur ); % All zones
        [ busUnderListZ, busOverListZ ] = importanceListBus( busUnderOccurZ, busOverOccurZ ); % Selected zones
    end
    
    % NOTE: the importance lists for the selected zones are not used for
    % the expansion planning, only for comparison!
    
    %% Compute the resilience (integrated performance loss)
    % We quantify the system resilience via the integrated performance loss in MWh, 
    % calculated as the area outlined by the transient in the supplied load (MW) 
    % and the time to recover (h) following an event.
    [ensMwh, ensMwhZ] = calResilience(resTime, dnsMw, dnsMwZ);

    %% Calculate the difference between the risk curves (distribution)
    % (1) the difference between DNS distributions
    % (2) the difference between Line outage occurrences distributions
    % The reference distribution has the same geographic scope as the main
    % stored result. Only that comparison receives full-support metrics;
    % the extra geographic result has no separate matching reference.
    if zoneRes == 1
        [ disDiff, dnsMetrics ] = diffEstimation( dnsNo, dnsMw, lineTripped, cp );
        [ disDiffZ ] = diffEstimation( dnsNoZ, dnsMwZ, lineTripped, cp );
    else
        [ disDiff ] = diffEstimation( dnsNo, dnsMw, lineTripped, cp );
        [ disDiffZ, dnsMetrics ] = diffEstimation( dnsNoZ, dnsMwZ, lineTripped, cp );
    end
    
    % The distribution difference is only calculated with respect to the DNS

    %% Calculate the risk using the DNS
    [ Risk ]  = computeRisk( dnsMw, contBranchList, contGenList, contGenListDer, bfpList, gfpList, gdpList, simHours );
    [ RiskZ ] = computeRisk( dnsMwZ, contBranchList, contGenList, contGenListDer, bfpList, gfpList, gdpList, simHours );
    
     %% Calculate the risk using the ENS
    [ RiskENS ]  = computeRisk( ensMwh, contBranchList, contGenList, contGenListDer, bfpList, gfpList, gdpList, simHours );
    [ RiskENSZ ] = computeRisk( ensMwhZ, contBranchList, contGenList, contGenListDer, bfpList, gfpList, gdpList, simHours );

    %% Calculate the risk difference
    [ riskDiff ]  = riskDifference( Risk, Ref, nH, nC );
    [ riskDiffZ ] = riskDifference( RiskZ, Ref, nH, nC );
    
    if isempty(riskDiff) && ~isfield(Ref,'Risk') && cp.selMethod == 0 && ~isfield(cp,'selMethodchange')
        disp('NOTE: The risk difference is not calculated because no reference Risk is stored.')
    elseif isempty(riskDiff) && cp.selMethod == 0 && ~isfield(cp,'selMethodchange')
        disp('NOTE: The risk difference is not calculated because the reference Risk is empty, or its accounting method or number of contingencies differs.')
    end
    
    % NOTE: The risk difference is only computed with respect to the DNS 

    %% Compute the vulnerability and resilience statistics
    [vulStat, vulStatZ, resStat, resStatZ] = vulResStats(dnsMw, dnsMwZ, ensMwh, ensMwhZ);

    %% Save risk curve and aggregated risk as a reference
    if cp.saveRef.DL == 1
        Ref = struct('dnsMode',dnsMode(cp));
        Ref.dnsCutoffMW = dnsCutoffMW;
        if zoneRes == 1
            Ref.dnsMw = dnsMw;
            Ref.dnsNo = dnsNo;
            Ref.Risk  = Risk;
        else
            Ref.dnsMw = dnsMwZ;
            Ref.dnsNo = dnsNoZ;
            Ref.Risk  = RiskZ;
        end
        Ref.nlf   = lineTripped;
        Ref.numC  = nH*nC;
        % Saved references contain one DNS and line-failure outcome for
        % every simulated event, including zero outcomes.
        Ref.zeroDNSOmitted = false;
        Ref.zeroNLFOmitted = false;
        save(strcat(cp.fPath,'\refDL_',cp.symMod),'Ref');
    end

    %% %%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
    %           STORE CASCADING SIMULATION RESULTS
    %%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
    if typeOfStor == 1
        if zoneRes == 1
            % MAIN Results
            cfsResults.disDiff         = disDiff;       % the distribution difference
            cfsResults.dnsMetrics      = dnsMetrics;    % full-support DNS distribution metrics
            cfsResults.dnsMw           = dnsMw;         % DNS values over all of the simulated events/contingencies in MW    
            cfsResults.dnsNo           = dnsNo;         % normalized DNS values over all of the simulated events/contingencies
            cfsResults.ensMwh          = ensMwh;        % ENS values over all of the simulated events/contingencies in MWh   
            cfsResults.wos             = wos;           % the worst cascade: largest number of stages
            cfsResults.wds             = wds;           % the worst cascade: highest DNS
            cfsResults.tieFail         = tieFailTot;    % record of all tie line trips for all simulated events
            cfsResults.cVar            = cVarTot;       % record of the conditional value at risk for all simulated events
            cfsResults.adjFail         = adjFailTot;    % record of all adjacent line trips for all simulated events
            cfsResults.Risk            = Risk;          % the risk of cascading failures - DNS based
            cfsResults.riskDiff        = riskDiff;      % the risk difference - DNS based
            cfsResults.RiskENS         = RiskENS;       % the risk of cascading failures - ENS based
            cfsResults.dnsBusConMw     = dnsBusConMw;   % the DNS per bus and contingency
            cfsResults.dnsBusConNo     = dnsBusConNo;   % the normalized DNS per bus and contingency
            cfsResults.vulStat         = vulStat;       % the vulnerability distribution statistics
            cfsResults.resStat         = resStat;       % the resilience distribution statistics
            
            % Additional Results: Selected zones
            cfsResults.extra.disDiffZ  = disDiffZ;      % the distribution difference
            cfsResults.extra.dnsMwZ    = dnsMwZ;        % DNS values over all of the simulated events/contingencies in MW in the selected zones
            cfsResults.extra.dnsNoZ    = dnsNoZ;        % normalized DNS values over all of the simulated events/contingencies in the selected zones
            cfsResults.extra.ensMwhZ   = ensMwhZ;       % ENS values over all of the simulated events/contingencies in MWh
            cfsResults.extra.wosZ      = wosZ;          % the worst cascade: largest number of stages
            cfsResults.extra.wdsZ      = wdsZ;          % the worst cascade: highest DNS
            cfsResults.extra.RiskZ     = RiskZ;         % the risk of cascading failures
            cfsResults.extra.riskDiffZ = riskDiffZ;     % the risk difference
            cfsResults.extra.RiskENSZ  = RiskENSZ;         % the risk of cascading failures
            cfsResults.extra.dnsBusConMwZ = dnsBusConMwZ;  % the DNS per bus and contingency
            cfsResults.extra.dnsBusConNoZ = dnsBusConNoZ;  % the normalized DNS per bus and contingency
            cfsResults.extra.vulStatZ  = vulStatZ;      % the vulnerability distribution statistics
            cfsResults.extra.resStatZ  = resStatZ;      % the resilience distribution statistics
        else 
            % MAIN Results
            cfsResults.disDiff         = disDiffZ;      % the distribution difference
            cfsResults.dnsMetrics      = dnsMetrics;    % full-support DNS distribution metrics
            cfsResults.dnsMw           = dnsMwZ;        % DNS values over all of the simulated events/contingencies in MW    
            cfsResults.dnsNo           = dnsNoZ;        % normalized DNS values over all of the simulated events/contingencies
            cfsResults.ensMwh          = ensMwhZ;       % ENS values over all of the simulated events/contingencies in MWh 
            cfsResults.wos             = wosZ;          % the worst cascade: largest number of stages
            cfsResults.wds             = wdsZ;          % the worst cascade: highest DNS 
            cfsResults.Risk            = RiskZ;         % the risk of cascading failures
            cfsResults.riskDiff        = riskDiffZ;     % the risk difference
            cfsResults.RiskENS         = RiskENSZ;      % the risk of cascading failures
            cfsResults.dnsBusConMw     = dnsBusConMwZ;  % the DNS per bus and contingency
            cfsResults.dnsBusConNo     = dnsBusConNoZ;  % the normalized DNS per bus and contingency
            cfsResults.vulStat         = vulStatZ;      % the vulnerability distribution statistics
            cfsResults.resStat         = resStatZ;      % the resilience distribution statistics

           % Additional Results: All zones
            cfsResults.extra.disDiff   = disDiff;       % the distribution difference
            cfsResults.extra.dnsMw     = dnsMw;         % DNS values over all of the simulated events/contingencies in MW    
            cfsResults.extra.dnsNo     = dnsNo;         % normalized DNS values over all of the simulated events/contingencies
            cfsResults.extra.ensMwh    = ensMwh;        % ENS values over all of the simulated events/contingencies in MWh
            cfsResults.extra.wos       = wos;           % the worst cascade: largest number of stages
            cfsResults.extra.wds       = wds;           % the worst cascade: highest DNS       
            cfsResults.extra.tieFail   = tieFailTot;    % record of all tie line trips for all simulated events
            cfsResults.extra.cVar      = cVarTot;       % record of the conditional value at risk for all simulated events
            cfsResults.extra.adjFail   = adjFailTot;    % record of all adjacent line trips for all simulated events
            cfsResults.extra.Risk      = Risk;          % the risk of cascading failures
            cfsResults.extra.riskDiff  = riskDiff;      % the risk difference
            cfsResults.extra.RiskENS     = RiskENS;     % the risk of cascading failures
            cfsResults.extra.dnsBusConMw = dnsBusConMw; % the DNS per bus and contingency
            cfsResults.extra.dnsBusConNo = dnsBusConNo; % the normalized DNS per bus and contingency
            cfsResults.extra.vulStat     = vulStat;       % the vulnerability distribution statistics
            cfsResults.extra.resStat     = resStat;       % the resilience distribution statistics
        end
        % MAIN Results
        cfsResults.lineTripped         = lineTripped;   % record of all line/transformer trips over all of the simulated events/contingencies
        cfsResults.lineDNSOccur        = lineDNSOccur;  % DNS caused from each contingency at each hour
        cfsResults.lineFreOccur        = lineFreOccur;  % number of line overloads after each contingency at each hour
        cfsResults.lineDNSList         = lineDNSList;   % line impact to DNS list
        cfsResults.lineFreList         = lineFreList;   % frequency of line overload occurrence list
        if cp.symMod == "AC"
        cfsResults.busUnderOccur       = busUnderOccur; % bus undervoltage occurrences
        cfsResults.busOverOccur        = busOverOccur;  % bus overvoltage occurrences
        cfsResults.busUnderList        = busUnderList;  % frequency of bus undervoltage list
        cfsResults.busOverList         = busOverList;   % frequency of bus overvoltage list
        end
        
        % Additional Results: Selected zones
        cfsResults.extra.lineTrippedZ  = lineTrippedZ;  % record of all line/transformer trips over all of the simulated events/contingencies
        cfsResults.extra.lineDNSOccurZ = lineDNSOccurZ; % DNS caused from each contingency at each hour
        cfsResults.extra.lineFreOccurZ = lineFreOccurZ; % number of line overloads after each contingency at each hour
        cfsResults.extra.lineDNSListZ  = lineDNSListZ;  % line impact to DNS list
        cfsResults.extra.lineFreListZ  = lineFreListZ;  % frequency of line overload occurrence list
        if cp.symMod == "AC"
        cfsResults.extra.busUnderOccurZ= busUnderOccurZ;% bus undervoltage occurrences
        cfsResults.extra.busOverOccurZ = busOverOccurZ; % bus overvoltage occurrences
        cfsResults.extra.busUnderListZ = busUnderListZ; % frequency of bus undervoltage list
        cfsResults.extra.busOverListZ  = busOverListZ;  % frequency of bus overvoltage list
        end
        
        % NOTE: In this case the line failures, line impact on DNS, and the frequency of
        % line overload are used with respect to all zones! The one belonging
        % to the selected zones are only used for comparative analyses.
    else
        if zoneRes == 1
            % MAIN Results
            cfsResults.disDiff             = disDiff;       % the distribution difference
            cfsResults.dnsMetrics          = dnsMetrics;    % full-support DNS distribution metrics
            cfsResults.dnsMw               = dnsMw;         % DNS values over all of the simulated events/contingencies in MW    
            cfsResults.dnsNo               = dnsNo;         % normalized DNS values over all of the simulated events/contingencies  
            cfsResults.wos                 = wos;           % the worst cascade: largest number of stages
            cfsResults.wds                 = wds;           % the worst cascade: highest DNS
            cfsResults.lineTripped         = lineTripped;   % record of all line/transformer trips over all of the simulated events/contingencies
            cfsResults.lineDNSOccur        = lineDNSOccur;  % DNS caused from each contingency at each hour
            cfsResults.lineFreOccur        = lineFreOccur;  % number of line overloads after each contingency at each hour
            cfsResults.lineDNSList         = lineDNSList;   % line impact to DNS list
            cfsResults.lineFreList         = lineFreList;   % frequency of line overload occurrence list
            if cp.symMod == "AC"
            cfsResults.busUnderOccur       = busUnderOccur; % bus undervoltage occurrences
            cfsResults.busOverOccur        = busOverOccur;  % bus overvoltage occurrences
            cfsResults.busUnderList        = busUnderList;  % frequency of bus undervoltage list
            cfsResults.busOverList         = busOverList;   % frequency of bus overvoltage list
            end
            cfsResults.tieFail             = tieFailTot;    % record of all tie line trips for all simulated events
            cfsResults.cVar                = cVarTot;       % record of the conditional value at risk for all simulated events
            cfsResults.adjFail             = adjFailTot;    % record of all adjacent line trips for all simulated events
            cfsResults.Risk                = Risk;          % the risk of cascading failures
            cfsResults.riskDiff            = riskDiff;      % the risk difference
            cfsResults.RiskENS             = RiskENS;       % the risk of cascading failures
            cfsResults.dnsBusConMw         = dnsBusConMw;   % the DNS per bus and contingency
            cfsResults.dnsBusConNo         = dnsBusConNo;   % the normalized DNS per bus and contingency
            cfsResults.vulStat             = vulStat;       % the vulnerability distribution statistics
            cfsResults.resStat             = resStat;       % the resilience distribution statistics

            % Additional Results: Selected zones
            cfsResults.extra.disDiffZ      = disDiffZ;      % the distribution difference
            cfsResults.extra.dnsMwZ        = dnsMwZ;        % DNS values over all of the simulated events/contingencies in MW in the selected zones
            cfsResults.extra.dnsNoZ        = dnsNoZ;        % normalized DNS values over all of the simulated events/contingencies in the selected zones
            cfsResults.extra.wosZ          = wosZ;          % the worst cascade: largest number of stages
            cfsResults.extra.wdsZ          = wdsZ;          % the worst cascade: highest DNS
            cfsResults.extra.lineTrippedZ  = lineTrippedZ;  % record of all line/transformer trips over all of the simulated events/contingencies
            cfsResults.extra.lineDNSOccurZ = lineDNSOccurZ; % DNS caused from each contingency at each hour
            cfsResults.extra.lineFreOccurZ = lineFreOccurZ; % number of line overloads after each contingency at each hour
            cfsResults.extra.lineDNSListZ  = lineDNSListZ;  % line impact to DNS list
            cfsResults.extra.lineFreListZ  = lineFreListZ;  % frequency of line overload occurrence list
            if cp.symMod == "AC"
            cfsResults.extra.busUnderOccurZ= busUnderOccurZ;% bus undervoltage occurrences
            cfsResults.extra.busOverOccurZ = busOverOccurZ; % bus overvoltage occurrences
            cfsResults.extra.busUnderListZ = busUnderListZ; % frequency of bus undervoltage list
            cfsResults.extra.busOverListZ  = busOverListZ;  % frequency of bus overvoltage list
            end
            cfsResults.extra.RiskZ         = RiskZ;         % the risk of cascading failures
            cfsResults.extra.riskDiffZ     = riskDiffZ;     % the risk difference
            cfsResults.extra.RiskENSZ      = RiskENSZ;      % the risk of cascading failures
            cfsResults.extra.dnsBusConMwZ  = dnsBusConMwZ;  % the DNS per bus and contingency
            cfsResults.extra.dnsBusConNoZ  = dnsBusConNoZ;  % the normalized DNS per bus and contingency
            cfsResults.extra.vulStatZ      = vulStatZ;      % the vulnerability distribution statistics
            cfsResults.extra.resStatZ      = resStatZ;      % the resilience distribution statistics
        else 
            % MAIN Results
            cfsResults.disDiff             = disDiffZ;      % the distribution difference
            cfsResults.dnsMetrics          = dnsMetrics;    % full-support DNS distribution metrics
            cfsResults.dnsMw               = dnsMwZ;        % DNS values over all of the simulated events/contingencies in MW    
            cfsResults.dnsNo               = dnsNoZ;        % normalized DNS values over all of the simulated events/contingencies  
            cfsResults.wos                 = wosZ;          % the worst cascade: largest number of stages
            cfsResults.wds                 = wdsZ;          % the worst cascade: highest DNS 
            cfsResults.lineTripped         = lineTrippedZ;  % record of all line/transformer trips over all of the simulated events/contingencies
            cfsResults.lineDNSOccur        = lineDNSOccurZ; % DNS caused from each contingency at each hour
            cfsResults.lineFreOccur        = lineFreOccurZ; % number of line overloads after each contingency at each hour
            cfsResults.lineDNSList         = lineDNSListZ;  % line impact to DNS list
            cfsResults.lineFreList         = lineFreListZ;  % frequency of line overload occurrence list
            if cp.symMod == "AC"
            cfsResults.busUnderOccur       = busUnderOccurZ;% bus undervoltage occurrences
            cfsResults.busOverOccur        = busOverOccurZ; % bus overvoltage occurrences
            cfsResults.busUnderList        = busUnderListZ; % frequency of bus undervoltage list
            cfsResults.busOverList         = busOverListZ;  % frequency of bus overvoltage list
            end
            cfsResults.Risk                = RiskZ;         % the risk of cascading failures
            cfsResults.riskDiff            = riskDiffZ;     % the risk difference
            cfsResults.RiskENS             = RiskENSZ;      % the risk of cascading failures
            cfsResults.dnsBusConMw         = dnsBusConMwZ;  % the DNS per bus and contingency
            cfsResults.dnsBusConNo         = dnsBusConNoZ;  % the normalized DNS per bus and contingency
            cfsResults.vulStat             = vulStatZ;      % the vulnerability distribution statistics
            cfsResults.resStat             = resStatZ;      % the resilience distribution statistics

            % Additional Results: All zones
            cfsResults.extra.disDiff       = disDiff;       % the distribution difference
            cfsResults.extra.dnsMw         = dnsMw;         % DNS values over all of the simulated events/contingencies in MW    
            cfsResults.extra.dnsNo         = dnsNo;         % normalized DNS values over all of the simulated events/contingencies  
            cfsResults.extra.wos           = wos;           % the worst cascade: largest number of stages
            cfsResults.extra.wds           = wds;           % the worst cascade: highest DNS
            cfsResults.extra.lineTripped   = lineTripped;   % record of all line/transformer trips over all of the simulated events/contingencies
            cfsResults.extra.lineDNSOccur  = lineDNSOccur;  % DNS caused from each contingency at each hour
            cfsResults.extra.lineFreOccur  = lineFreOccur;  % number of line overloads after each contingency at each hour
            cfsResults.extra.lineDNSList   = lineDNSList;   % line impact to DNS list
            cfsResults.extra.lineFreList   = lineFreList;   % frequency of line overload occurrence list
            if cp.symMod == "AC"
            cfsResults.extra.busUnderOccur = busUnderOccur; % bus undervoltage occurrences
            cfsResults.extra.busOverOccur  = busOverOccur;  % bus overvoltage occurrences
            cfsResults.extra.busUnderList  = busUnderList;  % frequency of bus undervoltage list
            cfsResults.extra.busOverList   = busOverList;   % frequency of bus overvoltage list
            end
            cfsResults.extra.tieFail       = tieFailTot;    % record of all tie line trips for all simulated events
            cfsResults.extra.cVar          = cVarTot;       % record of the conditional value at risk for all simulated events
            cfsResults.extra.adjFail       = adjFailTot;    % record of all adjacent line trips for all simulated events
            cfsResults.extra.Risk          = Risk;          % the risk of cascading failures
            cfsResults.extra.riskDiff      = riskDiff;      % the risk difference
            cfsResults.extra.RiskENS       = RiskENS;       % the risk of cascading failures
            cfsResults.extra.dnsBusConMw   = dnsBusConMw;   % the DNS per bus and contingency
            cfsResults.extra.dnsBusConNo   = dnsBusConNo;   % the normalized DNS per bus and contingency
            cfsResults.extra.vulStat       = vulStat;       % the vulnerability distribution statistics
            cfsResults.extra.resStat       = resStat;       % the resilience distribution statistics
        end
    end
    
    % Additional data structures
    cfsResults.dnsMode                     = dnsMode(cp);
    cfsResults.dnsCutoffMW                 = dnsCutoffMW;   % reporting cutoff applied to each event total
    cfsResults.stageTotal                  = stageTotal;    % cascading stages
    cfsResults.reserveResults              = reserveResults;% reserve results and stats
    cfsResults.oltcDiagnostics             = oltcDiagnostics; % OLTC tap-movement diagnostics
    % Match the DNS scope of the primary importance lists, which can differ
    % from the displayed DNS scope when typeOfStor=1 and zoneRes=2.
    if typeOfStor == 1 || zoneRes == 1
        profileDNS = dnsMw; profileZones = [];
    else
        profileDNS = dnsMwZ; profileZones = zones;
    end
    cfsResults.branchProfile = branchImportanceProfile(branch,contBranchList, ...
        profileDNS,stageTotal,cfsResults.lineDNSList,cfsResults.lineFreList,simHours,profileZones);
    % In case data need to be saved do it here (the initial data set is already saved in the Cascades object)
    % cfsResults.data                      = data;          % keep a copy of the data in the results structure
end


% Zero all bus contributions only when their event total is below the cutoff.
function dnsBus = filterEventDNS(dnsBus,cutoffMW)
    totalDNS = sum(dnsBus,1);
    dnsBus(:,totalDNS > 0 & totalDNS < cutoffMW) = 0;
end
