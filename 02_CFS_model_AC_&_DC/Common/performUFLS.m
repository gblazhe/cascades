function [ mpcIsland, blackout, frequency ] = performUFLS( mpcIsland, zoneCurrent, FC, pRatio, blackout, PG, QG, PD, ...
    DIS, ZONE, aLoadIsland, qLoadIsland, QD, PF, PT, cancLosses, areaLosses)
% PERFORMUFLS performs UFLS for the AC and DC CFS models.
% This concept is taken from SwissGrid (©Swissgrid TC 2013 – V Dezember 2013)
% NOTE: The used percentage of the total load to be shed can vary, 
%       depending on the selected amount as given in the cited document

% Inputs:
% mpcIsland         the mpc data structure of the current island
% zoneCurrent       the control zone that needs to be regulated
% pRatio            retained for call compatibility; frequency is not scaled
% FC                external MW/Hz coefficient or bounded local droop curve
% blackout          the state of the island (0 no blackout, 1 blackout)
% aLoadIsland       the active load at the island
% qLoadIsland       the reactive load at the island
% cancLosses        the losses cancellation type
% areaLosses        internal use: losses plus net exports of an AC-connected area
% the rest          mpc structure column identifiers

% Outputs:
% mpcIisland        the updated mpc data structure of the current island
% blackout          the state of the island (0 no blackout, 1 blackout)
% frequency         [bus identifier, post-UFLS frequency drop in Hz]

