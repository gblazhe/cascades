function [ dnsBusSn, numLT, dnsLine, freqLine, underVolt, overVolt, outageStage, dnsBusStage, rvrUsed, tieTrip, cVar, adjTrip, oltcDiag, reserveDemand ] = ...
    cfsACrun( mpcInitial, contBranchListSn, contGenListSn, contGenListDerSn, contGenListDerLvlSn, ...
    corrMethod, failAC, dispCN, opfSolver, pfSolver, opfLSactive, sn, hr, cp )
% CFSACRUN simulates cascading failures using AC power flow for each
% set of contingencies "sn".
% It performs: 
% 1) AC OPF if the dispatch is not provided
% 2) AC PF
% 3) Islands detection
% 4) Frequency control: (1) using provided reserves, (2) using all available generation
% 5) OLTC voltage control inside the AC PF wrapper (Optional)
% 6) Under frequency load shedding (UFLS)
% 7) Under voltage load shedding (UVLS)
% 8) Overload check

% It has two dispatch options:
% 1) Uses the power dispatch and reserves scheduling as an input
% 2) Calculates the power dispatch using runopf.m from Matpower

% Inputs:
% mpcInitial            a data structure containing all of the power system data
% contBranchListSn      the current set of branch contingencies
% contGenListSn         the current set of generator contingencies
% contGenListDerSn      the current set of generators in forced derated state 
% contGenListDerLvlSn   the availability percentile of the generators in derated state
% reservIn              the type of reserves input
% corrMethod            AC convergence correction method
% failAC                AC non-converged solution acceptance
% dispCN                display convergence success/failure notifications
% opfSolver             OPF solver settings
% pfSolver              PF solver settings
% opfLSactive           the active power losses
% sn                    the contingency set counter
% hr                    the simulation hour
% cp                    the control parameters/flags

% Outputs:
% mpc                   the updated mpc structure
% numLT                 the line tripped for the current "sn" set of contingencies
% dnsLine               the impact of line failures on load shedding, single iteration
% freqLine              the frequency of line overloads, single iteration
% outageStage           all cascading stages, single iteration
% dnsBusStage           the dns at each stage, single iteration
% tieTrip               the number of tripped tie lines
% adjTrip               the number of tripped lines adjacent to tie lines
% cVar                  the conditional value at risk
% oltcDiag              the OLTC tap movement diagnostics

