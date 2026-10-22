function [ mpcIslandTemp, dnsTemp, rvrTotalTemp, ocResults ] = overloadCorrectionDC( mpcIslandTemp,...
    ocZones, delta_p, FC, dns, rvrTotal, reservIn, opfSolver, BUS_I, GEN_BUS, ZONE, PD, PG,...
    PMAX, PMIN, DIS, R1_POS, R1_NEG, R2_POS, R2_NEG )
% OVERLOADCORRECTIONDC performs reserves dispatch in the event of line
% overloads caused by automatic frequency control (AFC)
% - Andrej Stankovski, 2021
%==========================================================================
% Generation units in the system are re-dispatched using DC optimal power flow 
% (DC OPF)in order to eliminate the power disbalance, while satisfying the
% line constraints. If DC OPF fails to solve the system, load shedding is performed
% in 5 steps, proportional to the power disbalance (20% of delta_p per step),
% until the system is solved. The outcome of this procedure is given as an output
% (ocResults). If the system could not be solved after load shedding, the original 
% solution after automatic frequency control is used.
% The generation boundaries are set based on the method utilized:
%==========================================================================
% Method 1: If reserve procurement is available and of interest
% 1) If primary + secondary (P1) reserves are sufficient for the increased demand,
% generator boundaries are set between the current generation level (PG) and
% the fully dispatched P1 reserves (PG + P1).
% 2) If P1 is not sufficient for the increased demand, P1 is fully dispatched and 
% tertiary reserves (P2) are used. Generator boundaries are set between the
% fully dispatched primary + secondary (PG + P1) and tertiary reserves (PG + P1 + P2).
% 
% The remaining available reserves are calculated after a successful redispatch.
%==========================================================================
% Method 2: If reserve procurement is NOT available or of no interest
% The generator boundaries are set between the current generation (PG)and the
% maximum capacity of the units (PMAX). 
% The remaining available reserves are calculated after a successful redispatch.
%==========================================================================

% Inputs:
% mpcIslandTemp     the mpc data structure of the current island
% ocZones           control zones which need to be optimized
% delta_p           the power disbalance between load and generation
% FC                the speed droop
% dns               the dns (initial value)
% rvrTotal          the amount of reserves used/shifted(initial value)
% reservIn          the reserve type - which sets the control strategy
% opfSolver         the DC OPF solver settings

% Outputs:          
% mpcIslandTemp     the updated mpc data structure of the current island
% dnsTemp           the dns after system redispatch
% rvrTotalTemp      the amount of reserves used/shifted after the redispatch
% ocResults         marker indicating if the procedure was successful

