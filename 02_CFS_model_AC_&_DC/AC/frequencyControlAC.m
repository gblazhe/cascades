function [ mpcIsland, dns, rvrTotal, blackout, observation ] = frequencyControlAC(  mpcIsland, mpcBusInitial, cancLosses, dns,...
    rvrTotal, reservIn, zonesInitial, fcMethod, ocMethod, pfSolver, opfSolver, hidFail, hidProb, zoneCoeff, branTripType, FC, BUS_I, ...
    GEN_BUS, PD, QD, PG, QG, PMAX, PMIN, GEN_STATUS, R1_POS, R1_NEG, R2_POS, R2_NEG, RUP, RDO, ZONE, PF, PT, RATE, DIS, BR_STATUS )
% frequencyControlAC performs under-frequency load shedding (UFLS),
% frequency control and corrects line overloads caused by it.
%==========================================================================
% This function serves as a data preparation tool which then performs the 
% UFLS, frequency control (FC) and overload correction with the existing  
% functions performUFLS.m, frequencyControl.m and overloadCorrection.m,
% respectively. The data is modified based on the operating mode - coordinated
% or individual. In coordinated mode, reserves are shared between control
% zones. Frequency is estimated separately for each AC-connected area.
% In individual mode, every control zone is regulated individually and reserves
% are not shared. The following algorithms are used to prepare the data: 
%==========================================================================
% Individual operation:
% The power deviation of every control zone that exists in the observed
% island is calculated before and after a disturbance. The deviation before
% a disturbance is considered normal as it represents the power exports and
% imports which occur between the control zones. The difference in the
% deviation before and after a disturbance will be corrected by FC.
%==========================================================================
% Control zone splitting: 
% Large control zones can split into two or more parts, some of them still
% connected to other control zones. Therefore, after a zone split occurs,
% the agreed power export and import between the remaining connected zones
% over the remaining tie lines must be honored. This power flow will be
% considered "normal" and will not be corrected by FC.
%==========================================================================
% Power export correction: 
% Control zones which export power might face with sudden demand spikes
% which exceed the available reserves (primary + secondary + tertiary). In
% this case, the difference between the available reserves and the demand
% will be passed onto the importing zones to correct, proportionally to the
% power import.
%==========================================================================

% Inputs:
% mpcIsland         the mpc data structure of the current island 
% mpcBusInitial     the initial (before disturbance) buses and tie lines in the island
% cancLosses        the losses cancellation type  
% dns               the dns (initial value)
% rvrTotal          the amount of reserves used/shifted (initial value)
% reservIn          the reserve type - which sets the control strategy
% zonesInitial      the initial control zones and power exports/imports
% fcMethod          the frequency control method
% ocMethod          the overload correction method
% pfSolver          the AC PF solver settings
% opfSolver         the AC OPF solver settings
% hidFail           the hidden failure method
% hidProb           the probability of hidden failures
% zoneCoeff         the zone merger coefficient
% FC                the synchronous area frequency characteristic

% Outputs:          
% mpcIsland         the updated mpc data structure of the current island
% dnsTemp           the dns after system redispatch
% rvrTotalTemp      the amount of reserves used/shifted after the redispatch
% blackout          the state of the system, whether it is in a blackout

