function [ contBranchList, contGenList, contGenListDer, bfpList, gfpList, gdpList ] = selectContingencies( ...
    cp, bus, branch, gen, bfp )
% The function is selecting the list of hours and contingencies. Two
% options are available:
% (1) Create one list for all hours
% (2) Create different list for every hour 

% Inputs:
% cp             a data structure containg the control parameters (flags)
% bus            [Nbranch x Nproperties] branch data
% branch         [Nbranch x Nproperties] branch data
% gen            [Ngen x Nproperties] generator data
% bfp            branch failure probability

% Outputs:
% contBranchList [1 x nH] cell array, each cell contains a nC cells, each of
%                them containing set of branch contingencies
% contGenList    [1 x nH] cell array, each cell contains a nC cells, each of
%                them containing set of generator contingencies
% contGenListDer [1 x nH] cell array, each cell contains a 2 x nC cells. 
%                The first cell contains the indices of the generators in
%                derated state. The second cell contains the state of
%                derated generators, i.e., the percentile of max power of 
%                these generators.
% bfpList        [nBranch x 1] column of branch failure probabilities (empty if disabled)
% gfpList        [nGen x 1] column of generator failure probabilities
% gdpList        [nGen x 1] column of generator derated probabilities

%% History of changes/modifications/upgrades
% When              % Who               % What
% 00.00.2017        B. Gjorgiev         Created
% 00.07.2022        J. Wangler          Upgraded with generation of generator contingencies
% 31.12.2022        B. Gjorgiev         Upgraded with branch contingencies based on individual failure probabilities of the branches
% 13.07.2023        B. Gjorgiev         Improved the sampling of generator contingencies; Several bugs fixed
% 04.08.2023        B. Gjorgiev         The generator contingencies sampling is made more efficient
% 05.09.2023        B. Gjorgiev         The combined sampling of branches and generators completely restructured and recorded
% 25.01.2025        B. Gjorgiev         The identification of bus zones made more robust (independent of bus indexing)
% 22.10.2026        B. Gjorgiev         Matched generator-only derating draws to the loaded CDF (assisted by Codex, Astra 6.0)
% 22.10.2026        B. Gjorgiev         Guarded unavailable outages and geographical candidates (assisted by Codex, Astra 6.0)
% 23.10.2026        B. Gjorgiev         Preserved geographical outage counts with probability-weighted replacement starts (assisted by Codex, Astra 6.0)

    %% Initialize variables
    nC               = cp.nC;
    nH               = cp.nH;
    bfpSpec          = cp.failBranchParams;  % a list of branch probabilities loaded as data input
    failGenParams    = cp.failGenParams;     % a structure of gen probabilities and specifics
    contSel          = cp.contSel;
    contBranchSel    = cp.contBranchSel;
    contGenSel       = cp.contGenSel;
    contGenSelDer    = cp.contGenSelDer;
    contZone         = cp.contZone;
    contGeog         = cp.contGeog;
    ZONE             = 11;
    BR_STATUS        = 11;
    
    % Load specific generator failure and derating probabilities
    gfp              = cp.gfp;    % generator failure probability
    gdp              = cp.gfpDer; % generator derated probability
    [ gfpSize, gdpSize, gfpSizeType, gdpSizeType, genSizes, genDerCdf, genDerStates, genTypes ] = genProbSetup( failGenParams, contGenSel );
    
    %% Zonal selection
    % Get zone number for each branch
    zone1 = bus(arrayfun(@(x) find(bus(:,1) == x, 1), branch(:,1)), ZONE); % zone numbers of the "from bus" of the branches
    zone2 = bus(arrayfun(@(x) find(bus(:,1) == x, 1), branch(:,2)), ZONE); % zone numbers of the "to bus" of the branches
    % NOTE: This set-up makes the identification of the zone numbers
    % independent of the indexing of the buses (i.e., the indices can go
    % beyond the length of the column/matrix)).

    % Check if the selected zones exist
    if ~isempty(contZone)
        if ~any(ismember(bus(:,ZONE),contZone))
            disp('NOTE: The selecte zone for contingencies selection does not exist! ')
            disp('      The contingencies are selected from all zones!')
            contZone = [];
        elseif sum(ismember(zone1,contZone) | ismember(zone2,contZone)) < 15
            warning('The number of possible contingencies is lower than 15, you should check the selection of contZone!')
        end
    end
    
    % Remove branches not belonging to the selected zone
    if ~isempty(contZone)
        % Index of the branches not belonging to the selected one
        idxLZ = ~(ismember(zone1,contZone) | ismember(zone2,contZone));
        % Set the status of the branches not belonging to the selected zone to zero
        branch(idxLZ,BR_STATUS) = 0;
    end
    
    %% Create lists with component failure probabilities
    % Get the branch probability list
    [ bfpList ] = setBranchProbabilityList( bus, branch, bfp, bfpSpec, contBranchSel, ZONE );

    % Get the gen probability lists
    [ gfpList, gdpList ] = setGeneratorProbabilityList( gen, gfp, gdp, ...
        gfpSize, gdpSize, gfpSizeType, gdpSizeType, genSizes, contGenSel, genTypes );

    % Non-empty sampling cannot succeed without an eligible initiating event.
    eligibleBranch = contBranchSel > 0 && any(branch(:,BR_STATUS) ~= 0 & bfpList > 0);
    eligibleGen = contGenSel > 0 && any(gen(:,8) ~= 0 & ...
        (gfpList > 0 | (contGenSelDer & gdpList > 0)));
    if nC > 0 && nH > 0 && (contBranchSel > 0 || contGenSel > 0) && ...
            ~eligibleBranch && ~eligibleGen
        error('Cascades:NoEligibleContingency', ...
            'No online component can fail or derate under the selected zones and probabilities.')
    end

    % Count eligible lines in each connected group once, before sampling.
    geogCapacity = zeros(size(branch,1),1);
    if contGeog && eligibleBranch
        eligible = find(branch(:,BR_STATUS) ~= 0 & bfpList > 0);
        [~,~,nodes] = unique(branch(eligible,[1 2]));
        nodes = reshape(nodes,[],2);
        groups = conncomp(graph(nodes(:,1),nodes(:,2)));
        lineGroup = groups(nodes(:,1));
        groupSize = accumarray(lineGroup(:),1);
        geogCapacity(eligible) = groupSize(lineGroup);
    end
    
    %% Select contingencies
    % Contingency list
    contBranchList = cell(1,nH);   % list of line contingencies
    contGenList    = cell(1,nH);   % list of generator contingencies
    contGenListDer = cell(1,nH);   % list of generator derated states
    
    %nS x nH random contingencies, same list at each hour (loading condition)
    if contSel == 1
        % Branch contingencies
        if contBranchSel > 0 && contGenSel == 0
            % Create nC sets of contingencies
            [ contBranchListS ] = genContBranchHour( branch, bfpList, nC, contGeog, BR_STATUS );
            % Fill the contingency lists with the same list at each hour
            contBranchList(:) = {contBranchListS};
        end
        % In case branch contingencies are not selected
        if contBranchSel == 0
            contBranchList(:) = {cell(1,nC)};
        end

        % Generator contingencies
        if contGenSel > 0 && contBranchSel == 0
            % Create generator contingencies
            [ contGenListS, contGenListDerS ] = genContGenHour( gen, ...
                gfpList, gdpList, genDerCdf, genDerStates, contGenSelDer, nC );
            contGenList(:)    = {contGenListS};
            contGenListDer(:) = {contGenListDerS};
        end
        % In case generator contingencies are not selected
        if contGenSel == 0
            % Empty lists
            contGenList(:) = {cell(1,nC)};
            contGenListDer(:) = {cell(2,nC)};
        end

        % Branch and generator contingencies (simultaneous)
        if contBranchSel > 0 && contGenSel > 0
            [ contBranchListS, contGenListS, contGenListDerS ] = genContCombHour( branch, gen, ...
                bfpList, gfpList, gdpList, contGeog, genDerCdf, genDerStates, contGenSelDer, nC, BR_STATUS );
            contBranchList(:) = {contBranchListS};
            contGenList(:)    = {contGenListS};
            contGenListDer(:) = {contGenListDerS};
        end
    end
    
    %nS x nH random contingencies, different list at each hour (loading condition)
    if contSel == 2
        for j = 1 : nH
            % Branch contingencies
            if contBranchSel > 0 && contGenSel == 0
                % Create nC sets of contingencies
                [ contBranchList{j} ] = genContBranchHour( branch, bfpList, nC, contGeog, BR_STATUS );
            end
            % In case branch contingencies are not selected
            if contBranchSel == 0
                contBranchList{j} = cell(1,nC);
            end
            
            % Generator contingencies
            if contGenSel > 0 && contBranchSel == 0
                [contGenList{j}, contGenListDer{j}] = genContGenHour( gen, ...
                    gfpList, gdpList, genDerCdf, genDerStates, contGenSelDer, nC );
            end
            % In case generator contingencies are not selected
            if contGenSel == 0
                % Empty lists
                contGenList{j} = cell(1,nC);
                contGenListDer{j} = cell(2,nC);
            end
            
            % Branch and generator contingencies (simultaneous)
            if contBranchSel > 0 && contGenSel > 0
                [contBranchList{j}, contGenList{j}, contGenListDer{j}] = genContCombHour( branch, gen, ...
                bfpList, gfpList, gdpList, contGeog, genDerCdf, genDerStates, contGenSelDer, nC, BR_STATUS );
            end
        end
    end
    
    %% Generate nC sets of branch contingencies for a single hour (loading condition)
    function [ contBranchList ] = genContBranchHour( branch, bfpList, nC, contGeog, BR_STATUS )
                
        % Generate the branch contingencies
        nBranch        = size(branch,1); % Number of branches
        contBranchList = cell(1,nC);     % Initialize the contingency cell
        i = 1;
        while i <= nC
            % Find failed branches
            unirand       = rand(nBranch,1); % uniform random generator of number between 0 and 1
            idxBranchFail = find(unirand<=bfpList); % find line indices when the their probability of failure is lower the bfp
            idxBranchFail = idxBranchFail(branch(idxBranchFail,BR_STATUS)~=0); % check if these lines are in outage, and remove them from the list of contingencies
            if idxBranchFail
                % Check if multiple contingencies are selected
                if contGeog && length(idxBranchFail)>1 % check if geographical selection is made
                    indOS = zeros(length(idxBranchFail),1); % create a new vector for the set of contingencies
                    idx = [];
                    for k = 1 : length(idxBranchFail)
                        if k == 1
                            conNew = geographicalStart(idxBranchFail,bfpList);
                            indOS(k) = conNew; % add the first contingency to the set
                        else
                            busesCon = branch(conNew,[1 2]); % the buses where the selected contingency is connected                   
                            idx = [idx; find((ismember(branch(:,1),busesCon) | ismember(branch(:,2),busesCon)))]; % find the index of all branches in the contingency set connected to any of the buses
                            candidates = idx(~ismember(idx,indOS) & ...
                                branch(idx,BR_STATUS) ~= 0 & bfpList(idx) > 0);
                            if isempty(candidates)
                                error('Cascades:GeographicalContingencyUnavailable', ...
                                    'The selected geographical cluster cannot supply %d eligible branch outages.',length(indOS))
                            end
                            conNew = datasample(candidates,1);
                            indOS(k) = conNew;
                        end
                    end
                    % Add the contingencies set to the hourly list
                    contBranchList{i} = indOS;
                    i = i + 1;
                else
                    % Add the contingencies set to the hourly list
                    contBranchList{i} = idxBranchFail;
                    i = i + 1;
                end
            end
        end
    end

    %% Generate nC sets of Generator contingencies for a single hour (loading condition)
    function [contGenList, contGenListDer ] = genContGenHour( gen, ...
            gfpList, gdpList, genDerCdf, genDerStates, contGenSelDer, nC )
            
        % Initialize
        GEN_STATUS = 8;
        
        % Sample generator contingencies
        nGenerator     = size(gen,1);   % Number of generators
        contGenList    = cell(1,nC);    % Initialize the contingency cell
        contGenListDer = cell(2,nC);    % Initialize the derated contingency cell
        i = 1;
        % Perform sampling
        while i <= nC
            % Create a CDF
            cdfgen = [gfpList, gfpList+gdpList, ones(nGenerator,1)];

            % Find failed generators
            unirand    = rand(nGenerator,1); % uniform random generator of number between 0 and 1
            idxGenFail = find(unirand <= cdfgen(:,1)); % find gen indices when their probability of failure is lower than gfp
            idxGenFail = idxGenFail(gen(idxGenFail,GEN_STATUS) ~= 0); % check if these gens are in outage, and remove them from the list of contingencies

            % Derated states
            if contGenSelDer
                % Find generators in derated state
                idxGenDer  = find(unirand > cdfgen(:,1) & unirand <= cdfgen(:,2)); %find gen indices when their probability of failure is lower than gfp
                idxGenDer  = idxGenDer(gen(idxGenDer,GEN_STATUS) ~= 0); %check if these gens are in outage, and remove them from the list of contingencies
                
                % Derate Pmax
                if idxGenDer
                    % In case a CDF of generator derated stated exists
                    if ~isempty(genDerCdf)
                        % Add the derated contingencies set to the hourly list
                        derLvlsRnd     = rand(1,size(idxGenDer,1));
                        [~,derLvlsSel] = max(derLvlsRnd <= genDerCdf,[],1);
                        derLvls = genDerStates(derLvlsSel)';
                    % Increase CDF is not loaded, the new generator state
                    % is assigned randomly using uniform random distribution
                    else
                        % Get the gen levels
                        derLvls = (0.05-0.95)*rand(size(idxGenDer,1),1) + 0.95; % generate a random number between 0.05 and 0.95 (5 to 95% of Pmax)
                    end
                    
                    % Add the derated generators to the hourly list 
                    contGenListDer{1,i} = idxGenDer;
                    contGenListDer{2,i} = derLvls;
                end
            else
                idxGenDer = [];
            end

            % Add the failed generators to the hourly list
            if idxGenFail
                contGenList{i} = idxGenFail;
            end
            
            % Increase counter only of contingency is selected
            if ~isempty(idxGenFail) || ~isempty(idxGenDer)
                i = i + 1;
            end
        end
    end

    %% Generator nC branch and generator contingencies for a single hour (loading condition)
    function [ contBranchList, contGenList, contGenListDer ] = genContCombHour( branch, gen, ...
            bfpList, gfpList, gdpList, contGeog, genDerCdf, genDerStates, contGenSelDer, nC, BR_STATUS )
        
        % Initialize
        GEN_STATUS = 8;

        % Sample generator contingencies
        nBranch        = size(branch,1); % Number of branches
        nGenerator     = size(gen,1);    % Number of generators
        contBranchList = cell(1,nC);     % Initialize the contingency cell
        contGenList    = cell(1,nC);     % Initialize the contingency cell
        contGenListDer = cell(2,nC);     % Initialize the derated contingency cell
        i = 1;
        % Perform sampling
        while i <= nC
            % Branches
            %______________________________________________________________
            % Find failed branches
            unirand       = rand(nBranch,1); % uniform random generator of number between 0 and 1
            idxBranchFail = find(unirand<=bfpList); % find line indices when the their probability of failure is lower the bfp
            idxBranchFail = idxBranchFail(branch(idxBranchFail,BR_STATUS)~=0); % check if these lines are in outage, and remove them from the list of contingencies
            if idxBranchFail
                % Check if multiple contingencies are selected
                if contGeog && length(idxBranchFail)>1 % check if geographical selection is made
                    indOS = zeros(length(idxBranchFail),1); % create a new vector for the set of contingencies
                    idx = [];
                    for k = 1 : length(idxBranchFail)
                        if k == 1
                            conNew = geographicalStart(idxBranchFail,bfpList);
                            indOS(k) = conNew; % add the first contingency to the set
                        else
                            busesCon = branch(conNew,[1 2]); % the buses where the selected contingency is connected                   
                            idx = [idx; find((ismember(branch(:,1),busesCon) | ismember(branch(:,2),busesCon)))]; % find the index of all branches in the contingency set connected to any of the buses
                            candidates = idx(~ismember(idx,indOS) & ...
                                branch(idx,BR_STATUS) ~= 0 & bfpList(idx) > 0);
                            if isempty(candidates)
                                error('Cascades:GeographicalContingencyUnavailable', ...
                                    'The selected geographical cluster cannot supply %d eligible branch outages.',length(indOS))
                            end
                            conNew = datasample(candidates,1);
                            indOS(k) = conNew;
                        end
                    end
                    % Add the contingencies set to the hourly list
                    contBranchList{i} = indOS;
                else
                    % Add the contingencies set to the hourly list
                    contBranchList{i} = idxBranchFail;
                end
            end
            %______________________________________________________________
            
            % Generators
            %______________________________________________________________
            % Create a CDF of generators
            cdfgen  = [gfpList, gfpList+gdpList, ones(nGenerator,1)];

            % Find failed generators
            unirand    = rand(nGenerator,1); % uniform random generator of number between 0 and 1
            idxGenFail = find(unirand <= cdfgen(:,1)); % find gen indices when their probability of failure is lower than gfp
            idxGenFail = idxGenFail(gen(idxGenFail,GEN_STATUS) ~= 0); % check if these gens are in outage, and remove them from the list of contingencies
            % Derated states
            if contGenSelDer
                % Find generators in derated state
                idxGenDer  = find(unirand > cdfgen(:,1) & unirand <= cdfgen(:,2)); %find gen indices when their probability of failure is lower than gfp
                idxGenDer  = idxGenDer(gen(idxGenDer,GEN_STATUS) ~= 0); %check if these gens are in outage, and remove them from the list of contingencies
                
                % Derate Pmax
                if idxGenDer
                    % In case a CDF of generator derated stated exists
                    if ~isempty(genDerCdf)
                        % Add the derated contingencies set to the hourly list
                        derLvlsRnd     = rand(1,size(idxGenDer,1));
                        [~,derLvlsSel] = max(derLvlsRnd <= genDerCdf,[],1);
                        derLvls = genDerStates(derLvlsSel)';
                    % Increase CDF is not loaded, the new generator state
                    % is assigned randomly using uniform random distribution
                    else
                        % Get the gen levels
                        derLvls = (0.05-0.95)*rand(size(idxGenDer,1),1) + 0.95; % generate a random number between 0.05 and 0.95 (5 to 95% of Pmax)
                    end
                    
                    % Add the derated generators to the hourly list 
                    contGenListDer{1,i} = idxGenDer;
                    contGenListDer{2,i} = derLvls;
                end
            else
                idxGenDer = [];
            end
            % Add the failed generators to the hourly list
            if idxGenFail
                contGenList{i} = idxGenFail;
            end
            %______________________________________________________________
            
            % Increase counter only if a contingency is selected of any type
            if ~isempty(idxBranchFail) || ~isempty(idxGenFail) || ~isempty(idxGenDer)
                i = i + 1;
            end
        end
        
    end

    % Retain a feasible original start; otherwise relocate without redrawing K.
    function start = geographicalStart(drawn,bfpList)
        start = datasample(drawn,1);
        count = numel(drawn);
        if geogCapacity(start) >= count, return, end
        candidates = find(geogCapacity >= count);
        if isempty(candidates)
            error('Cascades:GeographicalContingencyUnavailable', ...
                'No connected group can supply %d eligible branch outages.',count)
        end
        % Each feasible line appears once here. Its configured failure
        % probability weights only this replacement, not neighbour growth.
        start = datasample(candidates,1,'Weights',bfpList(candidates));
    end
end
