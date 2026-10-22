function [ mpcIsland, dns, rvrTotal, blackout ] = frequencyControlAC(  mpcIsland, mpcBusInitial, cancLosses, dns,...
    rvrTotal, reservIn, zonesInitial, fcMethod, ocMethod, pfSolver, opfSolver, hidFail, hidProb, zoneCoeff, branTripType, FC, BUS_I, ...
    GEN_BUS, PD, QD, PG, QG, PMAX, PMIN, GEN_STATUS, R1_POS, R1_NEG, R2_POS, R2_NEG, RUP, RDO, ZONE, PF, PT, RATE, DIS, BR_STATUS )
% frequencyControlAC performs under-frequency load shedding (UFLS),
% frequency control and corrects line overloads caused by it.
%==========================================================================
% This function serves as a data preparation tool which then performs the 
% UFLS, frequency control (FC) and overload correction with the existing  
% functions performUFLS.m, frequencyControl.m and overloadCorrectionAC.m,
% respectively. The data is modified based on the operating mode - coordinated
% or individual. In coordinated mode, the whole island is considered as one
% synchronous area, so reserves are shared between the individual control zones.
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

    %% Set branch column groups
    branchFlowCols = MPTool.brch.PF:MPTool.brch.QT;

    %% Storing the initial values of the outputs
    % Later used in the correction of overloads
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
        
        % The UFLS info is user defined information. However, if this info 
        % is not available, the model uses as default the values taken from 
        % SwissGrid (©Swissgrid TC 2013 – V Dezember 2013).
        % Note! The used percentage of the total load to be shed can vary, 
        % depending on the selected amount as given in the cited document.
        [ mpcIsland, blackout ] = performUFLS( mpcIsland, zoneCurrent, FC, pRatio, blackout, ...
                     PG, QG, PD, DIS, ZONE, aLoadIsland, qLoadIsland, QD, PF, PT, cancLosses );
                
        %% Frequency Control
        if blackout == 0 %if system is not in blackout
            % Identifying the transmission losses and power/frequency deviation
            aLosses = calLoss( mpcIsland, PD, PF, PT, cancLosses);        
            delta_p = sum(mpcIsland.bus(:,PD)) + aLosses - sum(mpcIsland.gen(:,PG));
            delta_f = delta_p/FC;
            % Restore load/generation balance for this island
            % Activate frequency control if the frequency
            % deviation is larger than 10mHz (a 10mHz tolerance exists )
            if abs(delta_f) > 0.01                            
               
                [ mpcIsland, dns, rvrTotal, blackout ] = frequencyControl( ...
                    mpcIsland, PdeltaInit, aLosses, dns, rvrTotal, reservIn, FC, PD, PG, ...
                    PMAX, PMIN, R1_POS, R1_NEG, R2_POS, R2_NEG, RUP, RDO);
                
                % Update the reactive power
                aLoadRatio = mpcIsland.bus(:,PD)./aLoadIsland;  % active load ratio
                aLoadRatio(isnan(aLoadRatio)) = 1;              % remove NaN elements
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
        [ mpcIsland, zones, mpcBus, ~, ~ ] = identifyZones( mpcIsland, fcMethod, zoneCoeff, 1, PG, PD, PF, PT, ZONE, BR_STATUS, BUS_I );
        % Combinations of connected zones - [Zone1 Zone2 DeltaP1 DeltaP2 Leeway]
        combZones = [mpcBus.combZones, zeros(size(mpcBus.combZones,1),2)];
        % Initializing the variable which is used for storing zones causing overloads
        ocZones = zeros(size(zones,1), 2);
        ocZones(:,1) = zones(:,1);

        %% Control zone splitting
        % Parts of a control zone can split from the original one, while remaining
        % connected to other control zones. The power flows which come from
        % import and export between zones must remain constant after the split
        if size(zones,1) == 1 % Island with a single zone
            % For single zone islands all power deviation will be corrected 
            zonesInitial(ismember(zonesInitial(:,1),zones(:,1)),2) = 0;
        else % Island with multiple zones
            % The new island is notably smaller than parent island
            if zones(:,3) <= zoneCoeff * zonesInitial(ismember(zonesInitial(:,1),zones(:,1)),3) 
                % For very small multi-zonal islands, all power deviation is corrected
                zonesInitial(ismember(zonesInitial(:,1),zones(:,1)),2) = 0;
            else % Island is larger part of parent and power exports/imports must be considered
                % Find the tie lines which existed in the parent and remain in the new island
                tieLines = mpcBusInitial.tieLines(ismember(mpcBusInitial.tieLines(:,1),mpcIsland.bus(:,BUS_I)),:);
                % Remove all tie lines which do not connect the island zones
                tieLines = mpcBusInitial.tieLines(ismember(mpcBusInitial.tieLines(:,end-2),zones(:,1)),:);
                tieLines = tieLines(ismember(tieLines(:,end-1),zones(:,1)),:);
                
                % Find the correct normal power deviation (export/import) of zone
                for i=1:size(zones,1) % Cycle through the control zones
                    % Find the power exports and imports
                    powerFR = tieLines(tieLines(:,end-2) == zones(i,1),[PF,PT]);
                    powerTO = tieLines(tieLines(:,end-1) == zones(i,1),[PF,PT]);
                    % The transmission losses over the tie lines are not of interest
                    powerFR(powerFR(:,1) < 0, 1) = - powerFR( powerFR(:,1) < 0, 2); 
                    powerTO(powerTO(:,2) < 0, 2) = - powerTO( powerTO(:,2) < 0, 1);                    
                    % Calculate the normal power deviation (export/import) of the zone
                    zonesInitial(ismember(zonesInitial(:,1),zones(i,1)),2) = -(sum(powerFR(:,1)) + sum(powerTO(:,2)));
                end
                % Find the zone combinations and their power flows - used for export correction and assistance
                for i = 1:size(combZones,1) % Cycle through the zones
                    % Find the power exports and imports between zone combination
                    powerFR = tieLines(tieLines(:,end-2) == combZones(i,1),:);
                    powerTO = tieLines(tieLines(:,end-2) == combZones(i,2),:);
                    % Keep only tie lines connecting the zone combination
                    powerFR = powerFR(powerFR(:,end-1) == combZones(i,2),:);
                    powerTO = powerTO(powerTO(:,end-1) == combZones(i,1),:);
                    % Calculate power flows between the zone combination
                    combZones(i,3) = sum(powerFR(:,PF)) + sum(powerTO(:,PT));
                    combZones(i,4) = sum(powerFR(:,PT)) + sum(powerTO(:,PF));
                    % Find the tie line connecting the two zones with the lowest available capacity
                    leeway = cat(1, powerFR(:,RATE) - powerFR(:,PF), powerFR(:,RATE) - powerFR(:,PT), ...
                        powerTO(:,RATE) - powerTO(:,PF), powerTO(:,RATE) - powerTO(:,PT));
                    % Store that value
                    combZones(i,5) = min(leeway);
                end
            end
        end
        % Calculate the real power difference that should be regulated
        zones(:,2) = zones(:,2)- zonesInitial(ismember(zonesInitial(:,1),zones(:,1)),2);
        
        %% Emergency Automation: Activate UFLS - Under Frequency Load Shedding
        if ~isempty(zones)
            for cz = 1:size(zones(:,1),1)
                if abs(zones(cz,2)) > 0.01 % Threshold, to avoid checking very small values
                    zoneCurrent = zones(cz,1); % Identifying the zone to be regulated 
                    pRatio = zones(cz,2)/sum(zones(:,2)); % Finding the impact of every individual zone in deltaP
                    % This concept is taken from SwissGrid (©Swissgrid TC 2013 – V Dezember 2013)
                    % Note! The used percentage of the total load to be
                    % shed can vary, depending on the selected amount 
                    % as given in the cited document.
                    [ mpcIsland, blackout] = performUFLS( mpcIsland, zoneCurrent, FC, pRatio, blackout, ...
                     PG, QG, PD, DIS, ZONE, aLoadIsland, qLoadIsland, QD, PF, PT, cancLosses );
                end
            end
       
            %% Power export correction           
            if blackout == 0 % if system is not in blackout
                % If an exporting zone has demand increase which is larger than the reserves, that
                % difference will be passed onto the importing zones!
                % Identify the control zones and their current power deviation
                % following UFLS.
                [~, zones, ~, mpcZone, zoneLosses] = identifyZones( mpcIsland, fcMethod, zoneCoeff, 1, PG, PD, PF, PT, ZONE, BR_STATUS, BUS_I );   
                % New variable to store the initial power deviation values
                pInit = zonesInitial(ismember(zonesInitial(:,1),zones(:,1)),2);
                % New variable to store the export zone and values [Zone ExportPower]
                export = zeros(size(zones,1),2);
                % Variable to store the difference between available reserves and demand
                diffRec = zeros(size(zones,1),2); % Used in the assistance algorithm
                diffRec(:,1) = zones(:,1);
               
                for cz = 1 : size(zones(:,1),1) % Cycle through the zones
                    mpcIslandZone = mpcZone{cz,1}; % Isolated control zone
                    % Export correction
                    % If an exporting control zone has a demand increase,
                    % which exceeds its reserves, a reduction of the exports 
                    % is performed until the zone is stabilized, and the 
                    % imbalance is transferred to the importing zones.
                    % Total positive primary, secondary (R1) and tertiary reserves (R2)
                    resTotal = (sum(mpcIslandZone.genDI(mpcIslandZone.genDI(:,GEN_STATUS)==1,R1_POS)) + ...
                                sum(mpcIslandZone.genDI(mpcIslandZone.genDI(:,GEN_STATUS)==1,R2_POS)));
                    diffRec(cz,2) = resTotal; % Store the total reserves for the assistance algorithm
                    diff = resTotal - (zones(cz,2) - pInit(cz)); % Difference to be passed onto the importing zones
                    
                    if diff < 0 % If demand exceeds the reserves
                        % Find the zones it exports to, if any                                
                        export = combZones(ismember(combZones(:,1),zones(cz,1)), [2,3]);
                        export = [export; combZones(ismember(combZones(:,2),zones(cz,1)), [1,4])];
                        export = export(export(:,2) > 0.01, :); % Ignore exchanges below the control tolerance

                        if ~isempty(export)
                            export_total = sum(export(export(:,2) > 0, 2)); % Total export
                            % Spreading the missing demand proportionally to the exports
                            export(:,2) = diff * export(:,2)/export_total; 
                            % Sorting in ascending order to match the order in zones
                            export = sortrows(export);
                            % Finding the index of zones who import
                            export_idx = ismember(zones(:,1),export(:,1));
                            % Power deviation of exporting zone is corrected
                            pInit(cz) = pInit(cz) - diff;
                            % Importing zones must supply the missing demand
                            pInit(export_idx) = pInit(export_idx) + export(:,2);
                        end
                    end
                    % Import correction
                    % If an importing control zone has a demand increase,
                    % which exceeds its reserves, a reduction of the import 
                    % is performed until the zone is stabilized, and the 
                    % imbalance is transferred to the exporting zones.
                    % Total negative primary, secondary (R1) and tertiary reserves (R2)
                    resnegTotal = (sum(mpcIslandZone.genDI(mpcIslandZone.genDI(:,GEN_STATUS)==1,R1_NEG)) + ...
                                sum(mpcIslandZone.genDI(mpcIslandZone.genDI(:,GEN_STATUS)==1,R2_NEG)));
                    diffRec(cz,3) = resnegTotal; % Store the total reserves for the assistance algorithm
                    diffNeg = resnegTotal - (pInit(cz) - zones(cz,2)); % Difference to be passed onto the exporting zones
                    if diffNeg < 0 % If demand exceeds the reserves
                        % Find the zones it exports to, if any
                        import = combZones(ismember(combZones(:,1),zones(cz,1)), [2,4]);
                        import = [import; combZones(ismember(combZones(:,2),zones(cz,1)), [1,3])];
                        import = import(import(:,2) > 0.01, :); % Ignore exchanges below the control tolerance
                        if ~isempty(import)
                            import_total = sum(import(import(:,2) > 0, 2)); % Total export
                            % Spreading the missing demand proportionally to the exports
                            import(:,2) = diffNeg * import(:,2)/import_total;
                            % Sorting by numeric value to match the order in zones
                            import = sortrows(import);
                            % Finding the index of zones who import
                            import_idx = ismember(zones(:,1),import(:,1));
                            % Power deviation of exporting zone is corrected
                            pInit(cz) = pInit(cz) + diffNeg;
                            % Importing zones must supply the missing demand
                            pInit(import_idx) = pInit(import_idx) - import(:,2);
                        end
                    end
                end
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
                zones(:,2) = zones(:,2) - pInit;
                % Check every individual zone
                for cz = 1:size(zones(:,1),1)
                    if abs(zones(cz,2)) > 0.01         % Avoid checking very small values
                        mpcIslandZone = mpcZone{cz,1}; % Isolated control zone
                        delta_p = sum(zones(:,2));     % Total power deviation in sync. area
                        delta_f = delta_p/FC;          % Frequency deviation in the area
                        PdeltaInit = pInit(cz);        % Initial (normal) power deviation
                        % Total zone transmission losses
                        aLosses = zoneLosses (zoneLosses(:,1) == zones(cz,1),2); 
                                                
                        % Restore load/generation balance for this island
                        % Activate frequency control if the frequency
                        % deviation is larger than 10mHz (a 10mHz tolerance exists )
                        if abs(delta_f) > 0.01                            
                            
                            [ mpcIslandZone, dns, rvrTotal, blackout ] = frequencyControl( ...
                                mpcIslandZone, PdeltaInit, aLosses, dns, rvrTotal, reservIn, FC, PD, PG, ...
                                PMAX, PMIN, R1_POS, R1_NEG, R2_POS, R2_NEG, RUP, RDO);
                       
                            % Update the load in the island structure
                            mpcIsland.bus(ismember(mpcIsland.bus(:,BUS_I),mpcIslandZone.bus(:,BUS_I)),PD) = mpcIslandZone.bus(:,PD);
                            % Update the dispatchable reserves in the island structure
                            mpcIsland.genDI(ismember(mpcIsland.genDI(:,GEN_BUS),mpcIslandZone.genDI(:,GEN_BUS)),PG)     = mpcIslandZone.genDI(:,PG);
                            mpcIsland.genDI(ismember(mpcIsland.genDI(:,GEN_BUS),mpcIslandZone.genDI(:,GEN_BUS)),QG)     = mpcIslandZone.genDI(:,QG);
                            mpcIsland.genDI(ismember(mpcIsland.genDI(:,GEN_BUS),mpcIslandZone.genDI(:,GEN_BUS)),R1_POS) = mpcIslandZone.genDI(:,R1_POS);
                            mpcIsland.genDI(ismember(mpcIsland.genDI(:,GEN_BUS),mpcIslandZone.genDI(:,GEN_BUS)),R1_NEG) = mpcIslandZone.genDI(:,R1_NEG);
                            mpcIsland.genDI(ismember(mpcIsland.genDI(:,GEN_BUS),mpcIslandZone.genDI(:,GEN_BUS)),R2_POS) = mpcIslandZone.genDI(:,R2_POS);
                            mpcIsland.genDI(ismember(mpcIsland.genDI(:,GEN_BUS),mpcIslandZone.genDI(:,GEN_BUS)),R2_NEG) = mpcIslandZone.genDI(:,R2_NEG);
                            % Update the non-dispatchable reserves in the island structure
                            mpcIsland.genND(ismember(mpcIsland.genND(:,GEN_BUS),mpcIslandZone.genND(:,GEN_BUS)),PG)     = mpcIslandZone.genND(:,PG);                            
                            
                            %  Update the reactive power
                            aLoadRatio = mpcIsland.bus(:,PD)./aLoadIsland;  % active load ratio
                            aLoadRatio(isnan(aLoadRatio)) = 1;              % remove NaN elements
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
                                    overloadsDiff = ~ismember(overloadTemp, overloadInitial);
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
                                    % Update the loads in the Temp structure
                                    mpcIslandTemp.bus(ismember(mpcIsland.bus(:,BUS_I),mpcIslandZone.bus(:,BUS_I)),PD) = mpcIslandZone.bus(:,PD);
                                    % Update the dispatchable reserves in the Temp structure
                                    mpcIslandTemp.genDI(ismember(mpcIslandTemp.genDI(:,GEN_BUS),mpcIslandZone.genDI(:,GEN_BUS)),PG)     = mpcIslandZone.genDI(:,PG);
                                    mpcIslandTemp.genDI(ismember(mpcIslandTemp.genDI(:,GEN_BUS),mpcIslandZone.genDI(:,GEN_BUS)),QG)     = mpcIslandZone.genDI(:,QG);
                                    mpcIslandTemp.genDI(ismember(mpcIslandTemp.genDI(:,GEN_BUS),mpcIslandZone.genDI(:,GEN_BUS)),R1_POS) = mpcIslandZone.genDI(:,R1_POS);
                                    mpcIslandTemp.genDI(ismember(mpcIslandTemp.genDI(:,GEN_BUS),mpcIslandZone.genDI(:,GEN_BUS)),R1_NEG) = mpcIslandZone.genDI(:,R1_NEG);
                                    mpcIslandTemp.genDI(ismember(mpcIslandTemp.genDI(:,GEN_BUS),mpcIslandZone.genDI(:,GEN_BUS)),R2_POS) = mpcIslandZone.genDI(:,R2_POS);
                                    mpcIslandTemp.genDI(ismember(mpcIslandTemp.genDI(:,GEN_BUS),mpcIslandZone.genDI(:,GEN_BUS)),R2_NEG) = mpcIslandZone.genDI(:,R2_NEG);
                                    % Update the non-dispatchable reserves in the Temp structure
                                    mpcIslandTemp.genND(ismember(mpcIslandTemp.genND(:,GEN_BUS),mpcIslandZone.genND(:,GEN_BUS)),PG)     = mpcIslandZone.genND(:,PG);
                                    
                                    %  Update the reactive power
                                    aLoadRatio = mpcIslandTemp.bus(:,PD)./aLoadIsland;  % active load ratio
                                    aLoadRatio(isnan(aLoadRatio)) = 1;                  % remove NaN elements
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
                                end
                            end
                        end
                    end
                end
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
            % Check if the island is a single bus
            % and if the load is larger than generation
            if size(mpcIslandTemp.bus,1) > 1 && delta_p > 0
                % Try to solve the system without causing overloads
                [ mpcIslandTemp, dnsTemp, rvrTotalTemp, ocResults ] = overloadCorrectionAC(...
                    mpcIslandTemp, ocZones, delta_p, FC, dnsTemp, rvrTotalTemp, reservIn, opfSolver,...
                    BUS_I, GEN_BUS, ZONE, PD, PG, QG, PMAX, PMIN, DIS, R1_POS, R1_NEG, R2_POS, R2_NEG);   
                % If the solver is successful,
                % update the structure for the island
                if ocResults == 1
                    mpcIsland = mpcIslandTemp;
                    dns = dnsTemp;
                    rvrTotal = rvrTotalTemp;
                end
            end
        end
    end
                                
end