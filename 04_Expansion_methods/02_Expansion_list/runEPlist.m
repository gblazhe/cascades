function [ results ] = runEPlist( data, cp, cfsResults, ~, ~)
% CREATESYSTEM is the main function from which the Importance List based
% expansion planning is launched. The selection of new branches depends on
% the rank of the lines according to two criteria: (1) line impact on DNS
% and frequency of line overload.

% Inputs:
% data          a data structure containing all of the power system data
% cp            a data structure containing all of the control parameters
% cfsRes        a data structure containing the CFS results from the initial run of the CFS model

% Outputs:      
% results       a data structure containing all relevant results obtained 
%               with the Importance List based expansion planning  

%% History of changes/modifications/upgrades
% When              % Who               % What
% 00.00.2017        B.Gjorgiev          Created
% 00.08.2020        B.Gjorgiev          Upgraded including the CentIv-Cascades interface
% 19.02.2025        B.Gjorgiev          Restructured and updated

    %% Flags
    % Select distributions difference type value
    diffType  = 1; 
    % 1 for DNS (Default!)
    % 2 for Line failure occurrence
    
    %% Initialize parameters
    bfp       = cp.bfp;       % branch failure probability
    budget    = cp.budget;    % investment budget
    noUpgs    = cp.noUpgs;    % minimum number of upgrades in the system
    strategy  = cp.strategy;  % expansion strategy
    numNB     = cp.numNB;     % number of new lines/transformers, i.e. branches to be upgraded at each step;
    bus       = data.bus;     % bus data
    contType  = cp.contType;  % type of contingencies for expansion
    simHours  = cp.simHours;  % the simulation hours
    cp.dispRe = 0;            % do not display results during the evaluation of each expansion solution
    RATE_A    = 6;            % The branch power rating A
    RATE_B    = 7;            % The branch power rating B
    RATE_C    = 8;            % The branch power rating C

    %% Read inputs from obtained results
    disDiff     = cfsResults.disDiff;
    lineDNSList = cfsResults.lineDNSList;
    lineFreList = cfsResults.lineFreList;
    
    % Check if both lists are empty
    if isempty(lineDNSList) && isempty(lineFreList)
        results.showBran = [];
        disp('The importance lists are empty, no expansion can be performed!')
        return;
    end
    
    % Remove interconnectors from the lists
    if isfield(cp,'interRem') && cp.interRem == 1
        % Get the Line Numbers of interconnectors
        LineNum = (1:size(data.branchInfoTable,1))';
        LineNum(logical(data.branchInfoTable.Ind_CrossBorder)) = [];

        % Remove interconnectors from both lists
        lineDNSList = lineDNSList(ismember(lineDNSList(:,1),LineNum),:);
        lineFreList = lineFreList(ismember(lineFreList(:,1),LineNum),:);
    end
    % Note: This is only used when the Cascades - CentIv interface is
    % applied and when we want to remove the interconnectors as candidates.
        
    % Check if contingency selection type is correct
    % if cp.contSel == 3,  cp.contSel = 2;  end
    
    %% Check if reference DNS data is not available
    % In case is not available, the algorithm will take the latest results
    % and create it. Thus, the expansion planning will only continue if the
    % minimum number of upgrades (noUpgds) is defined (>0).
    [ cp.Ref ] = setRef( cp, cfsResults );
    
    %% Set branch data
    branchOrig = data.branch; %keep copy of the original branch data field
    
    %% Run the EP
    newBranches   = [];
    count         = 1;
    while selectCondition( newBranches, branchOrig, budget, disDiff, diffType, count, noUpgs )
        % Keep a copy of the old system branches
        oldSys = data.branch;
        
        %% Check the status of the lists and react
        if isempty(lineDNSList) && isempty(lineFreList)
            results.showBran = [];
            break;
        elseif isempty(lineDNSList)
            lineDNSList = lineFreList;
            strategy = 1;
        elseif isempty(lineFreList)
            lineFreList = lineDNSList;
            strategy = 1;
        end
        
        %% Find the potential transmission system expansions
        [ systemS, systemF, systemSF, branchS, branchF, branchSF, idxS, idxF, idxSF ] = ...
            potentialSystem( data.branch, lineDNSList, lineFreList, numNB );
        
        %% Select the best strategy for system system expansion
        posSystem   = [];
        posBranches = [];
        % Compare all
        if strategy == 0
            % Combine system solutions
            if numNB == 1
                % Update system
                posSystem(:,:,1) = systemS;  % based on load shedding list
                posSystem(:,:,2) = systemF;  % based on line overload frequency list
                
                % Combine new branches solutions
                posBranches = sort([branchS branchF],1);
                
                % Combine contingency indices
                idx = [idxS; idxF];
            else
                % Update system
                posSystem(:,:,1) = systemS;  % based on load shedding list
                posSystem(:,:,2) = systemF;  % based on line overload frequency list
                posSystem(:,:,3) = systemSF; % based on hybrid list
                
                %Combine new branches solutions
                posBranches = sort([branchS branchF branchSF],1);
                
                % Combine indices
                idx = [idxS; idxF; idxSF];
            end
        end
        
        % Use strategy 1: Line impact on load shedding
        if strategy == 1
            % Update system
            posSystem(:,:,1) = systemS;
            
            % Combine new branches solutions
            posBranches = sort(branchS);
            
            % Contingency index
            idx = idxS;
        end
        
        % Use strategy 2: Frequency of line overload occurrence
        if strategy == 2
            % Update system
            posSystem(:,:,1) = systemF;
            
            % Combine new branches solutions
            posBranches = sort(branchF);
            
            % Contingency index
            idx = idxF;
        end
        
        % Use strategy 3: Hybrid
        if strategy == 3
            % Update system
            posSystem(:,:,1) = systemSF;
            
            % Combine new branches solutions
            posBranches = sort(branchSF);
            
            % Contingency index
            idx = idxSF;
        end
                
        %% Initiate search: Find the best system expansion
        objList           = zeros(1,size(posSystem,3));
        lineDLall         = {[]};
        lineFLall         = {[]};
        ResultsAll        = {[]};  
        contBranchListAll = {[]};
        bfpListAll        = {[]};

        for i = 1 : size(posSystem,3)
            %% Save temp data struct
            dataTemp = data;

            %% Reed system branches
            dataTemp.branch = posSystem(:,:,i);
            % Update the branch data with the adjusted ratings according to the upgraded grid 
            dataTemp.adjustedRating = updateBtoA(dataTemp.branch, dataTemp.adjustedRating, [RATE_A,RATE_B,RATE_C]);

            %% Select contingencies and run cascading failure simulations (CFS)
            if contType == 1 % Update the existing contingency list
                [ cptemp ] = updateExistCont( cp, idx, i, simHours, posBranches(:,i));
                % Run CFS
                [ cfsResults ] = runCFS( dataTemp, cptemp, [] );
            else % Generate new contingency list
                [ cp.contBranchList, cp.contGenList, cp.contGenListDer, cp.bfpList, cp.gfpList, cp.gdpList ] = ...
                    selectContingencies( cp, bus, dataTemp.branch, dataTemp.gen, bfp );
                % Run CFS
                [ cfsResults ] = runCFS( dataTemp, cp, [] );
            end

            %% Save results
            % Errors
            objList(i)        = cfsResults.disDiff(diffType);
            
            % Remove interconnectors from the lists
            if isfield(cp,'interRem') && cp.interRem == 1
                % Importance lists
                lineDNSi = cfsResults.lineDNSList;
                lineFrei = cfsResults.lineFreList;

                % Get zone number for each line
                zone1 = bus(arrayfun(@(x) find(bus(:,1) == x, 1), dataTemp.branch(:,1)), ZONE);
                zone2 = bus(arrayfun(@(x) find(bus(:,1) == x, 1), dataTemp.branch(:,2)), ZONE);
                
                % Identify internal lines
                inttercon = find(zone1 ~= zone2);

                % Remove interconnectors from both lists
                cfsResults.lineDNSList = lineDNSi(ismember(lineDNSi(:,1),inttercon),:);
                cfsResults.lineFreList = lineFrei(ismember(lineFrei(:,1),inttercon),:);

            end
            % Note: This is only used when the Cascades - CentIv interface is
            % applied and when we want to remove the interconnectors as candidates.
            
            % Store the importance list
            lineDLall{i} = cfsResults.lineDNSList;
            lineFLall{i} = cfsResults.lineFreList;

            % Save the results structure
            ResultsAll{i} = cfsResults;
                       
            % Store the update contingency lists
            if contType == 1  
                contBranchListAll{i} = cptemp.contBranchList;  
                bfpListAll{i} = cptemp.bfpList;
            end
            % NOTE: The reason the the newly created branches are not
            % stored is because they are only temporarily created.
            
        end

        % Find the best solution
        bestSol = find(objList == max(objList));

        % Make decision
        data.branch = posSystem(:,:,bestSol(1));   % new system
        data.adjustedRating = updateBtoA(data.branch, data.adjustedRating, [RATE_A,RATE_B,RATE_C]);
        newBranchIt = posBranches(:,bestSol(1));   % new branches to be upgraded in current iteration
        
        % Update the cp structure with the updated contingency list
        if contType == 1
            contBranchList    = contBranchListAll{bestSol(1)};
            bfpList           = bfpListAll{bestSol(1)};
            cp.contBranchList = contBranchList;
            cp.bfpList        = bfpList;
        end

        % Save output
        newBranches = [newBranches; oldSys(newBranchIt,:)]; % total branches to be upgraded
        
        % Importance lists
        lineDNSList = lineDLall{bestSol(1)};       % new line impact on DNS list 
        lineFreList = lineFLall{bestSol(1)};       % new frequency of overload list

        % Results
        results = ResultsAll{bestSol};
        disDiff = results.disDiff;

        % Increase counter
        count  = count + 1;
        
    end

    %% Update cfsResults data structure if no expansion was performed
    if isempty(newBranches)
        results = structfun(@(x) [], cfsResults, 'UniformOutput', false);
    end

    %% Update data
    data.branchOrig = branchOrig;  % original branch data
    
    %% Cost of the expansion planning
    [ costEP ] = costOfEP( newBranches );
    
    %% Record the results from the importance list based expansion planning
    results.showBran     = newBranches; % total branches to be upgraded
    results.branch       = data.branch; % updated branch topology
    results.costEP       = costEP;      % the cost of the expansion planning (costs for upgrade)
    if contType == 1 && isfield(results,'contBranchList')
        results.contBranchList = contBranchList;    % store the update contingency list
    end
    %results.data         = data;        % save the updated data
    % NOTE: contBranchList is only saved when the contingency list is
    %       kept the same as the initial, only organized, including the  
    %       newly built lines. It serves as an update to the original.

