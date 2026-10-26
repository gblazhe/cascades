function [ mpcIsland, dns, powerShift, blackout ] = frequencyControl( ...
    mpcIsland, netImportMZ, aLosses, dns, powerShift, reservIn, FC, PD, PG, PMAX, PMIN, ...
    R1_POS, R1_NEG, R2_POS, R2_NEG, RUP, RDO )
% FREQUENCYCONTROL performs frequency control (FC)
%==========================================================================
% Control 1: if reserve procurement is available
% This function is used to restore the load/generation balance in the
% system.
% 1) shed load when there is potential of frequency instability due to
% large power imbalance
% 2) control strategy: proportional to their reserve capacity. The
% tertiary control is activated after the secondary control.
% 3) If the sum of generation is still less than the load, some part of load 
% has to be shed. For the special case that all the loads are shed, the  
% system is considered to be in blackout.

%==========================================================================
% Control 2: if reserve procurement is NOT available
% 1) If there is more load than the generation, generators will
% increase their generation proportional to their limit. If there is
% generator gets overloaded after power redispatch, the exceeded power
% will be re-allocate to other generators according to their available capacity.
% If the sum of generation is still less than the load, some part of load has
% to be shed. For the special case that all the loads are shed, the system is
% deemed to be in blackout.
% 2) If there is more generation than load, generators will reduce their
% power generation proportional to their max capacity. For the special
% case that there is no load connected to the grid, all the generators are
% shut down.

%==========================================================================

% Inputs:
% mpcIsland         the mpc data structure of the current island
% PdeltaInit        the power deviation comprised of normal imports/exports
% aLosses           the active power losses in the grid
% dns               the dns (initial value)
% powerRedispatch   the amount of power used/shifted due to FC (initial value)
% reservIn          the reserve type - which sets the control strategy
% FC                the speed droop

% Outputs:          
% mpcIsland         the updated mpc data structure of the current island
% dns               the dns, after the FC
% powerRedispatch   the amount of power used/shifted due to FC (after FC) 
% blackout          the state of the island (0 no blackout, 1 blackout)