%% History of changes/modifications/upgrades
% When              % Who                     % What
% 22.04.2021        A. Stankovski             Created
% 18.06.2021        A. Stankovski             Updated: Consider the effects of multiple control zones
% 22.10.2026        B. Gjorgiev               Corrected zonal masks, reserve accounting and emergency carryover (assisted by Codex, Astra 6.0)

    %% Identify which control zones should be optimized
    if ocZones(1,1) == 0 % Coordinated operation, whole area should be optimized
        genZoneDI = ones(size(mpcIslandTemp.gen,1),1);
        loadZone  = ones(size(mpcIslandTemp.bus,1),1);
    else % Individual operation, specific zones should be optimized
        genZoneDI = zeros(size(mpcIslandTemp.gen,1),1);
        loadZone  = zeros(size(mpcIslandTemp.bus,1),1);
        % Find the correct zones
        for i = 1 : size(ocZones,1) % Cycle through the zones
            if ocZones(i,2) > 0
                % Correct generation units (all generators)
                genZoneDITemp = ismember(mpcIslandTemp.gen(:,GEN_BUS), mpcIslandTemp.bus(mpcIslandTemp.bus(:,ZONE) == ocZones(i,1), BUS_I));
                genZoneDI = genZoneDI + genZoneDITemp;
                % Correct loads
                loadZoneTemp  = mpcIslandTemp.bus(:,ZONE) == ocZones(i,1);
                loadZone  = loadZone + loadZoneTemp;
            end   
        end
    end
    % Convert to logical
    genZoneDI = logical(genZoneDI);
    loadZone  = logical(loadZone);
    % Find only dispatchable generators
    genZoneDI = logical(genZoneDI .* mpcIslandTemp.gen(:,DIS)==1);
 
    %% Initiate
    % Assigning the dispatchable generation variables based on the input  
    if isempty(mpcIslandTemp.genDI) ~= 1
        Pgen      = mpcIslandTemp.gen(:,PG);
        PgenUpper = mpcIslandTemp.gen(:,PMAX);
        PgenLower = mpcIslandTemp.gen(:,PMIN);
        P_one_pos = mpcIslandTemp.gen(:,R1_POS);
        P_two_pos = mpcIslandTemp.gen(:,R2_POS);
        P_one_neg = mpcIslandTemp.gen(:,R1_NEG);
        P_two_neg = mpcIslandTemp.gen(:,R2_NEG);
    else % If dispatchable units are not separately provided
        Pgen      = 0;
        PgenUpper = 0;
        PgenLower = 0;
        P_one_pos = 0;
        P_two_pos = 0;
        P_one_neg = 0;
        P_two_neg = 0;
    end

    % Assigning the load variables
    bus_consump = loadZone & mpcIslandTemp.bus(:,PD) > 0;
    Pload_consump = mpcIslandTemp.bus(bus_consump,PD);
    
    % Assigning additional variables needed
    Pgen_new = Pgen;
    Pload_consump_new = Pload_consump;
    P_one_pos_new = P_one_pos;
    P_two_pos_new = P_two_pos;
        
    % Assigning the values of the outputs
    ocResults = 0; % Marker showing if the solver was successful
    dnsTemp = dns;
    rvrTotalTemp = rvrTotal;
    
    % Reserve procurement will be used for events in which the frequency deviation is
    % bellow 200 mHz. According to ENTSO-E, for deviations above 200mHz all
    % available reserves will be used, ignoring the fact they are primary, secondary
    % or tertiary reserves.
    delta_f = delta_p/FC;
    if abs(delta_f) < 0.2
        resUse = 1;
    else
        resUse = 0;
    end
    
    %% Solving the load/generation power mismatch  
    %=========================================================================%
    %%%%%%%%%%%% Method 1: if reserve procurement available and of interest %%%%%
    %=========================================================================%
    
    if reservIn==1 && resUse == 1 % Method 1
        % Assigning the generation constraints for AC OPF in the mpc structure
        if sum(P_one_pos(genZoneDI)) > delta_p % More selected P1 reserves than load difference
            mpcIslandTemp.gen(genZoneDI,PMIN) = Pgen(genZoneDI); % Dispatch from current gen values, unless they are lower than the minimum      
            mpcIslandTemp.gen(mpcIslandTemp.gen(:,PMIN) < PgenLower, PMIN) = PgenLower(mpcIslandTemp.gen(:,PMIN) < PgenLower);
            
            mpcIslandTemp.gen(genZoneDI,PMAX) = Pgen(genZoneDI) + P_one_pos(genZoneDI); % Dispatch only until P1 reserves are expended
            
            mpcIslandTemp.gen(genZoneDI == 0,PMIN) = Pgen(genZoneDI == 0); % Gen in zones which do not need to be optimized
            mpcIslandTemp.gen(genZoneDI == 0,PMAX) = Pgen(genZoneDI == 0);
            
        else % P1 reserves are not sufficient
            mpcIslandTemp.gen(genZoneDI,PMIN) = Pgen(genZoneDI) + P_one_pos(genZoneDI); % Dispatch from current + P1 res. values 
            mpcIslandTemp.gen(mpcIslandTemp.gen(:,PMIN) < PgenLower, PMIN) = PgenLower(mpcIslandTemp.gen(:,PMIN) < PgenLower);
            
            mpcIslandTemp.gen(genZoneDI,PMAX) = Pgen(genZoneDI) + P_one_pos(genZoneDI) + P_two_pos(genZoneDI); % Dispatch until all reserves are expended
            
            mpcIslandTemp.gen(genZoneDI == 0,PMIN) = Pgen(genZoneDI == 0); % Gen in zones which do not need to be optimized
            mpcIslandTemp.gen(genZoneDI == 0,PMAX) = Pgen(genZoneDI == 0);
            
            delta_p = delta_p - sum(P_one_pos(genZoneDI)); % Updating the power disbalance after P1 are dispatched
            rvrTotalTemp = rvrTotalTemp + sum(P_one_pos(genZoneDI)); % Updating the reserves dispatched
            P_one_pos(genZoneDI) = 0; % All P1 reserves are expended
        end
        
        % Run DC OPF to solve the system
        DC_results = MPTool.runDcOPF(mpcIslandTemp, mpoption(opfSolver,'VERBOSE', 0, 'OUT_ALL',0));
        % If DC OPF fails to converge, load shedding is performed until it converges
        if ~DC_results.success               
            for i=1:5 % Performing load shedding in a maximum of 5 steps until delta_p = 0
                Pload_consump_new = Pload_consump_new - (delta_p/5) * Pload_consump./sum(Pload_consump);
                % Updating the new values of the loads 
                mpcIslandTemp.bus(bus_consump,PD) = Pload_consump_new;                          
                % Run DC OPF
                DC_results = MPTool.runDcOPF(mpcIslandTemp, mpoption(opfSolver,'VERBOSE', 0, 'OUT_ALL',0));
                
                if DC_results.success
                    ocResults = 1; % Updating the marker
                    break;
                end        
            end
        else % DC OPF is successful
            ocResults = 1;
        end
        
        % If the system is solved, the value of the structure and reserves are updated
        if ocResults == 1
            mpcIslandTemp = DC_results; % Updating the structure
            dnsTemp = dnsTemp + (sum(Pload_consump) - sum(Pload_consump_new)); % Updating DNS
            Pgen_new = mpcIslandTemp.gen(:,PG);
            % Updating the reserves
            if sum(P_one_pos(genZoneDI)) == 0 % P1 is expended
                P_two_pos_new(genZoneDI) = mpcIslandTemp.gen(genZoneDI,PMAX) - Pgen_new(genZoneDI); % Remaining procured P2
                rvrTotalTemp = rvrTotalTemp + sum(P_two_pos(genZoneDI)) - sum(P_two_pos_new(genZoneDI)); % Updating the reserves dispatched
                P_two_pos(genZoneDI) = P_two_pos_new(genZoneDI);
            else % P1 is sufficient to supply the demand
                P_one_pos_new(genZoneDI) = mpcIslandTemp.gen(genZoneDI,PMAX) - Pgen_new(genZoneDI); % Remaining procured P1
                rvrTotalTemp = rvrTotalTemp + sum(P_one_pos(genZoneDI)) - sum(P_one_pos_new(genZoneDI));
                P_one_pos(genZoneDI) = P_one_pos_new(genZoneDI); % Updating the primary + secondary reserves
            end
        end
        
    %=========================================================================%
    %%%%%%%%%% Method 2: if reserves not available or not of interest %%%%%%%%%%
    %=========================================================================%    
    else % Method 2
        % Assigning the generation constraints for AC OPF in the mpc structure    
        mpcIslandTemp.gen(genZoneDI,PMIN) = Pgen(genZoneDI); % Dispatch from current generation values unless they are lower than the minimum      
        mpcIslandTemp.gen(mpcIslandTemp.gen(:,PMIN) < PgenLower, PMIN) = PgenLower(mpcIslandTemp.gen(:,PMIN) < PgenLower);
        
        mpcIslandTemp.gen(genZoneDI == 0,PMIN) = Pgen(genZoneDI == 0); % Gen in zones which do not need to be optimized
        mpcIslandTemp.gen(genZoneDI == 0,PMAX) = Pgen(genZoneDI == 0);
        
        % Run DC OPF to solve the system
        DC_results = MPTool.runDcOPF(mpcIslandTemp, mpoption(opfSolver,'VERBOSE', 0, 'OUT_ALL',0));
        % If DC OPF fails to converge, load shedding is performed until it converges
        if ~DC_results.success
            for i = 1 : 5 % Performing load shedding in a maximum of 5 steps until delta_p = 0
                Pload_consump_new = Pload_consump_new - (delta_p/5) * Pload_consump./sum(Pload_consump);
                % Updating the new values of the loads
                mpcIslandTemp.bus(bus_consump,PD) = Pload_consump_new;
                % Run DC OPF 
                DC_results = MPTool.runDcOPF(mpcIslandTemp, mpoption(opfSolver,'VERBOSE', 0, 'OUT_ALL',0));
                    
                if DC_results.success    
                    ocResults = 1; % Updating the marker
                    break;
                end
            end
        else % DC OPF is successful
            ocResults = 1;
        end
        
        % If the system is solved, the value of the structure and reserves are updated
        if ocResults == 1   
            mpcIslandTemp = DC_results; % Updating the structure
            dnsTemp = dnsTemp + (sum(Pload_consump) - sum(Pload_consump_new)); % Updating DNS
            Pgen_new = mpcIslandTemp.gen(:,PG);
            % Updating the reserves
            if reservIn == 1
                % Keep procurement distinct from emergency physical headroom.
                dispatched = max(Pgen_new(genZoneDI) - Pgen(genZoneDI),0);
                P_two_pos(genZoneDI) = max(P_two_pos(genZoneDI) - max(dispatched - P_one_pos(genZoneDI),0),0);
                P_one_pos_new(genZoneDI) = max(P_one_pos(genZoneDI) - dispatched,0);
            else
                P_one_pos_new(genZoneDI) = PgenUpper(genZoneDI) - Pgen_new(genZoneDI);
            end
            P_one_neg(genZoneDI) = Pgen_new(genZoneDI); % Updated negative reserves
            rvrTotalTemp = rvrTotalTemp + sum(Pgen_new(genZoneDI) - Pgen(genZoneDI)); % Actual dispatch, including unprocured headroom
            P_one_pos(genZoneDI) = P_one_pos_new(genZoneDI); % Updated positive reserves
        end
    end
    
    %% Updating the structure
    % Remove near zero elements to avoid matrix singularity
    Pload_consump_new(abs(Pload_consump_new)<0.001) = 0;
    Pgen_new(abs(Pgen_new)<0.001)                   = 0;
    P_one_pos(abs(P_one_pos)<0.001)                 = 0;
    P_two_pos(abs(P_two_pos)<0.001)                 = 0;
    P_one_neg(abs(P_one_neg)<0.001)                 = 0;
    P_two_neg(abs(P_two_neg)<0.001)                 = 0;
    
    % Updating the mpcIsland structure
    mpcIslandTemp.bus(bus_consump,PD)   = Pload_consump_new;
    mpcIslandTemp.gen(genZoneDI,PG)     = Pgen_new (genZoneDI);
    mpcIslandTemp.gen(:, PMAX)          = PgenUpper;
    mpcIslandTemp.gen(:, PMIN)          = PgenLower;
    mpcIslandTemp.gen(genZoneDI,R1_POS) = P_one_pos(genZoneDI);
    mpcIslandTemp.gen(genZoneDI,R2_POS) = P_two_pos(genZoneDI);
    mpcIslandTemp.gen(genZoneDI,R1_NEG) = P_one_neg(genZoneDI);
    mpcIslandTemp.gen(genZoneDI,R2_NEG) = P_two_neg(genZoneDI);
    
    % Updating the dispatchable and non-dispatchable units
    mpcIslandTemp.genDI(:,[PG,R1_POS:R2_NEG]) = mpcIslandTemp.gen(mpcIslandTemp.gen(:,DIS)==1,[PG,R1_POS:R2_NEG]);
    mpcIslandTemp.genND(:,PG) = mpcIslandTemp.gen(mpcIslandTemp.gen(:,DIS)==0,PG);
    
end