end


%% Update the contingency list
function [ itemp ] = updateExistCont( cp, idx, ix, simHours, posBranches)
    % Initialize
    itemp = cp;
    % Correct the indexing of the initial contingencies based on
    % the branch data update (for solution "i")
    contBranchListi = cp.contBranchList; 
    idxNew = idx(ix,:);
    for n = 1 : length(simHours)
        contBranchListn = contBranchListi{n};
        for j = 1 : length(contBranchListn)
            sSet = contBranchListn{j}; % single contingency set
            for k = 1 : length(sSet)
                try
                    sSet(k) = idxNew(sSet(k)); % update the indexing of the set
                catch err
                    disp(err)
                end
            end
            contBranchListn{j} = sSet; % update the set in the list
        end
        contBranchListi{n} = contBranchListn; % update the list for each hour
    end
    itemp.contBranchList = contBranchListi;

    % Correct the indexing of the the list of branch probabilities (for solution "i")
    bfpListi = cp.bfpList;
    itemp.bfpList = updateProbabList( posBranches, bfpListi );

    % NOTE: This function is not the same as updateExistContCand in selectHC.m. 
    % This function updates the list considering only the upgrade of existing branches.
end

%% Update the branch data with the adjusted ratings according to the upgraded grid 
function updatedB = updateBtoA(A, B, ignoreCols)
    % Remove ignored columns from A and B for comparison
    A_reduced = A;
    B_reduced = B;
    A_reduced(:, ignoreCols) = [];
    B_reduced(:, ignoreCols) = [];
    
    % Identify unique rows in A and count their occurrences
    [uniqueA, ~, icA] = unique(A_reduced, 'rows', 'stable');  
    rowCountsA = histcounts(icA, 1:max(icA)+1); % Count occurrences
    
    % Identify unique rows in B and count their occurrences
    [uniqueB, ~, icB] = unique(B_reduced, 'rows', 'stable');  
    rowCountsB = histcounts(icB, 1:max(icB)+1); % Count occurrences
    
    % Prepare updated B matrix
    updatedB = B;  % Start with B as it is
    
    % Iterate through unique rows in A
    for i = 1:size(uniqueA, 1)
        % Find matching row index in B
        matchIdx = ismember(uniqueB, uniqueA(i, :), 'rows');
        
        if any(matchIdx)  % If match exists in B
            countA = rowCountsA(i);  % Number of times row appears in A
            countB = rowCountsB(matchIdx);  % Number of times row appears in B
            
            % If A repeats more times than B, add the missing repetitions
            if countA > countB
                rowToRepeat = B(find(ismember(B_reduced, uniqueA(i, :), 'rows'), 1, 'first'), :);
                updatedB = [updatedB; repmat(rowToRepeat, countA - countB, 1)];
            end
        end
    end

    % Sort the rows
    updatedB = sortrows(updatedB, [1 2]);
end