%% History of changes/modifications/upgrades
% When              % Who                     % What
% 00.00.2018        B.Gjorgiev / B.Li         Created
% 15.05.2021        A.Stankovski              Updated: Inclusion of initial power deviation (control zones)
% 13.11.2025        B.Gjorgiev                Updated: Small updates, without functional difference in code operation
% 30.11.2025        B.Gjorgiev                Updated: Option 3 improved. The identification of import/export nodes identified correctly.
% 22.10.2026        B.Gjorgiev                Used emergency headroom and retained unused procured reserves (assisted by Codex, Astra 6.0)
% 26.10.2026        B.Gjorgiev                Prevented duplicate upward reserves after excess generation (assisted by Codex, Astra 6.0)

    %% Flags
    % Select a procedure for reducing generator power when
    % over-generation is present in the system/island
    reduceGenOption = 3;
    % Option 1: for reducing the output based on the provided negative reserves. 
    %   If the reserves are insufficient units are shut down, starting from the
    %   smallest one, until power balance is established. The reduction is
    %   performed with respect to the ramp-down rates.
    % Option 2: for reducing the output to the rated minimum power output of each 
    %   unit. If the capacity is insufficient units are shut down, starting 
    %   from the smallest one, until power balance is established. The 
    %   reduction is performed with respect to the ramp-down rates.
    % Option 3: for reducing to zero proportionally to the current generation level.
    %   If the remaining capacity is insufficient, units are shut down, 
    %   starting from the smallest one, until power balance is established. 
    
    % NOTE: When options 2 and 3 are used when reserves are available, the 
    % negative reserves utilization is not recorded, since they are not used  
    % as procured, instead the remaining capacity of each generator is  
    % utilized as a total negative reserve.
    
    % NOTE: This function should be extended to activate storage units (such 
    % as pumps or batteries) and switch them to charging mode when generation 
    % is higher than demand.

    %% Initiate
    % Read the data indexes
    % defineConstants; %NOTE! Avoid calling this script within for loops, it
    % is affecting the speed significantly.
    ZONE = 11;

    % Assign the variables
    Pload         = mpcIsland.bus(:,PD);    
    if isempty(mpcIsland.genDI) ~= 1 % if dispatchable units are separately provided
        Pdi       = mpcIsland.genDI(:,PG);
        PgenUpper = mpcIsland.genDI(:,PMAX);
        PgenLower = mpcIsland.genDI(:,PMIN);
        P_one_pos = mpcIsland.genDI(:,R1_POS); % secondary and/or primary (See User Manuel and/or cfsAC.m/cfsDC.m)
        P_one_neg = mpcIsland.genDI(:,R1_NEG); % secondary and/or primary (See User Manuel and/or cfsAC.m/cfsDC.m)
        P_two_pos = mpcIsland.genDI(:,R2_POS); % tertiary
        P_two_neg = mpcIsland.genDI(:,R2_NEG); % tertiary
        rampUp    = mpcIsland.genDI(:,RUP);
        rampDown  = mpcIsland.genDI(:,RDO);
    else % if dispatchable units are not separately provided
        Pdi       = 0;
        PgenUpper = 0;
        PgenLower = 0; 
        P_one_pos = 0;
        P_one_neg = 0;
        P_two_pos = 0;
        P_two_neg = 0;
        rampUp    = 0;
        rampDown  = 0;
    end 
    
    % Assign non-dispatchble generation based on the input
    if isempty(mpcIsland.genND) ~= 1
        Pnd       = mpcIsland.genND(:,PG);
    else
        Pnd       = 0;
    end
            
    % Initialize variables
    blackout = 0;

    % Generation
    Pdi_new = Pdi; % dispatchable
    Pnd_new = Pnd; % non-dispatchable, e.g. RES

    % Load
    Pload_new        = Pload;
    busImport        = uniqueZones(mpcIsland.bus, ZONE); 
    netImportSZ      = Pload(busImport);
    busConsump       = busImport == 0;
    Pload_consump    = Pload(busConsump);
    consumptionTotal = sum(Pload_new);
    
    % NOTE: busImport finds single-bus zones. This is useful when you 
    % treat the system as island and only have one single node for each
    % neighboring country to account for the imports/exports (exchange) 
    % of the assessed nodes. In the multi-zonal method the
    % exchange is accounted for trough netImportMZ (netImportSZ=0).
    % Note: netImportSZ and netImportMZ have opposite sign principle. In the
    % case of the netImportSZ, "+" means exporting and "-" means importing.
    % In the case of netImportMZ, it is the opposite.

    % Power balance/imbalance and frequency deviation
    Pdelta = sum(Pload_consump) + sum(netImportSZ) + aLosses - sum(Pdi_new) - sum(Pnd_new) - netImportMZ;
    % A positive deficit means demand exceeds supply: positive Fdelta here
    % represents a frequency drop, not an increase above nominal frequency.
    Fdelta = Pdelta/FC;
    
    % Reserve procurement will be used for events in which the frequency deviation is
    % bellow 200 mHz. According to ENTSO-E, for deviations above 200 mHz all
    % available reserves will be used, ignoring the fact they are primary, secondary
    % or tertiary reserves.
    if abs(Fdelta) < 0.2
        resUse = 1;
    else
        resUse = 0;
        if Pdelta > 0
            procuredOne = P_one_pos;
            procuredTwo = P_two_pos;
            P_one_pos = max(PgenUpper - Pdi,0); % All physical upward headroom
        end
        % When reducing generation, retain upward procurement separately;
        % adding tertiary reserves to P_one_pos would count them twice later.
        P_one_neg = P_one_neg + P_two_neg;
    end