%% History of changes/modifications/upgrades
% When              % Who               % What
% 00.00.2018        B. Gjorgiev         Created
% 01.05.2021        A. Stankovski       Updated: Consideration of multiple control zones
% 07.11.2025        B. Gjorgiev         Updated: UFLS input made flexible via a table (default here, or given with input data)
% 13.11.2025        B. Gjorgiev         Updated: Adapted for use for both AC and DC
% 21.10.2026        B.Gjorgiev          Corrected zone row masks (assisted by Codex, Astra 6.0)
% 22.10.2026        B.Gjorgiev          Included configured HVDC losses in DC UFLS (assisted by Codex, Astra 6.0)
% 15.11.2026        B.Gjorgiev          Assessed bounded local protection before collapse (assisted by Codex, Astra 6.0)
% 16.11.2026        B.Gjorgiev          Used common AC-area frequency for all control zones (assisted by Codex, Astra 6.0)

    %% Select method
    methodUFLS = 1;
    % 1 for method one - stepwise (RECOMMENDED!)
    % 2 for method two - iterative (one can experiment with)
    methodPSHP = 1;
    % 1 for method one - shutting down PSHPs one by one
    % 2 for method two - shutting down all PSHPs at once
    
    %% Check execution type
    if nargin > 10 && ~isempty(aLoadIsland), execType = 1; else, execType = 0; end
    % AC: execType = 1
    % DC: execType = 0

    if execType == 0
        cancLosses = 0; PF = MPTool.brch.PF; PT = MPTool.brch.PT;
    end
    % Every control zone in one AC-connected area sees the same frequency.
    % The whole area is processed together by the production callers. HVDC
    % transfers remain in the balance of each separate synchronous area.
    if nargin < 17
        [~,areas] = islandFrequency(mpcIsland,FC,2-execType,cancLosses);
        if numel(areas)>1
            for i = 1:numel(areas)
                rows = areas(i).bus; gens = areas(i).gen;
                part = mpcIsland; part.bus = mpcIsland.bus(rows,:);
                part.gen = mpcIsland.gen(gens,:);
                if execType == 1
                    loads = aLoadIsland(rows); reactive = qLoadIsland(rows);
                else
                    loads = []; reactive = [];
                    [~,~,~,~,~,~,~,QD] = idx_bus;
                end
                part = performUFLS(part,zoneCurrent,FC,1,0,PG,QG,PD,DIS,ZONE, ...
                    loads,reactive,QD,PF,PT,cancLosses,areas(i).losses);
                mpcIsland.bus(rows,:) = part.bus;
                mpcIsland.gen(gens,:) = part.gen;
            end
            mpcIsland.genDI = mpcIsland.gen(mpcIsland.gen(:,DIS)==1,:);
            mpcIsland.genND = mpcIsland.gen(mpcIsland.gen(:,DIS)==0,:);
            blackout = ~any(mpcIsland.bus(:,PD)>0);
            frequency = islandFrequency(mpcIsland,FC,2-execType,cancLosses);
            return
        end
    end

    %% Read the UFLS table
    UFLStable = mpcIsland.UFLStable;
    
    %% Initialize
    % Check zones
    if zoneCurrent == 0
        PDidx = find(mpcIsland.bus(:,PD)>0); % only loads, no imports
        genZone = true(size(mpcIsland.gen,1),1);
    else
        PDidx = find(mpcIsland.bus(:,ZONE)==zoneCurrent & mpcIsland.bus(:,PD)>0); % only loads, no imports
        genZone = ismember(mpcIsland.gen(:,1), mpcIsland.bus(mpcIsland.bus(:,ZONE) == zoneCurrent, 1));
    end
    
    % Calculate loses
    if nargin >= 17
        aLosses = areaLosses;
    elseif execType == 1
        aLosses = calLoss( mpcIsland, PD, PF, PT, cancLosses ); 
    else
        aLosses = 0;
        if isfield(mpcIsland,'branch')
            aLosses = calLoss(mpcIsland, PD, MPTool.brch.PF, MPTool.brch.PT, 0, 2);
        end
    end

    % Calculate the frequency deviation
    delta_f = localDeviation(mpcIsland,aLosses,FC,pRatio);

    %%%%%%%%%%%%%%%% Apply UFLS %%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
    if isstruct(FC)
        % A saturated local droop curve may have no equilibrium before
        % protection acts. This alone does not establish a blackout.
        % Apply cumulative table steps and reassess the remaining imbalance.
        [mpcIsland,delta_f] = shutStorage(mpcIsland,delta_f,genZone, ...
            methodPSHP,aLosses,FC,pRatio,PD,PG,QG);
        if -delta_f > 1
            mpcIsland.gen(genZone & mpcIsland.gen(:,PG)<0,[PG QG]) = 0;
        end
        originalDemand = mpcIsland.bus(PDidx,PD);
        for step = 1:size(UFLStable,1)
            delta_f = localDeviation(mpcIsland,aLosses,FC,pRatio);
            if -delta_f <= UFLStable(step,1), break, end
            mpcIsland.bus(PDidx,PD) = originalDemand*UFLStable(step,3);
        end
        delta_f = localDeviation(mpcIsland,aLosses,FC,pRatio);
        if -delta_f > UFLStable(end,2)
            mpcIsland.bus(PDidx,PD) = 0;
        end
        % Surpluses proceed to the selected reduction/shutdown procedure.
        % An unbounded settled-frequency estimate is not a simulated trip
        % trajectory. A disconnected zone need not black out other zones.
        blackout = ~any(mpcIsland.bus(:,PD)>0);
    elseif methodUFLS == 1
        %% Case 1: Stepwise schema 
        % UFLS is applied in steps with fixed load shedding, with no
        % iterations performed to ensure that the frequency returns to the
        % acceptable range. Further stabilization is performed by
        % "Frequency Control"
        
        % If under frequency deviation is between 0.2 and 1 Hz, disconnect 
        % PSHPs working in pumping regime or charging batteries, if any
        [ mpcIsland, delta_f ] = shutStorage( mpcIsland, delta_f, genZone, methodPSHP, aLosses, FC, pRatio, PD, PG, QG );
        
        % Perform stepwise UFLS
        if -delta_f > 1
            mpcIsland.gen(genZone & mpcIsland.gen(:,PG)<0,[PG,QG]) = 0; % shutdown all PSHP in pumping regime
        end
        % Get the load shedding factor according to delta_f
        [shedFactor, blackout] = getShedFactor(delta_f, UFLStable, blackout);
        % Update demand 
        mpcIsland.bus(PDidx,PD) = mpcIsland.bus(PDidx,PD) * shedFactor;

    else
        %% Case 2: Iterative schema
        % Set shedding factor
        factorD = 0.95; % used to increase the shedding amount when the UFLS is repeated (for speed)

        % If under frequency deviation is between 0.2 and 1 Hz, disconnect 
        % PSHPs working in pumping regime or charging batteries, if any
        [ mpcIsland, delta_f ] = shutStorage( mpcIsland, delta_f, genZone, methodPSHP, aLosses, FC, pRatio, PD, PG, QG );
        
        % UFLS is performed until the under frequency is higher than 1 Hz
        if -delta_f > 1
            mpcIsland.gen(genZone & mpcIsland.gen(:,PG)<0,[PG,QG]) = 0; %shutdown all PSHP in pumping regime
            while -delta_f>1 && blackout==0
                % Get the load shedding factor according to delta_f
                [shedFactor, blackout] = getShedFactor(delta_f, UFLStable, blackout);
                % Update demand
                mpcIsland.bus(PDidx,PD) = mpcIsland.bus(PDidx,PD) * shedFactor * factorD;
                % Update delta_f
                delta_f = localDeviation(mpcIsland,aLosses,FC,pRatio);
                % Update factorD
                factorD = factorD^2;
            end
        end
    end
    % The supplied UFLS table is input data. This calculation does not
    % simulate relay delays or the transient frequency trajectory.
    
    % Update the generator structure
    mpcIsland.genDI = mpcIsland.gen(mpcIsland.gen(:,DIS)==1,:);
    mpcIsland.genND = mpcIsland.gen(mpcIsland.gen(:,DIS)==0,:);

    % Update the reactive power
    if execType == 1
        aLoad_ratio = mpcIsland.bus(:,PD)./aLoadIsland; % active load ratio
        aLoad_ratio(isnan(aLoad_ratio)) = 1;            % remove NaN elements
        mpcIsland.bus(:,QD) = qLoadIsland .* aLoad_ratio;
    end
    if nargout > 2
        frequency = islandFrequency(mpcIsland,FC,2-execType,cancLosses);
    end