%% History of changes/modifications/upgrades
% When              % Who                     % What
% 01.05.2021        A. Stankovski             Created
% 13.11.2025        B. Gjorgiev               Update: the same UFLS function adapted for both AC and DC
% 22.10.2026        B. Gjorgiev               Corrected the shortfall sign for corrective OPF (assisted by Codex, Astra 6.0)
% 22.10.2026        B. Gjorgiev               Corrected assistance, reserve depletion and exchange tolerance (assisted by Codex, Astra 6.0)
% 06.11.2026        B. Gjorgiev          Added observational balancing records (assisted by Codex, Astra 6.0)
% 14.11.2026        B.Gjorgiev          Restored opposing zonal imbalances and confined local blackouts (assisted by Codex, Astra 6.0)
% 15.11.2026        B. Gjorgiev          Corrected zonal identities, split schedules and corrective-action totals (assisted by Codex, Astra 6.0)
% 16.11.2026        B. Gjorgiev          Preserved fragment schedules and propagated exchange reductions (assisted by Codex, Astra 6.0)
% 16.11.2026        B.Gjorgiev          Shared AC-area frequency across protection and reserve decisions (assisted by Codex, Astra 6.0)
% 17.11.2026        B.Gjorgiev          Reassigned the reference bus after control shuts down its generator (assisted by Codex, Astra 6.0)
% 18.11.2026        B.Gjorgiev          Corrected both control directions around the provisional dispatch (assisted by Codex, Astra 6.0)

    %% Set branch column groups
    [~,~,~,~,~,BUS_TYPE] = idx_bus;
    branchFlowCols = MPTool.brch.PF:MPTool.brch.QT;

    %% Storing the initial values of the outputs
    % Later used in the correction of overloads
    mpcIsland.gen = updateReserveState(mpcIsland.gen);
    mpcIsland.genDI = updateReserveState(mpcIsland.genDI);
    mpcIsland.genND = updateReserveState(mpcIsland.genND);
    mpcIslandTemp = mpcIsland;
    dnsTemp = dns;
    rvrTotalTemp = rvrTotal;
       
    %% Keep copies of bus conditions
    % (for active/reactive power ratio calculations)
    aLoadIsland = mpcIsland.bus(:,PD); % active load
    qLoadIsland = mpcIsland.bus(:,QD); % reactive load
    
    %% Calculating the original line overloads
    if ocMethod > 1 % If overloads are corrected
        % AC PF
        AC_results = MPTool.runPF(mpcIsland, mpoption(pfSolver, 'VERBOSE', 0, 'OUT_ALL',0)); 
        % Check for convergence
        if AC_results.success == 1 
            % Identify overloads
            overloadInitial = overloadCheckAC( AC_results, branTripType, 1, hidFail, hidProb, RATE );
        else
            % AC PF fails to converge, overloads of no interest
            overloadInitial = [];
        end
    end
    
    % Original state, the system is not in blackout
    blackout  = 0;        
    %============================================================================%
    %% Method 1: Coordinated approach, reserves shared between all control zones 
    %============================================================================%
    if fcMethod == 1    
        %% Emergency Automation: Activate UFLS - Under Frequency Load Shedding       
        % No individual zones exist, therefore:
        zoneCurrent = 0;
        ocZones     = zeros(1,2);
        pRatio      = 1;
        PdeltaInit  = 0;
        observation = reserveObservation(mpcIsland,0, ...
            sum(mpcIsland.bus(:,PD)) + calLoss(mpcIsland, PD, PF, PT, cancLosses, 1) - sum(mpcIsland.gen(:,PG)));
        
        % The UFLS info is user defined information. However, if this info 
        % is not available, the model uses as default the values taken from 
        % SwissGrid (©Swissgrid TC 2013 – V Dezember 2013).
        % Note! The used percentage of the total load to be shed can vary, 
        % depending on the selected amount as given in the cited document.
        [ mpcIsland, blackout, frequency ] = performUFLS( mpcIsland, zoneCurrent, FC, pRatio, blackout, ...
                     PG, QG, PD, DIS, ZONE, aLoadIsland, qLoadIsland, QD, PF, PT, cancLosses );
                
        % Corrective redispatch must retain protection already applied.
        mpcIslandTemp = mpcIsland;

        %% Frequency Control
        if blackout == 0 %if system is not in blackout
            % Identifying the transmission losses and power/frequency deviation
            aLosses = calLoss( mpcIsland, PD, PF, PT, cancLosses);        
            delta_p = sum(mpcIsland.bus(:,PD)) + aLosses - sum(mpcIsland.gen(:,PG));
            if isstruct(FC)
                FC = frequencyCharacteristic(mpcIsland,FC.f0,FC.dampingPct);
            end
            delta_f = frequency(:,2);
            % Restore load/generation balance for this island
            % Activate frequency control if the frequency
            % deviation is larger than 10mHz (a 10mHz tolerance exists )
            if any(abs(delta_f) > 0.01)
               
                [ mpcIsland, dns, rvrTotal, blackout ] = frequencyControl( ...
                    mpcIsland, PdeltaInit, aLosses, dns, rvrTotal, reservIn, FC, PD, PG, ...
                    PMAX, PMIN, R1_POS, R1_NEG, R2_POS, R2_NEG, RUP, RDO, frequency);
                
                % Update the reactive power
                aLoadRatio = ones(size(aLoadIsland));
                loaded = aLoadIsland ~= 0;
                aLoadRatio(loaded) = mpcIsland.bus(loaded,PD)./aLoadIsland(loaded);
                mpcIsland.bus(:,QD) = qLoadIsland .* aLoadRatio;
        
                % Update the gen structure for the island
                if isempty(mpcIsland.genND) == 1       % if no non-dispatchable units in the island
                    % Gen equal to dispatchable
                    mpcIsland.gen = mpcIsland.genDI;   
                elseif isempty(mpcIsland.genDI) == 1   % if no dispatchable units in the island
                    % Gen equal to non-dispatchable
                    mpcIsland.gen = mpcIsland.genND;   
                else
                    % Combine both to create the gen matrix
                    mpcIsland.gen = [mpcIsland.genDI; mpcIsland.genND];
                end
                % Minimum-output control may have stopped the reference unit.
                mpcIsland = refBus(mpcIsland,GEN_STATUS,PG,PMAX,GEN_BUS,BUS_TYPE,BUS_I);
                
                %% Checking the existence of overloaded lines
                if ocMethod > 1 % If overloads are of interest
                    % AC PF
                    AC_results = MPTool.runPF(mpcIsland, mpoption(pfSolver, 'VERBOSE', 0, 'OUT_ALL',0));
                    % Check for convergence
                    if AC_results.success == 1
                        % Identify overloads
                        overloadTemp = overloadCheckAC( AC_results, branTripType, 1, hidFail, hidProb, RATE );
                    else
                        % AC PF fails to converge, overloads of no interest
                        overloadTemp = [];
                    end
                    
                    if ~isempty(overloadTemp)   % If overloads exist   
                        if ocMethod == 2 % Only overloads caused by FC of interest
                            % Finding if newly overloaded lines exist
                            overloadsDiff = ~ismember(overloadTemp, overloadInitial);
                        elseif ocMethod ==3 % All overloads are of interest
                            overloadsDiff = 1; % Overloads exist
                        end
                        % If overloads exist, they should be corrected
                        if sum(overloadsDiff) > 0           
                            ocZones(1,2) = 1;         
                        else                            
                            ocZones(1,2) = 0; % No line overloads      
                        end               
                    else                  
                        ocZones(1,2) = 0; % No line overloads
                   end
                end
            end
        else % If system is in blackout, i.e. no demand
        	mpcIsland.gen(:,PG:QG) = 0;
            mpcIsland.branch(:,branchFlowCols) = 0; % the power flow in the island lines is zero
        end
    %===========================================================================% 
    %% Method 2: Individual approach, every zone regulates delta_f autonomously
    %===========================================================================%
    else
        % Identifying the control zones, merging smaller zones connected to
        % larger ones and finding the buses belonging to the new island
        [ mpcIsland, zones ] = identifyZones( mpcIsland, fcMethod, zoneCoeff, 1, PG, PD, PF, PT, ZONE, BR_STATUS, BUS_I );
        % Initializing the variable which is used for storing zones causing overloads
        ocZones = zeros(size(zones,1), 2);
        ocZones(:,1) = zones(:,1);

        % Inherit schedules by bus/branch identity, not transient zone labels.
        [scheduledImports,combZones] = scheduledZoneExchange(mpcIsland,zones, ...
            mpcBusInitial,zoneCoeff,RATE);
        zonesInitial = [zones(:,1) scheduledImports zones(:,3)];
        % Calculate the real power difference that should be regulated
        zones(:,2) = zones(:,2)- zonesInitial(ismember(zonesInitial(:,1),zones(:,1)),2);
        observation = reserveObservation(mpcIsland,zones(:,1),zones(:,2));
        
        %% Emergency Automation: Activate UFLS - Under Frequency Load Shedding
        if ~isempty(zones)
            % Assess all zones against their common AC-area frequency before
            % applying the combined action. Zonal restoration follows below.
            [mpcIsland,blackout,frequency] = performUFLS(mpcIsland,0,FC,1,blackout, ...
                PG,QG,PD,DIS,ZONE,aLoadIsland,qLoadIsland,QD,PF,PT,cancLosses);
            % Corrective redispatch must retain protection already applied.
            mpcIslandTemp = mpcIsland;
            %% Power export correction           
            if blackout == 0 % if system is not in blackout
                % If an exporting zone has demand increase which is larger than the reserves, that
                % difference will be passed onto the importing zones!
                % Identify the control zones and their current power deviation
                % following UFLS.
                [~, zones, ~, mpcZone, zoneLosses] = identifyZones( mpcIsland, fcMethod, zoneCoeff, 1, PG, PD, PF, PT, ZONE, BR_STATUS, BUS_I );   
                % New variable to store the initial power deviation values
                pInit = zonesInitial(ismember(zonesInitial(:,1),zones(:,1)),2);
                observationInitialImports = pInit;
                [pInit,diffRec] = balanceZoneExchanges(zones,mpcZone,pInit, ...
                    combZones,reservIn,FC,frequency);
                %% Assisting unbalanced zones - Hybrid operating regime
                % If a disbalanced zone does not have enough reserves to provide for 
                % the increased demand, the connected control zones can assist with 
                % their own reserves. This is performed having in mind the transmission
                % constraints, therefore the shared power cannot exceed the limit of 
                % the most overloaded tie line connecting the zones.
                if fcMethod == 3 
                    diffRec(:,2) = diffRec(:,2) + pInit - zones(:,2); % Find the difference between reserves and demand
                    % Identify in which zones reserves are lower than demand
                    for i = 1 : size(diffRec(:,1),1)
                        % Only consider values lower than -0.1 MW to avoid going over small values
                        % in island containing multiple zones
                        if diffRec(i,2) < -0.1 && size(diffRec(:,1),1) > 1
                            % Find connected zones which can potentially assist the disbalanced zone
                            assistZones = cat(1, combZones(ismember(combZones(:,1), diffRec(i,1)),[2,5]), ...
                                combZones(ismember(combZones(:,2), diffRec(i,1)),[1,5]));
                            % Sort them in ascending order to match the order in zones
                            assistZones = sortrows(assistZones);
                            % Find the index of these zones
                            assist_idx = ismember(diffRec(:,1), assistZones(:,1));
                            % Assign the maximum amount of reserves to share per zone (recommended 20-30%)
                            assistMax = diffRec(assist_idx,2) * 1.0;
                            % Check if the available transmission capacity exceeds the maximum reserves to share
                            assistZones(:,2) = max(min(assistZones(:,2),assistMax),0);
                            if sum(assistZones(:,2)) == 0
                                continue
                            end
                            % Find the ratio how to distribute the extra demand
                            assistRatio = assistZones(:,2)/sum(assistZones(:,2));
                            % Check if the extra demand is larger than the available limits of the zones
                            if abs(diffRec(i,2)) > sum(assistZones(:,2))
                                assistVal = sum(assistZones(:,2));
                            else
                                assistVal = abs(diffRec(i,2));
                            end
                            % Spread out the extra demand between the connected zones
                            assistVal = assistVal * assistRatio;
                            % Update the demand in the disbalanced zone
                            pInit(i) = pInit(i) + sum(assistVal);
                            % Update the demand in the assisting zones
                            pInit(assist_idx) = pInit(assist_idx) - assistVal;
                            % Update the available reserves in all zones
                            diffRec(i,2) = diffRec(i,2) + sum(assistVal);
                            diffRec(assist_idx,2) = diffRec(assist_idx,2) - assistVal;
                        end
                    end
                end

                %% Frequency control
                % Real power deviation to correct
                observation.transfer = pInit - observationInitialImports;
                zones(:,2) = zones(:,2) - pInit;
                % Check every individual zone
                for cz = 1:size(zones(:,1),1)
                    if abs(zones(cz,2)) > 0.01         % Avoid checking very small values
                        mpcIslandZone = mpcZone{cz,1}; % Isolated control zone
                        PdeltaInit = pInit(cz);        % Initial (normal) power deviation
                        % Total zone transmission losses
                        aLosses = zoneLosses (zoneLosses(:,1) == zones(cz,1),2);

                        % Restore the zone's imbalance even when opposite
                        % deviations cancel at synchronous-area level.

                        dnsBeforeZone = dns;
                        rvrBeforeZone = rvrTotal;
                        [ mpcIslandZone, dns, rvrTotal, ~ ] = frequencyControl( ...
                            mpcIslandZone, PdeltaInit, aLosses, dns, rvrTotal, reservIn, FC, PD, PG, ...
                            PMAX, PMIN, R1_POS, R1_NEG, R2_POS, R2_NEG, RUP, RDO, frequency);

                        % Update the load in the island structure
                        [~,busRows] = ismember(mpcIslandZone.bus(:,BUS_I),mpcIsland.bus(:,BUS_I));
                        mpcIsland.bus(busRows,PD) = mpcIslandZone.bus(:,PD);
                        % independentZone preserves parent generator row order,
                        % including separate units connected to the same bus.
                        % Update the dispatchable reserves in the island structure
                        mpcIsland.genDI(ismember(mpcIsland.genDI(:,GEN_BUS),mpcIslandZone.genDI(:,GEN_BUS)),:) = mpcIslandZone.genDI;
                        % Update the non-dispatchable reserves in the island structure
                        mpcIsland.genND(ismember(mpcIsland.genND(:,GEN_BUS),mpcIslandZone.genND(:,GEN_BUS)),PG)     = mpcIslandZone.genND(:,PG);

                        %  Update the reactive power
                        aLoadRatio = ones(size(aLoadIsland));
                        loaded = aLoadIsland ~= 0;
                        aLoadRatio(loaded) = mpcIsland.bus(loaded,PD)./aLoadIsland(loaded);
                        mpcIsland.bus(:,QD) = qLoadIsland .* aLoadRatio;

                        % Update the gen structure for the whole island (synchronous area)
                        if isempty(mpcIsland.genND) == 1       % if no non-dispatchable units in the island
                        % Gen equal to dispatchable
                            mpcIsland.gen = mpcIsland.genDI;
                        elseif isempty(mpcIsland.genDI) == 1   % if no dispatchable units in the island
                            % Gen equal to non-dispatchable
                            mpcIsland.gen = mpcIsland.genND;
                        else
                            % Combine both to create the gen matrix
                            mpcIsland.gen = [mpcIsland.genDI; mpcIsland.genND];
                        end
                        mpcIsland = refBus(mpcIsland,GEN_STATUS,PG,PMAX,GEN_BUS,BUS_TYPE,BUS_I);

                        %% Checking the existence of overloaded lines
                        if ocMethod > 1
                            % Run PF
                            AC_results = MPTool.runPF(mpcIsland, mpoption(pfSolver, 'VERBOSE', 0, 'OUT_ALL',0));
                            % Check for convergence
                            if AC_results.success == 1
                                % Identify overloaded lines
                                overloadTemp = overloadCheckAC( AC_results, branTripType, 1, hidFail, hidProb, RATE );
                            else
                                overloadTemp = []; % PF does not converge, no overloads of interest
                            end
                             % If overloads exist, identify if they were
                             % caused by FC or already existed in the system
                            if ~isempty(overloadTemp)
                                % Identify the difference in overloaded lines
                                overloadsDiff = ocMethod == 3 | ~ismember(overloadTemp, overloadInitial);
                                % If caused by FC
                                if sum(overloadsDiff) > 0
                                    ocZones(cz,2) = 1; % Correct overloads in zone cz
                                else % Overloads exist but were not caused by FC
                                    ocZones(cz,2) = 0; % No overloads to correct
                                end
                            else
                                ocZones(cz,2) = 0;     % No overloads to correct
                            end
                            % Update the Temp structure for zones that should
                            % not be corrected (did not cause overloads)
                            if ocZones(cz,2) == 0
                                % Retain the totals of accepted zone actions
                                % when another zone is replaced by corrective OPF.
                                dnsTemp = dnsTemp + dns-dnsBeforeZone;
                                rvrTotalTemp = rvrTotalTemp + rvrTotal-rvrBeforeZone;
                                % Update the loads in the Temp structure
                                [~,tempBusRows] = ismember(mpcIslandZone.bus(:,BUS_I),mpcIslandTemp.bus(:,BUS_I));
                                mpcIslandTemp.bus(tempBusRows,PD) = mpcIslandZone.bus(:,PD);
                                % Update the dispatchable reserves in the Temp structure
                                mpcIslandTemp.genDI(ismember(mpcIslandTemp.genDI(:,GEN_BUS),mpcIslandZone.genDI(:,GEN_BUS)),:) = mpcIslandZone.genDI;
                                % Update the non-dispatchable reserves in the Temp structure
                                mpcIslandTemp.genND(ismember(mpcIslandTemp.genND(:,GEN_BUS),mpcIslandZone.genND(:,GEN_BUS)),PG)     = mpcIslandZone.genND(:,PG);

                                %  Update the reactive power
                                aLoadRatio = ones(size(aLoadIsland));
                                loaded = aLoadIsland ~= 0;
                                aLoadRatio(loaded) = mpcIslandTemp.bus(loaded,PD)./aLoadIsland(loaded);
                                mpcIslandTemp.bus(:,QD) = qLoadIsland .* aLoadRatio;

                                % Update the gen structure for the Temp structure
                                if isempty(mpcIslandTemp.genND) == 1       % if no non-dispatchable units in the island
                                    % Gen equal to dispatchable
                                    mpcIslandTemp.gen = mpcIslandTemp.genDI;
                                elseif isempty(mpcIslandTemp.genDI) == 1   % if no dispatchable units in the island
                                    % Gen equal to non-dispatchable
                                    mpcIslandTemp.gen = mpcIslandTemp.genND;
                                else
                                    % Combine both to create the gen matrix
                                    mpcIslandTemp.gen = [mpcIslandTemp.genDI; mpcIslandTemp.genND];
                                end
                                mpcIslandTemp = refBus(mpcIslandTemp,GEN_STATUS,PG,PMAX,GEN_BUS,BUS_TYPE,BUS_I);
                            end
                        end
                    end
                end
                % A local loss of supply does not black out other zones.
                blackout = ~any(mpcIsland.bus(:,PD)>0);
            else % If system is in blackout, i.e. no demand
                mpcIsland.gen(:,PG:QG) = 0;
                mpcIsland.branch(:,branchFlowCols) = 0; % the power flow in the island lines is zero
            end  
        end
    end                 
    %% Correcting overloads                       
    % If selected, checking whether the frequency control has
    % caused overloads in the grid
    if ocMethod > 1 && blackout == 0
        % Check if overloads exist
        if sum(ocZones(:,2)) > 0
            if fcMethod > 1
                % Non-overloaded zones have already been copied into Temp.
                % Its remaining deficit includes opposing zonal deviations
                % that netted to zero before those accepted actions.
                delta_p = sum(mpcIslandTemp.bus(:,PD)) + calLoss(mpcIslandTemp,PD,PF,PT,cancLosses,1) ...
                    - sum(mpcIslandTemp.gen(:,PG));
            end
            % Congestion can follow either upward or downward control.
            if size(mpcIslandTemp.bus,1) > 1
                % Try to solve the system without causing overloads
                [ mpcIslandTemp, dnsTemp, rvrTotalTemp, ocResults ] = overloadCorrection(...
                    mpcIslandTemp, ocZones, delta_p, FC, dnsTemp, rvrTotalTemp, reservIn, opfSolver,...
                    1, frequency, mpcIsland);
                % If the solver is successful,
                % update the structure for the island
                if ocResults == 1
                    mpcIsland = mpcIslandTemp;
                    dns = dnsTemp;
                    rvrTotal = rvrTotalTemp;
                    % Corrective OPF can replace the planned area assistance.
                    % Reconstruct its accepted area balance for observation only.
                    if fcMethod > 1
                        [~, observedZones] = identifyZones(mpcIsland,fcMethod,zoneCoeff, ...
                            1,PG,PD,PF,PT,ZONE,BR_STATUS,BUS_I);
                        [matched,rows] = ismember(observation.zones,observedZones(:,1));
                        if all(matched)
                            observation.transfer = observedZones(rows,2)-observationInitialImports;
                        else
                            observation.transfer(:) = NaN;
                        end
                    end
                end
            end
        end
    end
                                
end