%% Apply Frequency Control
%=========================================================================%
%%%%%%%%% Control 1: if reserve procurement available and of interest %%%%%
%=========================================================================%
    if reservIn == 1 && resUse == 1 % Control 1

        % Activate the reserves
        if Pdelta > 0 % More load than generation
            if sum(P_one_pos) + sum(P_two_pos) < Pdelta % not enough reserves capacity
                diff = Pdelta - sum(P_one_pos) - sum(P_two_pos); % shed some load
                if diff > sum(Pload_consump) % in case difference larger
                % then consumption, due to negative slack bus generation as
                % a result of low AC power flow tolerance (!!! Use only when the tolerance is set low)
                    Pload_consump = 0;
                    diff = Pload_consump;
                else %regular case
                    Pload_consump = Pload_consump - diff*Pload_consump./sum(Pload_consump);
                end
                dns = dns + diff;
                powerShift = powerShift + sum(P_one_pos) + sum(P_two_pos);
                Pdi_new    = Pdi_new + P_one_pos + P_two_pos; % ramp up
                P_one_pos  = 0; % all primary and secondary ramp up capacity are used
                P_two_pos  = 0; % all tertiary ramp up capacity are used

            else % Enough reserve
                if sum(P_one_pos) > Pdelta % enough primary and secondary reserve
                    [ Pgen_change ] = distributeReserves( P_one_pos, Pdelta, rampUp ); % dispatch the reserves according to allocated amount and the ramp rates of units
                    Pdi_new    = Pdi_new + Pgen_change;                 
                    P_one_pos  = P_one_pos - Pgen_change;
                    powerShift = powerShift + Pdelta;
                else % primary, secondary and tertiary reserves need to be used
                    Pdi_new    = Pdi_new + P_one_pos;
                    Pdelta     =  Pdelta - sum(P_one_pos);
                    powerShift = powerShift + sum(P_one_pos);
                    P_one_pos  = 0;

                    % Use part of tertiary
                    [ Pgen_change ] = distributeReserves( P_two_pos, Pdelta, rampUp ); % dispatch the reserves according to allocated amount and the ramp rates of units
                    Pdi_new    = Pdi_new + Pgen_change;
                    P_two_pos  = P_two_pos - Pgen_change;
                    powerShift = powerShift + Pdelta;                    
                end
            end

        elseif Pdelta < 0 % More generation than load, Pdelta is negative

            if consumptionTotal >= 0 % more load consumption than import
                if sum(Pnd) > consumptionTotal % more RES than consumption, conventional generations are shut down
                    Pdi_new   = 0;
                    Pnd_new   = consumptionTotal*Pnd/(sum(Pnd));
                    P_one_pos = 0;
                    P_two_pos = 0;
                    P_one_neg = 0;
                    P_two_neg = 0;
                else
                    % Ramp Down: Option 1
                    if reduceGenOption == 1 
                        if sum(P_one_neg) + sum(P_two_neg) > abs(Pdelta) % enough ramp down capacity
                            if sum(P_one_neg) > abs(Pdelta) % only need to use primary/secondary
                                [ Pgen_change ] = distributeReserves( P_one_neg, Pdelta, rampDown ); % dispatch the reserves according to allocated amount and the ramp rates of units
                                Pdi_new    = Pdi_new  - Pgen_change; % remaining generation
                                P_one_neg  = P_one_neg - Pgen_change; % remaining secondary reserve;
                                powerShift = powerShift + abs(Pdelta);
                            else % Need to use all the primary/secondary and part of tertiary
                                Pdi_new    = Pdi_new - P_one_neg;
                                Pdelta     = Pdelta + sum(P_one_neg); % remaining unbalance
                                powerShift = powerShift + sum(P_one_neg);
                                P_one_neg  = 0;

                                % Use part of tertiary reserves
                                [ Pgen_change ] = distributeReserves( P_two_neg, Pdelta, rampDown ); % dispatch the reserves according to allocated amount and the ramp rates of units                            
                                Pdi_new    = Pdi_new - Pgen_change;
                                P_two_neg  = P_two_neg - Pgen_change; % remaining tertiary reserve;
                                powerShift = powerShift + abs(Pdelta);
                            end
                        else % Some generators have to be shut down or output reduced beyond the provided reserves
                            Pdi_temp = Pdi_new; % keep a temporary of the generator output
                            Pdi_new(Pdi_new > PgenLower) = PgenLower(Pdi_new > PgenLower); % reduce the power output of all units to minimum
                            Pdi_pot = Pdi_new; % keep a temporary copy of the new generator output
                            % shutdown units. The smallest units are shutdown first.
                            while sum(Pdi_new) + sum(Pnd_new) - sum(Pload_consump) - sum(netImportSZ) - aLosses + netImportMZ > 0
                                Pdi_new(Pdi_new==0)     = NaN;
                                [~, index]              = min(Pdi_new);
                                Pdi_new(isnan(Pdi_new)) = 0;
                                Pdi_new(index)          = 0;
                                P_one_pos(index)        = 0;
                                P_two_pos(index)        = 0;
                                P_one_neg(index)        = 0;
                                P_two_neg(index)        = 0;
                            end
                            % Check for the generation balance
                            diff = sum(Pdi_new) + sum(Pnd_new) - sum(Pload_consump) - sum(netImportSZ) - aLosses + netImportMZ; % the remaining amount
                            gainUp = Pdi_temp - Pdi_new; gainUp(Pdi_new==0) = 0; % estimate the gain of each generator that is not shutdown                           
                            % Return some units back if the capacity of
                            % remaining units is not enough. We do not
                            %w ant the unit to use the upper reserves! Note,
                            % this is not real switching on and off, just
                            % re-evaluation of units to remain in operation!
                            Pdi_pot(Pdi_new~=0) = 0; % potential units if the remaining units are not enough
                            Pdi_list = zeros(length(Pdi_new),1); % create a list of units to be switched back one
                            if sum(gainUp) < -diff % if the gain (the original unit state) is smaller than the remaining amount
                                for i = 1 : length(Pdi_pot)                                
                                    [~, index]      = max(Pdi_pot); % take the largest potential unit
                                    Pdi_list(index) = Pdi_pot(index); % add the potential unit to the list for evaluation
                                    Pdi_pot(index)  = 0; % exclude the unit from the potential units list
                                    if sum(Pdi_list) + sum(Pdi_new) < sum(Pdi_new) + abs(diff) % check if the minimum potential is smaller than the currently available
                                        Pdi_new2   = Pdi_new + Pdi_list; % a temporary new gen outputs
                                        diff       = sum(Pdi_new) + abs(diff) - sum(Pdi_new2); % calculate the difference that needs to be covered
                                        Pdi_new    = Pdi_new2; % the new Pdi
                                        gainUp     = Pdi_temp - Pdi_new; gainUp(Pdi_new==0) = 0; % gain that can be achieved with the remaining units
                                    end
                                    Pdi_list(index) = 0; %clear the list
                                end
                            end
                            % Calculate generator output change                           
                            [ Pgen_change ] = distributeReserves( gainUp, diff, rampUp );
                            % Check the online units have enough output with
                            % reference to the initial power generation.
                            % Otherwise increase power output of the units
                            if isnan(Pgen_change)
                                PgenUpper(Pdi_temp==0)=0;
                                gainUp = PgenUpper - Pdi_new;
                                [ Pgen_change ] = distributeReserves( gainUp, diff, rampUp );
                            end
                            % Perform generator output correction after the procedure is finished 
                            Pdi_new = Pdi_new + Pgen_change;
                            % Update the negative reserves of the standing generators
                            for i = 1 : length(Pdi_new)
                                if Pdi_new(i) > 0
                                    if Pdi_temp(i) - Pdi_new(i) < P_one_neg(i)
                                        P_one_neg(i) = P_one_neg(i) - (Pdi_temp(i) - Pdi_new(i));
                                    elseif Pdi_temp(i) - Pdi_new(i) < P_one_neg(i) + P_two_neg
                                        P_one_neg(i) = 0;
                                        P_two_neg(i) = P_two_neg(i) - (Pdi_temp(i) - Pdi_new(i));
                                    else
                                        P_one_neg(i) = 0;
                                        P_two_neg(i) = 0;
                                    end
                                end
                            end
                        end
                    % Ramp Down: Option 2
                    elseif reduceGenOption == 2 % The alternative method
                        if sum(Pdi_new(Pdi_new > PgenLower)) - sum(PgenLower(Pdi_new > PgenLower)) > abs(Pdelta) % enough ramp down capacity
                            gainDown = Pdi_new - PgenLower; % how much power can be reduced from each generator
                            gainDown(Pdi_new==0) = 0; % units with zero power do not participate
                            gainDown(gainDown<0) = 0; % remove possible gain from unit with negative output (slack bus units and storage)
                            [ Pgen_change ] = distributeReserves( gainDown, Pdelta, rampDown ); % dispatch the reserves according to allocated amount and the ramp rates of units
                            Pdi_new = Pdi_new  - Pgen_change; % reaming generation
                            P_one_neg  = Pdi_new;             % the negative reserves are equal to the current generation
                            powerShift = powerShift + abs(Pdelta);
                        else % some generators have to be shut down
                            Pdi_temp = Pdi_new; % keep a temporary of the generator output
                            Pdi_new(Pdi_new > PgenLower) = PgenLower(Pdi_new > PgenLower); % reduce the power output of all units to minimum
                            Pdi_pot = Pdi_new; % keep a temporary copy of the new generator output
                            % shutdown units. The smallest units are shutdown first.
                            while sum(Pdi_new) + sum(Pnd_new) - sum(Pload_consump) - sum(netImportSZ) - aLosses + netImportMZ > 0
                                Pdi_new(Pdi_new==0)     = NaN;
                                [~, index]              = min(Pdi_new);
                                Pdi_new(isnan(Pdi_new)) = 0;
                                Pdi_new(index)          = 0;
                                P_one_pos(index)        = 0;
                                P_two_pos(index)        = 0;
                                P_one_neg(index)        = 0;
                                P_two_neg(index)        = 0;
                            end
                            % Check for the generation balance
                            diff = sum(Pdi_new) + sum(Pnd_new) - sum(Pload_consump) - sum(netImportSZ) - aLosses + netImportMZ; % the remaining amount
                            gainUp = Pdi_temp - Pdi_new; gainUp(Pdi_new==0) = 0; % estimate the gain of each generator that is not shutdown                           
                            % Return some units back if the capacity of
                            % remaining units is not enough. We do not
                            % want the unit to use the upper reserves! Note,
                            % this is not real switching on and off, just
                            % re-evaluation of units to remain in operation!
                            Pdi_pot(Pdi_new~=0) = 0; % potential units if the remaining units are not enough
                            Pdi_list = zeros(length(Pdi_new),1); % create a list of units to be switched back one
                            if sum(gainUp) < -diff % if the gain (the original unit state) is smaller than the remaining amount
                                for i = 1 : length(Pdi_pot)                                
                                    [~, index]      = max(Pdi_pot); % take the largest potential unit
                                    Pdi_list(index) = Pdi_pot(index); % add the potential unit to the list for evaluation
                                    Pdi_pot(index)  = 0; % exclude the unit from the potential units list
                                    if sum(Pdi_list) + sum(Pdi_new) < sum(Pdi_new) + abs(diff) % check if the minimum potential is smaller than the currently available
                                        Pdi_new2   = Pdi_new + Pdi_list; % a temporary new gen outputs
                                        diff       = sum(Pdi_new) + abs(diff) - sum(Pdi_new2); % calculate the difference that needs to be covered
                                        Pdi_new    = Pdi_new2; % the new Pdi
                                        gainUp     = Pdi_temp - Pdi_new; gainUp(Pdi_new==0) = 0; % gain that can be achieved with the remaining units
                                    end
                                    Pdi_list(index) = 0; % clear the list
                                end
                            end
                            % Calculate generator output change                           
                            [ Pgen_change ] = distributeReserves( gainUp, diff, rampUp );
                            % Check the online units have enough output with
                            % reference to the initial power generation.
                            % Otherwise increase power output of the units
                            if isnan(Pgen_change)
                                PgenUpper(Pdi_temp==0)=0;
                                gainUp = PgenUpper - Pdi_new;
                                [ Pgen_change ] = distributeReserves( gainUp, diff, rampUp );
                            end
                            % Perform generator output correction after some generators are shutdown 
                            Pdi_new = Pdi_new + Pgen_change;                           
                        end
                    % Ramp Down: Option 3
                    elseif reduceGenOption == 3
                        [ Pdi_new, Pnd_new, P_one_neg ] = reduceGenOption3( Pdi_new, Pnd_new, Pdelta, PgenUpper );
                    end
                end
            else % more load import than consumption, shutdown all res and conventional generators
                diff      = Pdelta + sum(Pdi_new);
                Pdi_new   = 0;
                Pnd_new   = 0;
                P_one_pos = 0;
                P_two_pos = 0;
                P_one_neg = 0;
                P_two_neg = 0;
                % Reduce import
                netImportSZ = netImportSZ - diff*netImportSZ/sum(netImportSZ);
            end
        end
        
