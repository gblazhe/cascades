function [ data, cp ] = updateStructs( data, cp )
% UPDATESTRUCTS updates/repairs the input data structure and the
% input data parameters structure based on the simulation model/method
% selection.

% Inputs:
% data          a data structure containing all system data including the power dispatch if it exists
% cp            the algorithm control parameters

% Outputs:
% data          the updated data structure containing all system data including the power dispatch if it exists
% cp            the updated control parameter structure

%% History of changes/modifications/upgrades
% When              % Who               % What
% 05.07.2019        B. Gjorgiev         Created / based on the createDS.m
% 05.07.2023        B. Gjorgiev         Updated with branch rating adjustment for OPF
% 09.07.2023        B. Gjorgiev         Updated with branch rating adjustment for OPF
% 00.05.2025        B. Akbari           Updated for branch/rating updating considering DC lines
% 25.10.2025        B. Gjorgiev         Updated for test-mode runs
% 18.12.2025        B. Gjorgiev         Updated for catching zone index inadequacy 
% 29.07.2026        B. Gjorgiev         Corrected the vulnerability search bounds and validation
% 22.10.2026        B. Gjorgiev         Included the fourth branch-probability calibration bound (assisted by Codex, Astra 6.0)

    %% Run variable index descriptions 
    defineConstants; %from Matpower, modified for this algorithm
    
    %% Check for the reserves availability and type
    if cp.reservIn == 1
        if cp.combReservs == 0
            requiredReserveFields = {'Rtwo_pos', 'Rtwo_neg', 'Rthr_pos', 'Rthr_neg'};
        else
            requiredReserveFields = {'Rone_pos', 'Rone_neg', 'Rtwo_pos', ...
                'Rtwo_neg', 'Rthr_pos', 'Rthr_neg'};
        end
        if ~all(isfield(data.reserves, requiredReserveFields))
            cp.reservIn = 0; % perform correction
            disp('NOTE: Required power reserve data is missing, thus the reserves input type is changed to 0 (cp.reservIn = 0)')
            disp('      The remaining power from all dispatchable units will be used as a reserve!')
        end
    end
    
    %% Check the input for the Test Run of the CFS models
    if isfield(cp, 'assignSR') 
        if ~isfield(cp, 'dispRe') || cp.dispRe ~= 0
            cp.dispRe = 3;  % use the detailed display mode unless explicitly disabled
        end
        cp.parall = 0;  % turn off parallelization
        cp.Ref    = []; % no reference results
        if numel(cp.contBranchList) ~= numel(cp.simHours) || ...
                numel(cp.contGenList) ~= numel(cp.simHours) || ...
                numel(cp.contGenListDer) ~= numel(cp.simHours)
            error('ERROR: The number of branch, generator, and generator-derating contingency lists must match the number of hours!')
        end
        
        % Check if the number branch contingency sets per hour (cell) are the same
        if ~isscalar(unique(cellfun(@numel, cp.contBranchList)))
            error('ERROR: The number of branch contingency sets at each hour is different. It must be the same!')
        end
        
        % Check if the number generator contingency sets per hour (cell) are the same
        if ~isscalar(unique(cellfun(@numel, cp.contGenList)))
            error('ERROR: The number of generetor contingency sets at each hour is different. It must be the same!')
        end
        
        % Check the generator-derating format and contingency counts
        if any(cellfun(@(cont) size(cont,1) ~= 2, cp.contGenListDer))
            error('ERROR: Each generator-derating contingency list must contain one row of generator indices and one row of derating levels!')
        end
        branchContingencyCount = cellfun(@numel, cp.contBranchList);
        genContingencyCount = cellfun(@numel, cp.contGenList);
        genDeratingContingencyCount = cellfun(@(cont) size(cont,2), cp.contGenListDer);
        if any(branchContingencyCount(:) ~= genContingencyCount(:)) || ...
                any(branchContingencyCount(:) ~= genDeratingContingencyCount(:))
            error('ERROR: The number of branch, generator, and generator-derating contingency sets must match at each hour!')
        end

        % Check if the selected contingencies are existing lines
        conCel = {cat(1, cp.contBranchList{1,1}{:})};
        maxCon = max(cell2mat(conCel));
        if maxCon > size(data.branch,1)
            error('ERROR: Some of the selected contingencies has an index higher the the number of lines! Select existing lines as contingencies and try again.')
        end 

        % Get the branch probability list
        if ~isfield(cp, 'failBranchParams');  cp.failBranchParams = [];  end
        [ cp.bfpList ] = setBranchProbabilityList( data.bus, data.branch, cp.bfp, cp.failBranchParams, cp.contBranchSel, ZONE );
    
        % Get the gen probability lists
        if ~isfield(cp, 'failGenParams');  cp.failGenParams = [];  end
        [gfpSize, gdpSize, gfpSizeType, gdpSizeType, genSizes, ~, ~, genTypes] = genProbSetup(cp.failGenParams, cp.contGenSel);
        [ cp.gfpList, cp.gdpList ] = setGeneratorProbabilityList( data.gen, cp.gfp, cp.gfpDer, ...
            gfpSize, gdpSize, gfpSizeType, gdpSizeType, genSizes, cp.contGenSel, genTypes );

        % Check selected zones
        if ~isempty(cp.zones)
            allZones = unique(data.bus(:,ZONE));
            if ~all(ismember(cp.zones,allZones))
                cp.zones = allZones;
                disp('NOTE: Some or all of the provided zone numbers are incorrect! ')
                disp('      The zones are changed to all zones!')
            end
        else
            cp.zones = unique(data.bus(:,ZONE));
        end
        
        % Store the number of hours
        cp.nH = length(cp.simHours);
        % Store the number of contingencies per hour
        cp.nC = length(cp.contBranchList{1});
    end
    
    %% Correct the expansion type
    if cp.selMethod == 1 && cp.expMethod == 2 && cp.expType ~= 1
        cp.expType = 1;
        disp('NOTE: With selMethod = 1 and expMethod = 2, the expType can only be equal to 1. ') 
        disp('      Therefore, the current selection is modified to 1!')
    end
    
    %% Update the candidate branch size
    if cp.selMethod == 1
        if cp.expType ~= 2
            cp.candNum = size(data.branch,1);
        else
            cp.candNum = size(data.branchCand,1);
        end
        % check maximum lines to upgrade/build vs maximum existing/potential lines
        if cp.maxConnect > cp.candNum
            error('ERROR: The number of lines to be upgraded/built is higher than the number of of lines in the system or candidate lines!')
        end
    end
    
    %% Update the OPF flag
    if cp.btrOPF == 1 && cp.branTripType > 0
        cp.btrOPF = 0;
        disp('NOTE: You have selected stochastic branch disconnection in which case the OPF should respect the unmodified line ratings.')
        disp('      Therefore, the cp.btrOPF is changed to 0!') 
    end
    
    %%  Check/Load UFLS data
    % Check and if available use the provided UFLS table. 
    % If the data does not have an table table, uses the default data.
    if ~isfield(data, 'UFLStable')
        data.UFLStable = typicalValues.uflsValues;
    end
    
    %% Check/Load power restoration stats
    % Check and if available use the provided power restoration table. 
    % If the data does not have an table table, uses the default data.
    if ~isfield(data,'restorationTime')
        data.restorationTime = typicalValues.restorationTime;
    end

    %% Update the branch tripping threshold(s)
    % Keep a copy of the original ratings
    data.adjustedRating = data.branch;
    % Update ratings
    % When no branch tripping threshold coefficient is assigned
    if isempty(cp.btr) && cp.selMethod ~= 2
        cp.btr = 1;
        disp('NOTE: The branch tripping threshold (cp.btr) is empty!')
        disp('      The default value of 1 is assigned.')
        
    % When a single branch tripping threshold is assigned
    elseif isscalar(cp.btr) && cp.selMethod ~= 2
        data = updateRatings(data, cp);
        
    % When multiple branch tripping thresholds are assigned (one per voltage level)
    elseif length(cp.btr) > 1 && cp.selMethod ~= 2
        [cp, btr] = updateTrippingThreshold(data, cp);
        data = updateRatings(data, cp, btr);
    
    % When model calibration is performed with a single branch threshold coefficient    
    elseif isscalar(cp.btr) && cp.selMethod == 2
        % Check and correct the boundaries size
        if size(cp.btrb,1) ~= 1
           cp.btrb = cp.btrb(1,:);
           disp('NOTE: The number of thresholds (cp.btr) id equal to one, ')
           disp('      while the number of bounds for these thresholds is larger than one.')
           disp('      A correction is performed, i.e., the number of bounds is reduced to one.')
        end
        
    % When model calibration is performed with multiple branch threshold coefficients
    elseif length(cp.btr) ~= 1 && cp.selMethod == 2
        cp = updateTrippingThreshold(data, cp);
        
        % Assign branch threshold boundaries for each voltage level
        if size(cp.btrb,1) == 1
            cp.btrb = repmat(cp.btrb,length(cp.bvNR),1);
            if length(cp.bvNR) > 1
                disp('NOTE: Becuase only one threshold bound (cp.btrb) is given.')
                disp('      The same bound is used for all voltage levels.')
            end
        elseif length(cp.bvNR) ~= size(cp.btrb,1)
            cp.btrb = repmat(cp.btrb(1,:),length(cp.bvNR),1);
            disp('NOTE: The number of threshold bounds (cp.btrb) is not the same as the number of voltage levels.')
            disp('      A correction is performed, i.e., the first bound is used for all voltage levels.')
        end
    end
    
    %% Update branch failure probabilities
    % If the number of failure probabilities is different then the number of bounds
    if cp.selMethod == 2 && cp.calPar ~= 1 && isscalar(cp.bfp)
        if size(cp.bfpb,1) ~= 1
            cp.bfpb = cp.bfpb(1,:);
            disp('NOTE: The number of failure probabilities (bfpb) is equal to one, ')
            disp('      while the number of bounds for these thresholds is larger than one.')
            disp('      A setting correction is performed, i.e., the number of bounds is reduced to one.')
        end
    elseif cp.selMethod == 2 && cp.calPar ~= 1 && ismember(numel(cp.bfp),[3 4])
        if size(cp.bfpb,1) ~= numel(cp.bfp)
            cp.bfpb = repmat(cp.bfpb(1,:),length(cp.bfp),1);
            disp('NOTE: The number of probability bounds differs from the number of branch failure probabilities.')
            disp('      A setting correction is performed, i.e., the first bound is used for all probabilities.')
        end        
    end
    
    %% Check the line rating data and assign seasonal ratings
    % RATE_A - Winter branch rating
    % RATE_B - Spring/Fall branch rating
    % RATE_C - Summer branch rating
    
    % Get branch type
    isDc = MPTool.getBranchType(data.branch);
    
    % Check if any AC branch rating (RATE_A) is zero
    if any(data.branch(~isDc,RATE_A)==0)
        disp('Warning: There are line ratings (RATE_A) with zero values.')
        disp('The results will be unreliable as Cascades assumes zero ratings while MATPOWER assumes unlimited ratings.')
    end
    
    % Check if RATE_B and RATE_C data exist
    if cp.seasonalRateType ~= 0 && all(data.branch(:,RATE_B)==0)
        disp('NOTE: Spring/Fall line rating data does not exist!')
    end
    if cp.seasonalRateType ~= 0 && all(data.branch(:,RATE_C)==0)
        disp('NOTE: Summer line rating data does not exist!')
    end
    if cp.seasonalRateType ~= 0 && (all(data.branch(:,RATE_B)==0) || all(data.branch(:,RATE_C)==0))
        disp('NOTE: Therefore, the seasonal rating type is changed to zero (cp.seasonalRateType = 0)')
        cp.seasonalRateType = 0;
    end
    
    % Check if rating data is the same
    if cp.seasonalRateType ~= 0 && all(data.branch(:,RATE_A)==data.branch(:,RATE_B))
        disp('NOTE: The Winter line rating data is the same as the Spring/Fall data!')
    end
    if cp.seasonalRateType ~= 0 && all(data.branch(:,RATE_A)==data.branch(:,RATE_C))
        disp('NOTE: The Winter line rating data is the same as the Summer data!')
    end
    if cp.seasonalRateType ~= 0 && (all(data.branch(:,RATE_A)==data.branch(:,RATE_B)) && all(data.branch(:,RATE_A)==data.branch(:,RATE_C)))
        disp('NOTE: Therefore, the seasonal rating type is changed to zero (cp.seasonalRateType = 0)')
        cp.seasonalRateType = 0;
    end
    
    % Assign seasonal rate type
    rateType = zeros(1,length(cp.simHours));
    if cp.seasonalRateType ~= 0
        % Get start/end date of seasons
        [ winterHours, springHours, summerHours, fallHours ] = seasonDates();

        for i = 1 : length(cp.simHours)
            if cp.simHours(i) >= winterHours(1) || cp.simHours(i) <= winterHours(2)
                rateType(i) = 6; % RATE_A in the Matpower format. Here we reserve it for the the Winter branch rating. 
            elseif (cp.simHours(i) >= springHours(1) && cp.simHours(i) <= springHours(2)) || (cp.simHours(i) >= fallHours(1) && cp.simHours(i) <= fallHours(2))
                rateType(i) = 7; % RATE_B in the Matpower format. Here we reserve it for the the Spring/Fall branch rating. 
            elseif cp.simHours(i) >= summerHours(1) && cp.simHours(i) <= summerHours(2)
                rateType(i) = 8; % RATE_C in the Matpower format. Here we reserve it for the the Summer branch rating. 
            end
        end
    else
        % Single line rating type (RATE_A) for all seasons
        rateType = rateType + RATE_A; % RATE_A in the Matpower format. Here we reserve it for the the Winter branch rating.
    end
    cp.rateType = rateType; % Add the branch rating type to the cp structure
    
    %% Set up bounds for the decision variables (for the optimization operators)
    switch cp.selMethod
        % Set the calibration bounds
        case 1
            bounds = [0 cp.maxLines];
            cp.bounds = repmat(bounds,size(data.branch,1),1);
            
        % Set line rating boundaries
        case 2
            if cp.calPar == 1 
                cp.bounds = cp.btrb; %only branch thresholds
            elseif cp.calPar == 2
                cp.bounds = cp.bfpb; %only branch failure probability
            else
                cp.bounds = [cp.btrb; cp.bfpb]; %both
            end
            
        % Set the line number bounds
        case 3
            branch     = data.branch; 
            bus        = data.bus;
            [fromBusExists,fromBusIdx] = ismember(branch(:,F_BUS),bus(:,BUS_I));
            [toBusExists,toBusIdx] = ismember(branch(:,T_BUS),bus(:,BUS_I));
            if ~all(fromBusExists) || ~all(toBusExists)
                error('Cascades:InvalidVulnerabilityBranchEndpoint', ...
                    'Every branch endpoint must identify a bus in data.bus(:,BUS_I).')
            end
            idxBrMD = find(ismember(bus(fromBusIdx,ZONE),cp.zones) | ...
                ismember(bus(toBusIdx,ZONE),cp.zones)); % branches with at least one endpoint in the selected zones
            if ~isfield(cp,'searCon') || ~isnumeric(cp.searCon) || ~isreal(cp.searCon) || ~isscalar(cp.searCon) || ...
                    ~isfinite(cp.searCon) || cp.searCon < 1 || cp.searCon ~= round(cp.searCon)
                error('Cascades:InvalidVulnerabilityContingencyCount', ...
                    'The number of contingencies to search for (cp.searCon) must be a positive integer.')
            end
            if cp.searCon > numel(idxBrMD)
                error('Cascades:InsufficientVulnerabilityCandidates', ...
                    'The requested %d contingencies exceed the %d branches eligible in the selected zones.', cp.searCon, numel(idxBrMD))
            end
            bounds     = [0.51 length(idxBrMD)+0.49];
            cp.bounds  = repmat(bounds,cp.searCon,1);
            cp.idxBrMD = idxBrMD;
            
    end
    
    %% Adjust parameters for the vulnerability analyses (max DNS search)
    if cp.selMethod == 3  
        cp.dnsResType = 2;  % Always represent the DNS output in MW
        cp.narMDNS    = []; % To avoid execution of the distributions difference when max DNS search method is used
    end
            
    %% Additional warnings and input corrections
    % Parallelization
    if cp.parall == 3 && isfield(cp, 'selMethod') && isfield(cp, 'expMethod') ...
            && cp.selMethod == 1 && cp.expMethod == 2
        cp.parall = 2; % correct parallelization selection
        disp('NOTE: Inapropriate parallelization selection, thus corrected to 1.')
    end
    
    % Branch parameters and branch cost data
    if cp.selMethod == 1 && cp.expMethod == 1
        COST = MPTool.brch.COST;
        if size(data.branch,2) >= COST && (any(data.branch(:,COST)<0) || any(data.branch(:,COST)==0))
            error('ERROR: The branch cost data is not complete, some elements have zero costs or negative values. Correct the costs and try again!')
        end
        if strcmp(cp.SOA, 'NSGAII') && size(data.branch,2) < COST && cp.expMethod == 1
            error('ERROR: No branch cost data is available! Add data or run the expansion planning as a single objective optimization problem.')
        end
        if any(strcmp(cp.SOA, {'GA','Jaya'})) && size(data.branch,2) < COST  && cp.budget > 0
            disp('NOTE: No branch cost data is available! ')
            disp('      The assigned budget for expansion planning is ignored.')
        end
        if any(strcmp(cp.SOA, {'GA','Jaya'})) && size(data.branch,2) < COST && cp.budget == 0 && cp.expMethod == 1
            disp('NOTE: No branch cost data is available! ')
            disp('      The cost constraint have no impact on the expansion planning.')
            disp('') 
        end
    end
    
    % Notation on the calibration method
    if cp.selMethod == 2
        disp('NOTE: When calibration is performed the distributions difference results are displayed as absolute values.')
    end
    
    % Search for the contingencies resulting in max DNS
    if cp.selMethod == 3 && strcmp(cp.SOA, 'NSGAII')
        cp.SOA = 'GA';
        disp('NOTE: The max DNS search method can be executed only as a single objective optimization problem.')
        disp('      The selected NSGAII optimizer is replaced with the GA optimizer.') 
    end
    
    %% Set up MO figure axes
    if isfield(cp, 'SOA') && strcmp(cp.SOA, 'NSGAII')
        if cp.selMethod == 1
            cp.axTitle = {'Security', 'Cost of Expansion'};
        elseif cp.selMethod == 2
            cp.axTitle = {'Fun. difference DNS', 'Fun. difference line failure'};
        end
    end
        
    %% Assess the updated parameters in respect with the reference data
    % For the model calibration method
    if cp.selMethod == 2
        % Check for reference DNS data
        if isempty(cp.Ref.dnsNo) && isempty(cp.Ref.dnsMw)
            disp(' ')
            disp('NOTE: No reference DNS data exists!')
            error('Check the data for the correct input!')
        end
        % Check for reference Line probability data and algorithm type
        if (~isempty(cp.Ref.dnsNo) || ~isempty(cp.Ref.dnsMw)) && isempty(cp.Ref.nlf) && strcmp(cp.SOA,'NSGAII')
            disp(' ')
            disp('NOTE: No reference Line failure occurrence exists!')
            disp('NOTE: Therefore only single objective optimization can be performed.')
            error('Select GA or Jaya and run again.')
        end
    end
    
    % Check the DNS output type and zero removal from the DNS vector
    % All except for max DNS search
    if cp.selMethod ~= 3 && ~isfield(cp,'assignSR')
        if ~isempty(cp.Ref.dnsNo) || ~isempty(cp.Ref.dnsMw)
            % Check the DNS output type (normalized or in MW)
            if cp.dnsResType == 1 && isempty(cp.Ref.dnsNo) %if normalized DNS output is to be used
                % Change the DNS representation type to 2
                cp.dnsResType = 2;
                disp('NOTE: The DNS output representation type (cp.dnsResType) is changed to 2, because the reference data is given in MW!')
            elseif cp.dnsResType == 2 && isempty(cp.Ref.dnsMw)
                % Change the DNS representation type to 1
                cp.dnsResType = 1;
                disp('NOTE: The DNS output representation type (cp.dnsResType) is changed to 1, because the reference data is normalized!')
            end
        end
    end
    % NOTE: The DNS output type is set to 2 for the max DNS search
    % (cp.selMethod == 3). See above!

    %% Assess zone index correctness
    % Identifying the control zones in the area
    if cp.fcMethod ~=1 
        zones = unique(data.bus(:,ZONE));
        for cz = 1 : length(zones) % Cycling through the control zones
            % Get the current zone
            zoneCurrent = zones(cz);
            % Check zone index consistency
            [ ~, unconCheck ] = independentZone(data, zoneCurrent, ZONE, BR_STATUS, 0);
            if unconCheck == 1
                warning(['There is zone idex inconsistency!' ...
                   'The buses with zone number ', num2str(zoneCurrent), ' do not belong to the same grid.'...
                   'They will be corrected. However, your attention is needed: ceck and correct your data!'])
            end
        end
        
        % Correct zone indices
        [ data, ~, ~, ~, ~ ] = identifyZones( data, cp.fcMethod, cp.zoneCoeff/100, 0, PG, PD, PF, PT, ZONE, BR_STATUS, BUS_I );
        % NOTE: This function is used later in the multi-zonal operations of
        % the CFS. Here is only used for correcting inadequate zone indices.
        % However, it does not mean it will fix all issue with your zone
        % indices. It is important to check the accuracy of your data.
        % If in future the function is changed due to its main purpose, and
        % thus, it does not work here, you can comment it.
    end