%% History of changes/modifications/upgrades
% When              % Who               % What
% 00.00.2018        B. Gjorgiev         Created (Assisted by Bing Li and Alexander David)
% 17.01.2020        B. Gjorgiev         Major restructuring to make possible parallelization based on the contingencies
% 23.04.2021        A. Stankovski       Major update: Added option for independent AFC for different control zones and overload correction from AFC
% 00.07.2022        J. Wengler          Added the generator contingencies in the CFS 
% 22.06.2023        B. Gjorgiev         Update with under/over voltage frequency list
% 31.08.2023        B. Gjorgiev         Reduced the number of input arguments in the cfsACrun.m function
% 15.05.2026        B.Gjorgiev          Added optional OLTC blocked-attempt diagnostics
% 22.10.2026        B. Gjorgiev         Cached islands from actual protection trips (assisted by Codex, Astra 6.0)
% 25.10.2026        B.Gjorgiev          Selected DNS accounting after physical AC cascades (assisted by Codex, Astra 6.0)
% 06.11.2026        B. Gjorgiev          Added observational balancing records (assisted by Codex, Astra 6.0)
% 15.11.2026        B.Gjorgiev          Carried generator control state and bounded local frequency (assisted by Codex, Astra 6.0)
% 16.11.2026        B.Gjorgiev          Retained initial shedding for intact-event stage records (assisted by Codex, Astra 6.0)
% 18.11.2026        B.Gjorgiev          Preserved parent records when stable islands change order (assisted by Codex, Astra 6.0)

    %% Set the data indices
    % From Matpower adapted indexing
    [~, ~, ~, ~, BUS_I, BUS_TYPE, PD, QD, ~, ~, ~, VM, ~, ~, ZONE, VMAX, VMIN, ~, ~, ~, ~] = idx_bus;
    [~, ~, ~, ~, ~, ~, ~, ~, ~, ~, BR_STATUS, PF, ~, PT, ~, ~, ~, ~, ~, ~, ~] = idx_brch;
    [GEN_BUS, PG, QG, QMAX, QMIN, ~, ~, GEN_STATUS, PMAX, PMIN, ~, ~, ~, ~, ~, ~, ~, ~, ...
        ~, ~, ~, ~, ~, ~, ~, DIS, RUP, RDO, R1_POS, R1_NEG, R2_POS, R2_NEG, R3_POS, R3_NEG] = idxGen;
    % From Cascades indexing schema
    branchFlowCols = MPTool.brch.PF:MPTool.brch.QT;
    branchOltcCols = MPTool.brch.OLTC_ENABLED:MPTool.brch.OLTC_LAST_MOVE;
    branchUpdateCols = [MPTool.brch.TAP, branchFlowCols, branchOltcCols];

    %% Initialize control parameters (flags from the cp structure)
    f0           = cp.f0;               % System nominal frequency
    S_area       = cp.S_area;           % frequency characteristic of the synchronous area [MW/Hz]
    D_coeff      = cp.D_coeff;          % self-regulating effect of the load [%]
    fcMethod     = cp.fcMethod;         % frequency balancing method
    zoneCoeff    = cp.zoneCoeff;        % zone merger coefficient
    ocMethod     = cp.ocMethod;         % Correcting line overloads after frequency control (FC)
    reservIn     = cp.reservIn;         % flag that determines the type of reserves
    hidFail      = cp.hidFail;          % Hidden failures
    hidProb      = cp.hidProb;          % Probability of hidden failures
    branTripType = cp.branTripType;     % Deterministic .vs stochastic branch tripping 
    branFailMethod = cp.branFailMethod; % Tripping mechanism

    % Get the branch rating type
    RATE = cp.rateType(find(hr==cp.simHours,1));
    
    %% Initialize the data structure
    mpc = MPTool.ensureBranchColumns(mpcInitial);
    demandState = initReserveDemand(mpcInitial);
    recordDemand = ~isfield(cp,'recordReserveDemand') || cp.recordReserveDemand;
    % Save original control zones
    zonesOriginal = mpc.bus(:, ZONE);

    nBranch = size(mpc.branch, 1);
    nBus    = size(mpc.bus, 1);
    oltcDiag = OLTCDiagnostics.newRun(nBranch, cp);
    
    %% Initialize a single simulation
    idxOverload      = contBranchListSn;                   % the initial set of overloads (in the beginning equal to the initial contingencies)
    rvrTotal         = 0;                                  % the amount of power shift due to AFC
    dns              = 0;                                  % the load shedded
    stageCount       = 0;                                  % cascading stages counter
    numLT            = zeros(nBranch, 1);                  % the line tripped for the current "sn" set of contingencies
    dnsLine          = zeros(nBranch, 1);                  % the impact of line failures on load shedding, single iteration
    freqLine         = zeros(nBranch, 1);                  % the frequency of line overloads, single iteration
    underVolt        = zeros(nBus,1);                      % the frequency of bus undervoltage, single iteration
    overVolt         = zeros(nBus,1);                      % the frequency of bus overvoltage, single iteration
    outageStage      = cell(1);                            % all cascading stages, single iteration
    dnsBusStage      = cell(1);                            % the dns at each stage, single iteration
    recIsl           = struct();                           % create a temporary structure for the island recording 
    recIsl.islands   = [];                                 % record island
    recIsl.state     = [];                                 % record island state (stable, unstable)
    recIsl.zones     = [];                                 % record starting control zones, power flows and sizes
    recIsl.bus       = [];                                 % record the PF over buses and tie lines
    isolPriv         = [];                                 % isolated islands from the previous stage
    % tieTrip        = 0;                                  % the number of tripped tie lines
    % adjTrip        = 0;                                  % the number of tripped lines adjacent to tie lines
    cVar             = 0;                                  % the conditional value at risk
    
    %% Find the initial control zones and power flows
    % Note: The function can change the mpc structure by merging small control zones!
    % Control zones and power flows
    zoneCoeff      = zoneCoeff/100;                      % adjusting the zone merger coefficient to [%]
    [mpc, zonesInitial, mpcBus, ~, ~] = identifyZones( mpc, fcMethod, zoneCoeff, 1, PG, PD, PF, PT, ZONE, BR_STATUS, BUS_I, mpcInitial.bus );
    mpcInitial.singleBusZoneBuses = mpc.singleBusZoneBuses;
    
    %% Updated generator state
    % This function is 1) turning off all generators that are failed (in
    % the contingency list) and 2) corrects the generator's max output 
    % if it is in a forced derated state.
    [mpc, genResCorr] = setGenFaildState( mpc, mpcInitial, contGenListSn, ...
            contGenListDerSn, contGenListDerLvlSn, PG, QG, QMAX, QMIN, GEN_STATUS, ...
            PMAX, PMIN, R1_POS, R1_NEG, R2_POS, R2_NEG, R3_POS, R3_NEG );
    % Initialize response state after initiating failures and deratings.
    mpc.gen = updateReserveState(mpc.gen);
    [ACTIVE,PEAK] = idxControlState;
    mpc.gen(:,[ACTIVE PEAK]) = 0;
    mpc.genDI = mpc.gen(mpc.gen(:,DIS)==1,:);
    mpc.genND = mpc.gen(mpc.gen(:,DIS)==0,:);
    
    % The function is called before the CFS begins, because the CFS are 
    % based on the progression of branch overloads. If generators fail in 
    % the process, that will be as a result of high frequency instability in 
    % the island.

    %% Run CFS
    % Run the CFS until there are no overloads in the system. In addition,
    % run the CFS accounting for failed generators or there are derated
    % generators. 
    % NOTE: The iteration will be performed until there are no overloaded 
    % branches in the system.
    while ~isempty(idxOverload) || ~isempty(contGenListSn) || ~isempty(contGenListDerSn)
        % Set the list of failed generators and generators in derated state to empty set
        contGenListSn    = [];
        contGenListDerSn = [];
        
        % Increase cascading stage counter
        stageCount = stageCount + 1;
        if ~isempty(oltcDiag),  oltcMovesStageStart = mpc.branch(:, MPTool.brch.OLTC_TAP_MOVES);  end
                        
        % Record stages
        outageStage{stageCount} = idxOverload; % record all stages for all initial sets of contingencies (nC)

        % Count the overloaded lines
        if stageCount == 2
            % Account for the current overload
            freqLine(idxOverload) = 1;
        end
        
        % Clear near zero generation and demand
        mpc.gen(abs(mpc.gen(:,PG))<0.001,PG) = 0;
        mpc.gen(abs(mpc.gen(:,QG))<0.001,QG) = 0;
        mpc.bus(abs(mpc.bus(:,PD))<0.001,PD) = 0;
        mpc.bus(abs(mpc.bus(:,QD))<0.001,QD) = 0;

        % Set the branch status of overloaded/disconnected branches to 0
        mpc.branch(idxOverload, BR_STATUS) = 0;

        % Check for islands
        island = extractIslands(mpc); % get the information for each (newly formed) island
        % Get the isolated buses (single bus islands)
        [~,isolaAll] = find_islands(mpc);
        % Get only single bus islands that are not previously evaluated
        isolated = setdiff(isolaAll, isolPriv);
        % Keep a copy for the next stage
        isolPriv = isolaAll;

        % Set in single cell array the regular islands and the isolated buses
        islands = [island num2cell(isolated)];
        % Keep parent records immutable while rebuilding this stage's cache.
        % Island ordering can change after a split, including stable islands.
        previousStage = recIsl;
        recIsl = struct('islands',{{}},'state',[],'zones',{{}},'bus',{{}});

        %% For each single island generated after initial contingency
        for  ni = 1 : size(islands,2)
            % Load information for the current island
            mpcIsland = islands{1,ni};
            if isstruct(mpcIsland)
                demandBusRows = ismember(mpc.bus(:,BUS_I),mpcIsland.bus(:,BUS_I));
            else
                demandBusRows = mpcIsland;
            end
            demandLoadBefore = mpc.bus(:,PD);
            observedControl = size(demandState.records,1);
            
            % Identify/mark islands that have been evaluated
            if isstruct(mpcIsland) % Regular island
                % Check if island already exists and if it's stable
                % This routine will ensure that an already assessed island 
                % with a stable frequency and no overload is not assessed again
                runIsl = 0; % assumed unstable
                if ~isempty(previousStage.islands)
                    for i = 1 : length(previousStage.islands)
                        if isequal(mpcIsland.bus(:,BUS_I), previousStage.islands{i}.bus(:,BUS_I)) && previousStage.state(i) == 1
                            runIsl = 1; % island previously assessed and in a stable state
                            break;
                        end
                    end
                end
                
                % If island that had not been previously evaluated
                if runIsl == 0 % If not assessed or not stable
                    indexGlobal = findIndex(mpc,mpcIsland); %calculate the branch index
                              
                    if ~isempty(mpcIsland.gen) && sum(mpcIsland.gen(:,GEN_STATUS)) ~= 0 && sum(mpcIsland.bus(:,PD)) ~= 0
                        % The first part denotes islands with generators,  
                        % the second part denotes islands with online generators,
                        % the third part denotes buses with loads.
                        
                        %% Parent island identification
                        if stageCount > 1 % The first stage will use the starting zonesInitial and mpcBus values
                            % Find the parent island
                            if fcMethod > 1
                                match_bus = 0; % Number of matching buses
                                match_idx = 0; % Index of the best match
                                for i = 1:length(previousStage.bus)
                                    % Find matching buses
                                    match_temp = ismember(mpcIsland.bus(:,BUS_I), previousStage.bus{i}.busPF(:,BUS_I));
                                    if sum(match_temp) > match_bus % If a better match is found
                                        match_bus = sum(match_temp);
                                        match_idx = i;
                                    end
                                end
                                % Update the initial power and tie line values
                                % from the parent island
                                zonesInitial = previousStage.zones{match_idx};
                                mpcBus = previousStage.bus{match_idx};
                            end
                        end
                        
                        %% Select a slack bus if no slack bus is available
                        % In case the slack generator is disconnected, a
                        % new slack bus is chosen
                        [ mpcIsland ] = refBus( mpcIsland, GEN_STATUS, PG, PMAX, GEN_BUS, BUS_TYPE, BUS_I );

                        %% Fix slack bus output and unrealistic reactive power flows
                        % This check is important because in some cases when
                        % islands are formed, the PF results in unrealistic
                        % values for the slack bus. Furthermore, extremely high 
                        % reactive power flows can cause unrealistic active power 
                        % losses. Therefore, here we perform a corrections, after
                        % which the UFLS and AFC are executed.                      
                        [ mpcIsland, cancLosses ] = fixSlack( mpcIsland, PG, PD, PF, PT, PMAX, GEN_BUS, BUS_TYPE, BUS_I, DIS );

                        % In case of high loses, and/or violations in the slack
                        % bus limits, the power losses are ignored, and the slack 
                        % generator output is returned within the limits.
                        % NOTE! Events when the execution of this step is
                        % needed are very rear. Further investigation is encouraged!

                        %% Control Parameters: Frequency and speed droop
                        
                        % Identifying if the island is an independent island or
                        % interconnected with the synchronous area:
                        % If the power frequency characteristic of the synchronous area is considered   
                        if S_area ~= 0 && (size(islands,2)==1 || ...
                                size(mpcIsland.bus,1)>=0.95*size(mpc.bus,1))
                            % External support is not capped by local generators.
                            FC = (D_coeff/100)*sum(mpcIsland.bus(:,PD))+S_area;
                        else
                            FC = frequencyCharacteristic(mpcIsland,f0,D_coeff);
                        end

                        %% Frequency control, Voltage control, and Blackout conditions
                        blackout = 0; % initial blackout state
                        
                        if blackout == 0 % if system is not in blackout
                            %% Automatic frequency control          
                            demandBefore = mpcIsland;
                            [ mpcIsland, dns, rvrTotal, blackout, observation ] = frequencyControlAC( mpcIsland, mpcBus, cancLosses, dns,...
                                rvrTotal, reservIn, zonesInitial, fcMethod, ocMethod, pfSolver, opfSolver, hidFail, hidProb, zoneCoeff, branTripType, FC, BUS_I,...
                                GEN_BUS, PD, QD, PG, QG, PMAX, PMIN, GEN_STATUS, R1_POS, R1_NEG, R2_POS, R2_NEG, RUP, RDO, ZONE,  PF, PT, RATE, DIS, BR_STATUS );
                            if recordDemand
                                demandState = recordReserveDemand(demandState,demandBefore, ...
                                    mpcIsland,observation,stageCount,blackout);
                            end


                            %% Voltage stability
                            if blackout == 0 % If system is not in blackout
                                %% Check system stability - convergence issues
                                % Run AC PF
                                AC_results = MPTool.runPF(mpcIsland, mpoption(pfSolver, 'VERBOSE', 0, 'OUT_ALL',0));

                                % Check for convergence and apply AC PF convergence corrections measures if needed
                                if ~AC_results.success
                                    [ mpcIsland, AC_results ] = corrACPF( ...
                                        mpcIsland, AC_results, corrMethod, failAC, pfSolver, opfSolver, hr, contBranchListSn, dispCN, PD, QD, PG, QG, PMAX, PMIN );
                                end

                                %% Emergency Automation: Activate UVLS - Under Voltage Load Shedding
                                loadPD_initial = mpcIsland.bus(:,PD);
                                loadQD_initial = mpcIsland.bus(:,QD);
                                if AC_results.success == 1
                                    % Record voltage violations - under voltage
                                    busVolDown = AC_results.bus(:,VM) < AC_results.bus(:,VMIN); % find the buses with under voltage in the island
                                    busDownIdx = mpcIsland.bus(busVolDown,BUS_I);               % find the buses indices
                                    busDown    = ismember(mpc.bus(:,BUS_I),busDownIdx);         % find their location in the mpc structure
                                    underVolt  = underVolt + busDown;                           % add to the previous violations
                                    
                                    % Record voltage violations - over voltage
                                    busVolUp = AC_results.bus(:,VM) > AC_results.bus(:,VMAX);   % find the buses with over voltage in the island
                                    busUpIdx = mpcIsland.bus(busVolUp,BUS_I);                   % find the buses indices
                                    busUp    = ismember(mpc.bus(:,BUS_I),busUpIdx);             % find their location in the mpc structure
                                    overVolt = overVolt + busUp;                                % add to the previous violations
                                    
                                    % Perform UVLS
                                    for j = 1 : 4 % shed 25%-100% of load at each bus with voltage violation
                                        % Recalculate if buses with voltage deviation still exist
                                        busVolDown = AC_results.bus(:,VM) < AC_results.bus(:,VMIN) & mpcIsland.bus(:,PD) > 0;
                                        
                                        % Perform load shedding at buses with under-voltage 
                                        if any(busVolDown)
                                            mpcIsland.bus(busVolDown,PD) = mpcIsland.bus(busVolDown,PD)-0.25*loadPD_initial(busVolDown);
                                            mpcIsland.bus(busVolDown,QD) = mpcIsland.bus(busVolDown,QD)-0.25*loadQD_initial(busVolDown);
                                        end
                                        
                                        % Recalculate the PF if load shedding is performed
                                        if any(busVolDown), AC_results = MPTool.runPF(mpcIsland, mpoption(pfSolver, 'VERBOSE', 0, 'OUT_ALL',0));  else,  break; end 
                                    end
                                    
                                    % Check AC convergence and take measures
                                    if AC_results.success
                                        mpcIsland = AC_results; % update data structure
                                    else                                    
                                        % Apply AC PF convergence corrections measures
                                        [ mpcIsland, AC_results ] = corrACPF( ...
                                            mpcIsland, AC_results, corrMethod, failAC, pfSolver, opfSolver, hr, contBranchListSn, dispCN, PD, QD, PG, QG, PMAX, PMIN );
                                    end
                                    
                                    % Print voltage instability report
                                    if ~AC_results.success && dispCN
                                        disp(['VOLTAGE INSTABILITY at hour: ',num2str(hr), ', simulation: ' num2str(sn) ', outages: ', num2str(contBranchListSn')]);
                                    end
                                end

                            else % If system is in blackout, i.e. no demand
                                mpcIsland.gen(:,PG:QG) = 0;
                                mpcIsland.branch(:,branchFlowCols) = 0; % the power flow in the island lines is zero
                            end

                        else % If system is in blackout, i.e. no demand
                            mpcIsland.gen(:,PG:QG) = 0;
                            mpcIsland.branch(:,branchFlowCols) = 0; % the power flow in the island lines is zero
                        end

                    else % If island is empty, i.e. no generators
                        mpcIsland.bus(:,PD) = 0; % active power
                        mpcIsland.bus(:,QD) = 0; % reactive power
                        mpcIsland.branch(:,branchFlowCols) = 0; % the power flow in the island lines is zero

                    end
                    
                    %% Update in the original system
                    % Update generators
                    mpc.gen(ismember(mpc.gen(:,GEN_BUS),mpcIsland.gen(:,GEN_BUS)),:) = mpcIsland.gen;

                    % Update buses
                    mpc.bus(ismember(mpc.bus(:,BUS_I),mpcIsland.bus(:,BUS_I)),PD)   = mpcIsland.bus(:,PD);
                    mpc.bus(ismember(mpc.bus(:,BUS_I),mpcIsland.bus(:,BUS_I)),QD)   = mpcIsland.bus(:,QD);
                    mpc.bus(ismember(mpc.bus(:,BUS_I),mpcIsland.bus(:,BUS_I)),ZONE) = mpcIsland.bus(:,ZONE);
                    
                    % Update branch power flows and OLTC tap positions
                    for m = 1:size(mpcIsland.branch,1)
                        mpc.branch(indexGlobal(m),branchUpdateCols) = mpcIsland.branch(m,branchUpdateCols);
                    end

                    % Store detailed OLTC tap-move events if they exist.
                    % These temporary logs are removed before the island is
                    % cached to avoid unnecessary memory use.
                    if isfield(mpcIsland, 'oltcEventLog')
                        if ~isempty(oltcDiag)
                            oltcDiag = OLTCDiagnostics.recordEvents(oltcDiag, hr, sn, stageCount, mpcIsland.oltcEventLog, indexGlobal);
                        end
                        mpcIsland = rmfield(mpcIsland, 'oltcEventLog');
                    end

                    % Store detailed OLTC blocked-attempt events if they
                    % exist. These are tap-raise requests withheld by the
                    % HV-side undervoltage blocking rule.
                    if isfield(mpcIsland, 'oltcBlockedLog')
                        if ~isempty(oltcDiag)
                            oltcDiag = OLTCDiagnostics.recordBlockedEvents(oltcDiag, hr, sn, stageCount, mpcIsland.oltcBlockedLog, indexGlobal);
                        end
                        mpcIsland = rmfield(mpcIsland, 'oltcBlockedLog');
                    end
                    
                end
                % Retain stable islands too, at their current stage index.
                recIsl.islands{ni} = mpcIsland;

            else % Single bus island
                %% Check and stabilize single bus islands
                % If no generator connected to isolated bus, island will
                % collapse -> set load to 0
                if isempty(find(mpc.gen(:,GEN_BUS)==mpc.bus(mpcIsland, BUS_I), 1))
                    mpc.bus(mpcIsland,[PD,QD]) = 0;
                % If net generation is negative, island will collapse 
                % -> set load to 0
                elseif sum(mpc.gen(mpc.gen(:,GEN_BUS)==mpc.bus(mpcIsland, BUS_I),PG)) < 0
                    mpc.bus(mpcIsland,[PD,QD]) = 0;
                % If generation is lower than load, island might remain
                % stable (not a conservative assumption!)
                % -> set load equal to current generation at bus
                elseif sum(mpc.gen(mpc.gen(:,GEN_BUS)==mpc.bus(mpcIsland, BUS_I),PG)) < mpc.bus(mpcIsland,PD)
                    mpc.bus(mpcIsland,PD) = sum(mpc.gen(mpc.gen(:,GEN_BUS)==mpc.bus(mpcIsland, BUS_I),PG));
                end
            end       
            if recordDemand && size(demandState.records,1)==observedControl
                removed = max(demandLoadBefore-mpc.bus(:,PD),0);
                if isstruct(mpcIsland) && ~isempty(mpcIsland.gen) && ...
                        all(mpcIsland.gen(:,GEN_STATUS)==0) && any(removed(demandBusRows))
                    % All units failed: zero delivered response must not
                    % imply zero requirement. Source-free disconnected load
                    % remains outside this balancing estimate.
                    before = mpcIsland;
                    before.bus(:,PD) = demandLoadBefore(demandBusRows);
                    obs = reserveObservation(before,0,sum(before.bus(:,PD)));
                    demandState = recordReserveDemand(demandState,before,mpcIsland,obs,stageCount,1);
                    removed(demandBusRows) = 0;
                end
                demandState.uncontrolled = demandState.uncontrolled + removed;
                if any(removed)
                    demandState.current(demandBusRows,:) = 0;
                end
            end
        end
        
        %% Calculate the new distribution of power between the zones
        for i = 1 : length(recIsl.islands)
            % Temporary structure storing the observed island
            mpcIslandTemp = recIsl.islands{1,i};
            if isstruct(mpcIslandTemp)
                % Find zones, power exports/imports and tie lines
                [~, zonesInitial, mpcBus, ~, ~] = identifyZones ( mpcIslandTemp, fcMethod, zoneCoeff, 1, PG, PD, PF, PT, ZONE, BR_STATUS, BUS_I );
                % Store the values
                recIsl.zones{i} = zonesInitial;
                recIsl.bus{i}   = mpcBus;
            end
        end
        
        %% Update the output of the dispatchable and non-dispatchable units
        mpc.genDI = mpc.gen(mpc.gen(:,DIS)==1,:);
        mpc.genND(:,PG:QG) = mpc.gen(mpc.gen(:,DIS)==0,PG:QG);

        % Set the power flow of overloaded/disconnected lines to zero
        mpc.branch(idxOverload, branchFlowCols) = 0;

        %% Check for overloaded lines/transformers in the mpc
        idxOverload = overloadCheckAC( mpc, branTripType, branFailMethod, hidFail, hidProb, RATE );

        % Reuse an island only if no selected trip changes its topology.
        for i = 1:length(recIsl.islands)
            recIsl.state(i) = ~any(ismember(mpc.branch(idxOverload,MPTool.brch.F_BUS), ...
                recIsl.islands{i}.bus(:,BUS_I)));
        end

        %% Calculate and store the DNS of the current cascading stage
        % Calculate the DNS at each bus at each stage at the current set of contingencies "sn"
        dnsBusSt = mpcInitial.bus(:,PD) - mpc.bus(:,PD); 
        dnsBusSt(dnsBusSt<0) = 0; %remove the imports, i.e. change in the imports
        
        % Record the DNS at each bus, at all stages, for all initial sets of contingencies (nC)        
        dnsBusStage{stageCount} = dnsBusSt + opfLSactive;
        demandState.peak = max(demandState.peak,sum(demandState.current,1));

        % Record OLTC tap movements observed during this cascade stage.
        if ~isempty(oltcDiag)
            oltcStageMoves = mpc.branch(:, MPTool.brch.OLTC_TAP_MOVES) - oltcMovesStageStart;
            oltcDiag = OLTCDiagnostics.recordStage(oltcDiag, stageCount, oltcStageMoves);
        end
        
    end
    
    % An intact event can skip the cascade loop, but its initial dispatch
    % shedding still belongs in the stage record as well as the final DNS.
    if stageCount == 0 && any(opfLSactive>0)
        dnsBusStage{1} = opfLSactive;
    end

    reserveDemand = struct('available',logical(recordDemand),'peakMW',demandState.peak, ...
        'records',demandState.records,'uncontrolledLoadMW',sum(demandState.uncontrolled));
    if ~recordDemand, reserveDemand.peakMW(:) = NaN; end

    %% Return the original distribution of control zones
    mpc.bus(:,ZONE) = zonesOriginal;
    
    %% Find the tie line trips after "sn" set of contingencies have been cleared
    [~, ~, mpcBusFinal, ~, ~] = identifyZones( mpc, 3, 0, 1, PG, PD, PF, PT, ZONE, BR_STATUS, BUS_I );
    tieLinesFinal = mpcBusFinal.tieLines;
    % Isolate only the tie lines
    tieLinesFinal   = tieLinesFinal(tieLinesFinal(:,1) > 0,:);
    % Store the number of observed tie line overloads
    tieTrip = sum(tieLinesFinal(:,BR_STATUS) == 0);
    
    %% Find the conditional value at risk
    % Find the power flow of the branches
    branchTemp = mpc.branch;
    branchTemp(:,PF) = max(branchTemp(:,PF),branchTemp(:,PT));
    % Set tripped branches to maximum allowed load
    branchTemp(branchTemp(:, BR_STATUS) == 0, PF) = branchTemp(branchTemp(:, BR_STATUS) == 0, RATE);
    % Normalize the loading
    branchTemp(:,PF) = branchTemp(:,PF) ./ branchTemp(:,RATE);
    
    %% Find the tripped lines adjacent to tie lines
    % Find all adjacent lines combinations
    adjLines1 = branchTemp(ismember(branchTemp(:,1), tieLinesFinal(:,1)), [1,2,BR_STATUS]);
    adjLines2 = branchTemp(ismember(branchTemp(:,2), tieLinesFinal(:,2)), [1,2,BR_STATUS]);
    adjLines3 = branchTemp(ismember(branchTemp(:,1), tieLinesFinal(:,2)), [1,2,BR_STATUS]);
    adjLines4 = branchTemp(ismember(branchTemp(:,2), tieLinesFinal(:,1)), [1,2,BR_STATUS]);
    % Remove tie lines
    adjLines1 = adjLines1(ismember(adjLines1(:,2),tieLinesFinal(:,2)) ~= 1,:);
    adjLines2 = adjLines2(ismember(adjLines2(:,1),tieLinesFinal(:,1)) ~= 1,:);
    adjLines3 = adjLines3(ismember(adjLines3(:,2),tieLinesFinal(:,1)) ~= 1,:);
    adjLines4 = adjLines4(ismember(adjLines4(:,1),tieLinesFinal(:,2)) ~= 1,:);
    % Merge, sort and remove duplicates
    adjLines = cat(1, adjLines1, adjLines2, adjLines3, adjLines4);
    adjLines  = sortrows(adjLines);
    adjLines = unique(adjLines, 'rows');
    % Find number of tripped adjacent lines
    adjTrip = sum(adjLines(:,end) == 0);

    %% Calculate the DNS at each bus for the "sn" set of initial contingencies
    dnsBusSn = mpcInitial.bus(:,PD) - mpc.bus(:,PD); 
    dnsBusSn(dnsBusSn<0) = 0; %remove the imports, i.e. change in the imports
    dnsBusSn(dnsBusSn<1e-4) = 0; % remove very small values
    
    % Select the consequence only after all physical controls/trips finish.
    [dnsBusSn,dnsBusStage] = selectDNS(dnsBusSn,dnsBusStage,mpcInitial,cp,contBranchListSn);

    %% The tripped lines in the current iteration
    numLT(mpc.branch(:,BR_STATUS)==0) = 1;
    
    %% Account for the dns from current initial contingencies
    dnsLine(contBranchListSn) = sum(dnsBusSn);
            
    %% The reserves utilization for the current set of contingencies "sn"
    rvrUsed = (mpcInitial.genDI(:,R1_POS:R3_NEG) - mpc.genDI(:,R1_POS:R3_NEG))-genResCorr(1:size(mpcInitial.genDI,1),:);
    if reservIn == 1
        [~,PEAK] = idxControlState;
        rvrUsed(:,1:4) = mpc.genDI(:,PEAK);
    end
    rvrUsed(rvrUsed<0) = 0; % remove negative values
    % NOTE! The reason for negative value is the re-evaluation of the negative
    % reserves when the positive are used, i.e. the negative reserves
    % established at the beginning are replaced with the current power output. 
    % This occurs only when no reserve procurement is used.

    %% Store final OLTC tap-position changes for diagnostics
    oltcDiag = OLTCDiagnostics.finalizeRun(oltcDiag, mpcInitial, mpc);
end