%=========================================================================%
%%%%%%%% Control 2: if reserves not available or not of interest %%%%%%%%%%
%=========================================================================%
    else % Control 2
        
        % Activate the reserves
        if Pdelta > 0 % More load than generation
            if sum(P_one_pos) < Pdelta % not enough remaining capacity
                diff = Pdelta - sum(P_one_pos);% shed some load
                if diff > sum(Pload_consump) % in case difference larger
                % then consumption, due to negative slack bus generation as
                % a result of low AC power flow tolerance (Used only when the tolerance is set low!!!)
                    Pload_consump = 0;
                    diff = Pload_consump;
                else % Regular case
                    Pload_consump = Pload_consump - diff*Pload_consump./sum(Pload_consump);
                end
                dns        = dns + diff;
                powerShift = powerShift + sum(P_one_pos);
                Pdi_new    = Pdi_new + P_one_pos; % ramp up
                P_one_pos  = 0; % all remaining capacities are used
                P_one_neg  = Pdi_new;     % the negative reserves are equal to the current generation

            else % Enough reserve
                [ Pgen_change ] = distributeReserves( P_one_pos, Pdelta, rampUp ); % dispatch the reserves according to allocated amount and the ramp rates of units
                Pdi_new         = Pdi_new + Pgen_change;                 
                P_one_pos       = P_one_pos - Pgen_change;
                P_one_neg       = Pdi_new;     % the negative reserves are equal to the current generation
                powerShift      = powerShift + Pdelta;
                
            end

        elseif Pdelta < 0 %More generation than load, Pdelta is negative

            if consumptionTotal >= 0 % more load consumption than import
                if sum(Pnd) > consumptionTotal % more RES than consumption, conventional generations are shut down
                    Pdi_new   = 0;
                    Pnd_new   = consumptionTotal*Pnd/(sum(Pnd));
                    P_one_pos = 0;
                    P_one_neg = 0;
                else
                    % Ramp Down: Option 1
                    if reduceGenOption == 1 
                        if sum(P_one_neg) > abs(Pdelta) % enough ramp down capacity
                            [ Pgen_change ] = distributeReserves( P_one_neg, Pdelta, rampDown ); % dispatch the reserves according to allocated amount and the ramp rates of units
                            Pdi_new         = Pdi_new - Pgen_change; % remaining generation
                            P_one_neg       = Pdi_new;               % the negative reserves are equal to the current generation
                            powerShift      = powerShift + abs(Pdelta);

                        else % some generators have to be shut down
                            Pdi_temp = Pdi_new; % keep a temporary of the generator output
                            Pdi_new(Pdi_new > PgenLower) = PgenLower(Pdi_new > PgenLower); % reduce the power output of all units to minimum
                            Pdi_pot = Pdi_new; % keep a temporary copy of the new generator output
                            % shutdown units. The smallest units are shutdown first.
                            while sum(Pdi_new) + sum(Pnd_new) - sum(Pload_consump) - sum(netImportSZ) - aLosses + netImportMZ > 0
                                Pdi_new(Pdi_new==0)     = NaN;
                                [~, index]              = min(Pdi_new);
                                Pdi_new(isnan(Pdi_new)) = 0;
                                Pdi_new(index)          = 0;
                                P_one_pos(index)        = 0;
                                P_two_pos(index)        = 0;
                                P_one_neg(index)        = 0;
                                P_two_neg(index)        = 0;
                            end
                            %Check for the generation balance
                            diff = sum(Pdi_new) + sum(Pnd_new) - sum(Pload_consump) - sum(netImportSZ) - aLosses + netImportMZ; % the remaining amount
                            gainUp = Pdi_temp - Pdi_new; gainUp(Pdi_new==0) = 0; % estimate the gain of each generator that is not shutdown                           
                            % Return some units back if the capacity of
                            % remaining units is not enough. We do not
                            % want the unit to use the upper reserves! Note,
                            % this is not real switching on and off, just
                            % re-evaluation of units to remain in operation!
                            Pdi_pot(Pdi_new~=0) = 0; % potential units if the remaining units are not enough
                            Pdi_list = zeros(length(Pdi_new),1); % create a list of units to be switched back one
                            if sum(gainUp) < -diff % if the gain (the original unit state) is smaller than the remaining amount
                                for i = 1 : length(Pdi_pot)                                
                                    [~, index]      = max(Pdi_pot); % take the largest potential unit
                                    Pdi_list(index) = Pdi_pot(index); % add the potential unit to the list for evaluation
                                    Pdi_pot(index)  = 0; % exclude the unit from the potential units list
                                    if sum(Pdi_list) + sum(Pdi_new) < sum(Pdi_new) + abs(diff) % check if the minimum potential is smaller than the currently available
                                        Pdi_new2   = Pdi_new + Pdi_list; % a temporary new gen outputs
                                        diff       = sum(Pdi_new) + abs(diff) - sum(Pdi_new2); % calculate the difference that needs to be covered
                                        Pdi_new    = Pdi_new2; % the new Pdi
                                        gainUp     = Pdi_temp - Pdi_new; gainUp(Pdi_new==0) = 0; % gain that can be achieved with the remaining units
                                    end
                                    Pdi_list(index) = 0; %clear the list
                                end
                            end
                            % Calculate generator output change                           
                            [ Pgen_change ] = distributeReserves( gainUp, diff, rampUp );
                            % Check the online units have enough output with
                            % reference to the initial power generation.
                            % Otherwise increase power output of the units
                            if isnan(Pgen_change)
                                PgenUpper(Pdi_temp==0) = 0;
                                gainUp = PgenUpper - Pdi_new;
                                [ Pgen_change ] = distributeReserves( gainUp, diff, rampUp );
                            end
                            % Perform generator output correction after the procedure is finished 
                            Pdi_new   = Pdi_new + Pgen_change;
                            % Update the reserves
                            P_one_neg = Pdi_new; % the negative reserves are equal to the current generation
                        end
                        
                    % Ramp Down: Option 2
                    elseif reduceGenOption == 2 % the alternative method
                        if sum(Pdi_new(Pdi_new > PgenLower)) - sum(PgenLower(Pdi_new > PgenLower)) > abs(Pdelta) % enough ramp down capacity
                            gainDown = Pdi_new - PgenLower; % how much power can be reduced from each generator
                            gainDown(Pdi_new==0) = 0; % units with zero power do not participate
                            gainDown(gainDown<0) = 0; % remove possible gain from unit with negative output (slack bus units and storage)
                            [ Pgen_change ] = distributeReserves( gainDown, Pdelta, rampDown ); % dispatch the reserves according to allocated amount and the ramp rates of units
                            Pdi_new    = Pdi_new - Pgen_change; % remaining generation
                            P_one_neg  = Pdi_new;               % the negative reserves are equal to the current generation
                            powerShift = powerShift + abs(Pdelta);
                        else % some generators have to be shut down
                            Pdi_temp = Pdi_new; % keep a temporary of the generator output
                            Pdi_new(Pdi_new > PgenLower) = PgenLower(Pdi_new > PgenLower); % reduce the power output of all units to minimum
                            Pdi_pot = Pdi_new; % keep a temporary copy of the new generator output
                            % shutdown units. The smallest units are shutdown first.
                            while sum(Pdi_new) + sum(Pnd_new) - sum(Pload_consump) - sum(netImportSZ) - aLosses + netImportMZ > 0
                                Pdi_new(Pdi_new==0)     = NaN;
                                [~, index]              = min(Pdi_new);
                                Pdi_new(isnan(Pdi_new)) = 0;
                                Pdi_new(index)          = 0;
                                P_one_pos(index)        = 0;
                                P_one_neg(index)        = 0;
                            end
                            % Check for the generation balance
                            diff = sum(Pdi_new) + sum(Pnd_new) - sum(Pload_consump) - sum(netImportSZ) - aLosses + netImportMZ; % the remaining amount
                            gainUp = Pdi_temp - Pdi_new; gainUp(Pdi_new==0) = 0; % estimate the gain of each generator that is not shutdown                           
                            % Return some units back if the capacity of
                            % remaining units is not enough. We do not
                            % want the unit to use the upper reserves! Note,
                            % this is not real switching on and off, just
                            % re-evaluation of units to remain in operation!
                            Pdi_pot(Pdi_new~=0) = 0; % potential units if the remaining units are not enough
                            Pdi_list = zeros(length(Pdi_new),1); % create a list of units to be switched back one
                            if sum(gainUp) < -diff % if the gain (the original unit state) is smaller than the remaining amount
                                for i = 1 : length(Pdi_pot)                                
                                    [~, index]      = max(Pdi_pot); % take the largest potential unit
                                    Pdi_list(index) = Pdi_pot(index); % add the potential unit to the list for evaluation
                                    Pdi_pot(index)  = 0; % exclude the unit from the potential units list
                                    if sum(Pdi_list) + sum(Pdi_new) < sum(Pdi_new) + abs(diff) % check if the minimum potential is smaller than the currently available
                                        Pdi_new2   = Pdi_new + Pdi_list; % a temporary new gen outputs
                                        diff       = sum(Pdi_new) + abs(diff) - sum(Pdi_new2); % calculate the difference that needs to be covered
                                        Pdi_new    = Pdi_new2; %the new Pdi
                                        gainUp     = Pdi_temp - Pdi_new; gainUp(Pdi_new==0) = 0; % gain that can be achieved with the remaining units
                                    end
                                    Pdi_list(index) = 0; % clear the list
                                end
                            end
                            % Calculate generator output change                           
                            [ Pgen_change ] = distributeReserves( gainUp, diff, rampUp );
                            % Check the online units have enough output with
                            % reference to the initial power generation.
                            % Otherwise increase power output of the units
                            if isnan(Pgen_change)
                                PgenUpper(Pdi_temp==0) = 0;
                                gainUp = PgenUpper - Pdi_new;
                                [ Pgen_change ] = distributeReserves( gainUp, diff, rampUp );
                            end
                            % Perform generator output correction after some generators are shutdown 
                            Pdi_new   = Pdi_new + Pgen_change;
                            P_one_neg = Pdi_new; % the negative reserves are equal to the current generation
                        end
                    % Ramp Down: Option 3
                    elseif reduceGenOption == 3
                        [ Pdi_new, Pnd_new, P_one_neg ] = reduceGenOption3( Pdi_new, Pnd_new, Pdelta, PgenUpper );
                    end
                end
            else % more load import than consumption, shutdown all res and conventional generators
                diff      = Pdelta + sum(Pdi_new);
                Pdi_new   = 0;
                Pnd_new   = 0;
                P_one_pos = 0;
                P_one_neg = 0;
                % Reduce import
                netImportSZ = netImportSZ - diff*netImportSZ/sum(netImportSZ);
            end
        end
    end
    
    % Emergency dispatch may exceed procurement. Retain only unused procured
    % upward reserves for later stages below the 200 mHz threshold.
    if reservIn == 1 && resUse == 0 && Pdelta > 0
        dispatched = max(Pdi_new - Pdi,0);
        P_two_pos = max(procuredTwo - max(dispatched - procuredOne,0),0);
        P_one_pos = max(procuredOne - dispatched,0);
    end

    %% Blackout and Load update
    if sum(Pload_consump) == 0
        blackout = 1;
    end
    % Update the load
    Pload_new(busConsump) = Pload_consump;
    Pload_new(busImport)  = netImportSZ;
        
    %% Fill the mpc_island structure
    % Remove near zero elements to avoid numerical issues (matrix singularity)
    Pload_new(abs(Pload_new)<0.001) = 0;
    Pdi_new(abs(Pdi_new)<0.001)     = 0;
    Pnd_new(abs(Pnd_new)<0.001)     = 0;
    mpcIsland.bus(:,PD)             = Pload_new;    
    if isempty(mpcIsland.genDI)  ~= 1
        mpcIsland.genDI(:,PG)     = Pdi_new;
        mpcIsland.genDI(:,R1_POS) = P_one_pos;
        mpcIsland.genDI(:,R1_NEG) = P_one_neg;
        mpcIsland.genDI(:,R2_POS) = P_two_pos;
        mpcIsland.genDI(:,R2_NEG) = P_two_neg;
    end    
    if isempty(mpcIsland.genND)   ~= 1
        mpcIsland.genND(:,PG)     = Pnd_new;
    end
    