end

%%%%%%%%%%%%%%%%%%%%%%%%%% Support functions %%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
% Shutdown PSHPs working in pumping regime or chagrining batteries, if any
function [ mpcIsland, delta_f ] = shutStorage( mpcIsland, delta_f, genZone, methodPSHP, aLosses, FC, pRatio, PD, PG, QG )
    if -delta_f>0.2 && -delta_f<= 1 && any(mpcIsland.gen(genZone,PG)<0)
        % NOTE: The same lines of code are valid for
        %       other sources that can operate in
        %       charging/discharging regime, e.g. batteries
        if methodPSHP == 1
            % Option 1: shut down PSHP units one by one,
            %           i.e., the smallest remaining PSHP unit working 
            %           in a pumping regime
            while -delta_f > 0.2
                % Identify generators in the zone with negative active power
                negIdx = find(genZone & (mpcIsland.gen(:, PG) < 0));
                
                % If no negative gens, brake
                if isempty(negIdx)
                    % No more negative generators to shut down
                    break
                end
            
                % Sort them from smallest (closest to 0) negative to largest negative
                [~, order] = sort(mpcIsland.gen(negIdx, PG), 'descend');
                idxToShut = negIdx(order(1));   % index of next generator to shut down
            
                % Shut down selected generator
                mpcIsland.gen(idxToShut, [PG, QG]) = 0;
            
                % Recalculate frequency deviation
                delta_f = localDeviation(mpcIsland,aLosses,FC,pRatio);
            end
        else
            % Option 2: shut down all PSHP units at once
            %           working in a pumping regime. For Speed!!!
            % Identify generators in the zone with negative active power
            negIdx = find(genZone & (mpcIsland.gen(:, PG) < 0));
            % Shut down the identified generators
            mpcIsland.gen(negIdx,[PG,QG]) = 0;
            % Recalculate frequency deviation
            delta_f = localDeviation(mpcIsland,aLosses,FC,pRatio);
        end
    end
end

% A function that obtains the needed load shedding factor (shed_factor)  
% given a frequency deviation (delta_f). 
function [shedFactor, blackout] = getShedFactor(delta_f, UFLS_table, blackout)
%GETSHEDFACTOR  Returns the load-shedding factor and blackout flag 
%   based on the given frequency deviation and UFLS step table.
%
%   Inputs:
%       delta_f     - scalar frequency deviation (Hz)
%       UFLS_table  - [lower_limit upper_limit shed_factor] matrix
%       blackout    - boolean flag (1 if blackout condition met)
%
%   Outputs:
%       shed_factor - load-shedding multiplier (0–1)
%       blackout    - boolean flag (1 if blackout condition met)

    shedFactor = 1;   % default (no shedding)

    % Find matching UFLS range
    idx = find(-delta_f > UFLS_table(:,1) & -delta_f <= UFLS_table(:,2), 1);

    if ~isempty(idx)
        shedFactor = UFLS_table(idx,3);
    elseif -delta_f > UFLS_table(end,2) || delta_f > 1.5
        % Beyond the highest shedding step or over-frequency condition
        shedFactor = 0;
        blackout = 1;
    end
end

function deviation = localDeviation(mpc,losses,FC,~)
    if isstruct(FC)
        FC = frequencyCharacteristic(mpc,FC.f0,FC.dampingPct);
    end
    deviation = -frequencyDeviation(sum(mpc.bus(:,3))+losses-sum(mpc.gen(:,2)),FC);
end