end

%%%%%%%%%%%%%%%%%%%%%%%%%% Support functions %%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
%% Update branch ratings considering DC lines
function data = updateRatings(data, cp, btr)
    if nargin < 3
        btr = cp.btr;
    end
    
    % Correct the allowed power flow through each transmission system component
    % Only if the threshold is different than the default (which is 1)
    if any(cp.btr ~= 1)
        isDc = MPTool.getBranchType(data.branch);
    
        % Adjust the line ratings for the overload check
        data.adjustedRating = adjustLineLimits(data.adjustedRating, btr, isDc);
    
        if cp.btrOPF == 1
            % If the OPF is done with the adjusted ratings, also adjust the line ratings in the main data
            data.branch = adjustLineLimits(data.branch, btr, isDc);
        end
    end
end

%% Update branch tripping thresholds considering DC lines
function [cp, btr] = updateTrippingThreshold(data, cp)
    BASE_KV = 10; % base voltage (kV)
    
    % Determine voltage levels in a power system
    % NOTE: If transformers are involved, only the higher voltage level is considered
    bv1 = zeros(size(data.branch,1),1);
    bv2 = zeros(size(data.branch,1),1);
    for i = 1 : size(data.branch,1)
        bv1(i) = data.bus(data.bus(:,1)==data.branch(i,1),BASE_KV);
        bv2(i) = data.bus(data.bus(:,1)==data.branch(i,2),BASE_KV);
    end
    cp.bv = max([bv1 bv2],[],2);
    
    % Set the voltage level of DC lines to infinity so that their tripping threshold corresponds to the last element in cp.btr.
    isDc = MPTool.getBranchType(data.branch);
    cp.bv(isDc) = inf;
    
    % Find non-repeating voltages, i.e. the voltage levels of all components in the power system and sort them from the lowest to
    % the highest.
    cp.bvNR = sort(unique(cp.bv));
    
    assert(numel(cp.btr) >= numel(cp.bvNR), 'cp.btr must have one entry per voltage level, plus one additional entry if DC lines are present.')
    
    % Assign each component the adequate branch tripping threshold (based on the voltage level)
    btr = zeros(length(cp.bv),1);
    for i = 1 : size(data.branch,1)
        btr(i) = cp.btr(ismember(cp.bvNR,cp.bv(i)));
    end
end

%% Adjust branch limits considering DC Lines
function branch = adjustLineLimits(branch, btr, isDc)
    if isscalar(btr)
        btr = repmat(btr, size(branch, 1), 1);
    end
    
    acRatingCols = MPTool.brch.RATE_A:MPTool.brch.RATE_C;
    dcMinCols    = [MPTool.brch.PMIN, MPTool.brch.QMINF, MPTool.brch.QMINT];
    dcMaxCols    = [MPTool.brch.PMAX, MPTool.brch.QMAXF, MPTool.brch.QMAXT];
    
    branch(:, acRatingCols) = branch(:, acRatingCols) .* btr;
    if any(isDc)
        scaledMinRating = branch(isDc, dcMinCols) .* btr(isDc);
        branch(isDc, dcMinCols) = min(branch(isDc, dcMinCols), scaledMinRating);
        
        scaledMaxRating = branch(isDc, dcMaxCols) .* btr(isDc);
        branch(isDc, dcMaxCols) = min(branch(isDc, dcMaxCols), scaledMaxRating);
    end
end