end


%% Find rows with zones that appear only ones
function [idxUnZones] = uniqueZones(bus, zone)
    
    % Extract that column
    c = bus(:, zone);
    
    % Count occurrences of each value
    [~, ~, idx] = unique(c);
    counts = accumarray(idx, 1);
    
    % Find values that appear exactly once
    idxUnZones = counts(idx) == 1;
end

%% Proportionally redistribute power given over-generation
function P = proportionalReduce(P, Pdelta, weights)

    % If there is no generation or no weights, nothing can be reduced.
    if sum(P) <= 0 || sum(weights) <= 0
        % If Pdelta is negative, but no generators exist → return zeros
        P = max(P, 0);
        return;
    end

    % Step 1: initial proportional reduction
    P = P + Pdelta * (weights / sum(weights));

    % Step 2: iterative clipping & redistribution
    max_iters = 100;
    for iter = 1 : max_iters

        neg_idx = P < 0;
        if ~any(neg_idx)
            break;  % no negatives left → done
        end

        % total over-reduction (negative)
        power_negative = sum(P(neg_idx));
        P(neg_idx) = 0;

        pos_idx = P > 0;
        if ~any(pos_idx)
            % everything is zero; nowhere to redistribute
            return;
        end

        denom = sum(P(pos_idx));
        if denom <= 0
            return;
        end

        % redistribute proportionally
        P(pos_idx) = P(pos_idx) + power_negative * (P(pos_idx) / denom);
    end
end

function [ Pdi_new, Pnd_new, P_one_neg ] = reduceGenOption3( Pdi_new, Pnd_new, Pdelta, PgenUpper )
    % First try reducing dispatchable only
    sum_di_before = sum(Pdi_new);

    if sum_di_before + Pdelta >= 0
        % Enough dispatchable generation available for reduction
        Pdi_new = proportionalReduce(Pdi_new, Pdelta, PgenUpper);
    else
        % We reduce all dispatchable to zero
        % First reduce dispatchable by full amount they can provide
        Pdi_new = proportionalReduce(Pdi_new, -sum_di_before, PgenUpper); % makes all zeros
        Pdelta_remaining = Pdelta + sum_di_before; % still negative

        % Now reduce non-dispatchable
        Pnd_new = proportionalReduce(Pnd_new, Pdelta_remaining, Pnd_new);
    end

    % Update negative reserves
    P_one_neg = Pdi_new;
end
