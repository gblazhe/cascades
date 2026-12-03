function [ results ] = runEPlist( data, cp, cfsResults, ~, ~)
% RUNEPLIST executes the importance-list based expansion-planning method.
% Branches are ranked according to (1) their impact on DNS and (2) the
% frequency of line overload.

% Inputs:
% data          a data structure containing all of the power system data
% cp            a data structure containing all of the control parameters
% cfsResults    a data structure containing the initial CFS results

% Outputs:      
% results       a data structure containing all relevant results obtained 
%               with the Importance List based expansion planning  

%% History of changes/modifications/upgrades
% When              % Who               % What
% 00.00.2017        B.Gjorgiev          Created
% 00.08.2020        B.Gjorgiev          Upgraded including the CentIv-Cascades interface
% 19.02.2025        B.Gjorgiev          Restructured and updated
% 24.07.2026        B.Gjorgiev          Preserved no-expansion interface outputs
% 26.07.2026        B.Gjorgiev          Corrected post-expansion interconnector filtering
% 26.07.2026        B.Gjorgiev          Returned topology-aligned branch probabilities
% 26.07.2026        B.Gjorgiev          Enforced strict expansion budgets
% 26.07.2026        B.Gjorgiev          Preserved exact adjusted-rating lineage
% 26.07.2026        B.Gjorgiev          Decoupled importance-list strategies
% 28.07.2026        B.Gjorgiev          Guarded invalid expansion objectives
% 28.07.2026        B.Gjorgiev          Added mean-CVaR risk decisions (assisted by Codex, Sol 5.6)
% 30.07.2026        B.Gjorgiev          Restored iterative mean-CVaR expansion (assisted by Codex, Sol 5.6)
% 30.07.2026        B.Gjorgiev          Recorded list-EP stopping outcomes (assisted by Codex, Sol 5.6)
% 23.10.2026        B.Gjorgiev          Preserved baseline profiles on no-expansion exits (assisted by Codex, Astra 6.0)
% 24.10.2026        B.Gjorgiev          Added optional matched-event shortlist (assisted by Codex, Astra 6.0)
% 25.10.2026        B.Gjorgiev          Kept list planning and saved results on one DNS basis (assisted by Codex, Astra 6.0)

    %% Flags
    cp = checkDNSReference(cp);
    checkDNSResult(cp,cfsResults);
    % Select distributions difference type value
    diffType  = 1; 
    % 1 for DNS (Default!)
    % 2 for Line failure occurrence
    
    %% Initialize parameters
    bfp       = cp.bfp;       % branch failure probability
    budget    = cp.budget;    % a positive value activates budget-driven expansion
    noUpgs    = cp.noUpgs;    % minimum number of upgrades in the system
    strategy  = cp.strategy;  % expansion strategy
    numNB     = cp.numNB;     % number of new lines/transformers, i.e. branches to be upgraded at each step;
    bus       = data.bus;     % bus data
    contType  = cp.contType;  % type of contingencies for expansion
    simHours  = cp.simHours;  % the simulation hours
    cp.dispRe = 0;            % do not display results during the evaluation of each expansion solution
    
    % Set risk policy
    riskSettings = epRiskSettings(cp);
    useMeanCVaR = strcmp(riskSettings.policy,'mean-cvar');

    %% Check parameters and reporting
    useShortlist = strategy == 4;
    if useShortlist && contType ~= 1
        error('Cascades:ShortlistRequiresRetainedContingencies', ...
            'Strategy 4 requires cp.contType = 1 for matched candidate evaluations.')
    end
    
    % Iteration history
    iterationHistory = struct('iteration',{},'branchBefore',{}, ...
        'baselineMetrics',{},'selectionMode',{},'candidates',{},'winner',{});
    
    % The CVaR printout
    if useMeanCVaR
        targetStopReason = "mean DNS and CVaR meet the reference target";
    else
        targetStopReason = "the distribution-difference target is met";
    end

    %% Read inputs from obtained results
    initialCfsResults = cfsResults;
    currentCfsResults = cfsResults;
    disDiff     = cfsResults.disDiff;
    lineDNSList = cfsResults.lineDNSList;
    lineFreList = cfsResults.lineFreList;

    currentRisk = [];
    riskTargetNotMet = [];
    % epStatus records the selected policy outcome for every list-EP exit;
    % epRisk remains the detailed mean-CVaR result when that policy is used.
    epTargetMet = [];
    epStopReason = "";
    if useMeanCVaR
        % If reference data are unavailable, the initial result becomes the
        % target before its mean and CVaR are assessed.
        [ cp.Ref ] = setRef( cp, cfsResults );
        currentRisk = evaluateEPRisk(cp,cfsResults,riskSettings);
        epTargetMet = currentRisk.targetMet;
        riskTargetNotMet = ~epTargetMet;
        if ~currentRisk.tailAdequate
            warning('Cascades:InsufficientListEPTailSamples', ...
                ['CVaR%.4g has %.4g effective reference-tail and %.4g simulation-tail observations; ' ...
                 'cp.epRisk.minTailSamples is %d. Increase the number of simulated events before ' ...
                 'interpreting small tail-risk differences.'],100*riskSettings.cvarLevel, ...
                currentRisk.tailMassReference,currentRisk.tailMassSimulation, ...
                riskSettings.minTailSamples)
        end
    elseif ~isempty(disDiff) && ~isnan(disDiff(diffType))
        epTargetMet = disDiff(diffType) >= 0;
    end

    % Preserve the documented two-column shape even when an importance list
    % has no entries. This lets downstream interface code distinguish an
    % empty list from a missing or malformed result.
    if isempty(lineDNSList), lineDNSList = zeros(0,2); end
    if isempty(lineFreList), lineFreList = zeros(0,2); end
    
    % Remove interconnectors from the expansion candidates when requested.
    removeInterconnectors = isfield(cp,'candinterRem') && cp.candinterRem == 1;
    crossBorderReference = data;
    if removeInterconnectors
        [lineDNSList,lineFreList] = filterCrossBorderCandidates(crossBorderReference,data.branch,lineDNSList,lineFreList);
    end

    % Check if contingency selection type is correct
    % if cp.contSel == 3,  cp.contSel = 2;  end
    
    %% Set branch data
    branchOrig = data.branch; %keep copy of the original branch data field
    
    %% Run the EP
    % A positive budget deliberately takes precedence over the risk target:
    % available funds trigger expansion even if the initial risk is adequate.
    % With budget = 0, the risk target and noUpgs determine whether to continue.
    newBranches   = zeros(0,size(branchOrig,2));
    count         = 1;
    [continueExpansion,remainingBudget] = selectCondition( ...
        newBranches,branchOrig,budget,disDiff,diffType,count,noUpgs,riskTargetNotMet);

    % Return the complete interface result when no candidates are available.
    if isempty(lineDNSList) && isempty(lineFreList)
        results = structfun(@(x) [], cfsResults, 'UniformOutput', false);
        results.dnsMode = dnsMode(cp);
        results.lineDNSList = lineDNSList;
        results.lineFreList = lineFreList;
        if isfield(initialCfsResults,'branchProfile')
            results.branchProfile = initialCfsResults.branchProfile;
        end
        results.showBran = zeros(0,size(data.branch,2));
        results.branch = data.branch;
        results.costEP = 0;
        results.disDiff = disDiff;
        if isfield(data,'adjustedRating')
            results.adjustedRating = data.adjustedRating;
        end
        if contType == 1 && all(isfield(cp,{'contBranchList','bfpList'}))
            results.contBranchList = cp.contBranchList;
            results.bfpList = cp.bfpList;
        end
        if budget == 0 && isequal(epTargetMet,true) && (isempty(noUpgs) || noUpgs == 0)
            epStopReason = targetStopReason;
        elseif budget == 0 && isempty(epTargetMet) && ~isempty(noUpgs) && noUpgs == 0
            epStopReason = "the minimum number of upgrades is reached";
        else
            epStopReason = "importance lists are empty";
        end
        results.epStatus = struct('policy',riskSettings.policy,'targetMet',epTargetMet,'stopReason',epStopReason);
        if useShortlist, results.epIterations = iterationHistory; end
        if useMeanCVaR
            currentRisk.stopReason = epStopReason;
            results.epRisk = currentRisk;
        end
        disp('The importance lists are empty, no expansion can be performed!')
        return;
    end

    % Distance-policy candidates need a reference only when an expansion
    % candidate will actually be evaluated.
    if ~useMeanCVaR && continueExpansion,  [ cp.Ref ] = setRef( cp, cfsResults );  end

    if continueExpansion && useMeanCVaR && contType == 2
        warning('Cascades:IndependentListEPContingencies', ...
            ['With contType = 2, expansion candidates currently receive independent random contingencies. ' ...
             'Use contType = 1 for exact mean-CVaR candidate comparisons.'])
    end
    while continueExpansion
        % Keep a copy of the old system branches
        oldSys = data.branch;
        
        %% Stop if no strategy has a remaining candidate
        if isempty(lineDNSList) && isempty(lineFreList)
            epStopReason = "importance lists are exhausted";
            break;
        end
        
        %% Find the potential transmission system expansions
        if useShortlist
            [posSystems,posBranches,branchMaps,candidateSources] = listEPShortlist( ...
                data,cp,currentCfsResults,currentRisk,riskSettings,remainingBudget,crossBorderReference);
        else
            [ systemS, systemF, systemSF, branchS, branchF, branchSF, mapS, mapF, mapSF ] = ...
                potentialSystem( data.branch, lineDNSList, lineFreList, numNB, remainingBudget );
            [posSystems,posBranches,branchMaps] = ...
                selectListExpansionCandidates(strategy,{systemS systemF systemSF}, ...
                {branchS branchF branchSF},{mapS mapF mapSF}, ...
                [~isempty(lineDNSList),~isempty(lineFreList)]);
        end
        if isempty(posSystems)
            if isfinite(remainingBudget)
                if useShortlist
                    epStopReason = "the remaining budget cannot fund any shortlist candidate";
                    disp('The remaining expansion budget cannot fund any shortlist candidate; expansion stops.')
                else
                    epStopReason = "the remaining budget cannot fund the next ranked branch";
                    disp(['The remaining expansion budget cannot fund the ' ...
                        'next ranked branch; expansion stops.'])
                end
            else
                disp('The selected importance strategy has no remaining candidates.')
                epStopReason = "the selected importance strategy has no remaining candidates";
            end
            break;
        end
                
        %% Initiate search: Find the best system expansion
        nCandidates       = numel(posSystems);
        lineDLall         = cell(1,nCandidates);
        lineFLall         = cell(1,nCandidates);
        ResultsAll        = cell(1,nCandidates);
        adjustedRatingAll = cell(1,nCandidates);
        contBranchListAll = cell(1,nCandidates);
        bfpListAll        = cell(1,nCandidates);
        candidateRiskAll  = cell(1,nCandidates);
        if ~useMeanCVaR,  objList = zeros(1,nCandidates);  end

        for i = 1 : nCandidates
            %% Save temp data struct
            dataTemp = data;

            %% Read the candidate topology and map its exact adjusted limits
            dataTemp.branch = posSystems{i};
            dataTemp.adjustedRating = remapAdjustedRating( ...
                oldSys,data.adjustedRating,dataTemp.branch,branchMaps{i});
            adjustedRatingAll{i} = dataTemp.adjustedRating;

            %% Select contingencies and run cascading failure simulations (CFS)
            if contType == 1 % Update the existing contingency list
                cptemp = updateExistCont(cp,branchMaps{i},simHours);
                % Run CFS
                [ cfsResults ] = runCFS( dataTemp, cptemp, [] );
            else % Generate new contingency list
                [ cp.contBranchList, cp.contGenList, cp.contGenListDer, cp.bfpList, cp.gfpList, cp.gdpList ] = ...
                    selectContingencies( cp, bus, dataTemp.branch, dataTemp.gen, bfp );
                % Run CFS
                [ cfsResults ] = runCFS( dataTemp, cp, [] );
            end

            %% Save results
            if useMeanCVaR
                candidateRiskAll{i} = evaluateEPRisk(cp,cfsResults,riskSettings);
            else
                candidateObjective = cfsResults.disDiff(diffType);
                % Positive infinity is an established result when the simulated
                % system has no DNS events. NaN cannot identify a valid winner.
                if isnan(candidateObjective)
                    error('Cascades:InvalidExpansionObjective', ...
                        'Expansion candidate %d returned a NaN objective.',i)
                end
                objList(i) = candidateObjective;
            end
            
            % Remove interconnectors from the lists
            if removeInterconnectors
                [cfsResults.lineDNSList,cfsResults.lineFreList] = ...
                    filterCrossBorderCandidates(crossBorderReference,dataTemp.branch, ...
                    cfsResults.lineDNSList,cfsResults.lineFreList);
            end
            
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

        end

        % Select the best candidate for this iteration. Mean-CVaR targets
        % determine when expansion stops, not whether an individual upgrade
        % is accepted; an intermediate topology may temporarily be worse.
        if useMeanCVaR
            [winner,selectionMode] = selectListEPRiskCandidate(currentRisk,candidateRiskAll);
        else
            [~,winner] = max(objList);
            selectionMode = "distance";
        end

        if useShortlist
            candidates = struct('source',{},'branchRows',{},'addedBranches',{}, ...
                'cost',{},'meanDNS',{},'cvar',{},'cvarLevel',{},'disDiff',{});
            for i = 1:nCandidates
                metrics = ResultsAll{i}.dnsMetrics;
                if useMeanCVaR, metrics = candidateRiskAll{i}; end
                candidates(i) = struct('source',candidateSources{i}, ...
                    'branchRows',posBranches{i},'addedBranches',oldSys(posBranches{i},:), ...
                    'cost',costOfEP(oldSys(posBranches{i},:)), ...
                    'meanDNS',metrics.mean.simulation,'cvar',metrics.cvar.simulation, ...
                    'cvarLevel',metrics.cvarLevel,'disDiff',ResultsAll{i}.disDiff);
            end
            baselineMetrics = currentCfsResults.dnsMetrics;
            if useMeanCVaR, baselineMetrics = currentRisk; end
            iterationHistory(end+1) = struct('iteration',count,'branchBefore',oldSys, ...
                'baselineMetrics',baselineMetrics,'selectionMode',selectionMode, ...
                'candidates',candidates,'winner',winner); %#ok<AGROW>
        end

        % Make decision
        newBranchIt = posBranches{winner};            % branches upgraded in this iteration
        batchCost = costOfEP(oldSys(newBranchIt,:));
        if isfinite(remainingBudget) && batchCost > remainingBudget+expansionBudgetTolerance([batchCost remainingBudget])
            error('Cascades:ExpansionBudgetExceeded', ...
                'The selected expansion batch exceeds the remaining strict budget.')
        end
        data.branch = posSystems{winner};             % new system
        data.adjustedRating = adjustedRatingAll{winner};
        
        % Update the cp structure with the updated contingency list
        if contType == 1
            contBranchList    = contBranchListAll{winner};
            bfpList           = bfpListAll{winner};
            cp.contBranchList = contBranchList;
            cp.bfpList        = bfpList;
        end

        % Save output
        newBranches = [newBranches; oldSys(newBranchIt,:)]; % total branches to be upgraded
        
        % Importance lists
        lineDNSList = lineDLall{winner};       % new line impact on DNS list
        lineFreList = lineFLall{winner};       % new frequency of overload list

        % Results
        results = ResultsAll{winner};
        currentCfsResults = results;
        disDiff = results.disDiff;
        if useMeanCVaR
            currentRisk = candidateRiskAll{winner};
            epTargetMet = currentRisk.targetMet;
            riskTargetNotMet = ~epTargetMet;
        elseif ~isempty(disDiff)
            epTargetMet = disDiff(diffType) >= 0;
        else
            epTargetMet = [];
        end

        % Increase counter
        count  = count + 1;

        [continueExpansion,remainingBudget] = selectCondition( ...
            newBranches,branchOrig,budget,disDiff,diffType,count,noUpgs,riskTargetNotMet);
    end

    %% Update cfsResults data structure if no expansion was performed
    if isempty(newBranches)
        results = structfun(@(x) [], initialCfsResults, 'UniformOutput', false);
        results.dnsMode = dnsMode(cp);
        % Retain the two lists used to build the interface priority table.
        results.lineDNSList = lineDNSList;
        results.lineFreList = lineFreList;
        if isfield(initialCfsResults,'branchProfile')
            results.branchProfile = initialCfsResults.branchProfile;
        end
        results.disDiff = disDiff;
    end

    if strlength(epStopReason) == 0
        if budget > 0
            epStopReason = "the expansion budget is exhausted";
        elseif isequal(epTargetMet,true)
            epStopReason = targetStopReason;
            if ~isempty(noUpgs) && noUpgs > 0 && size(newBranches,1) >= noUpgs
                epStopReason = epStopReason+" and the minimum number of upgrades is reached";
            end
        elseif isempty(epTargetMet) && ~isempty(noUpgs) && size(newBranches,1) >= noUpgs
            epStopReason = "the minimum number of upgrades is reached";
        elseif count > 10
            epStopReason = "the risk-driven iteration limit is reached";
        end
    end

    %% Update data
    data.branchOrig = branchOrig;  % original branch data
    
    %% Cost of the expansion planning
    [ costEP ] = costOfEP( newBranches );
    if budget > 0 && costEP > budget+expansionBudgetTolerance([costEP budget])
        error('Cascades:ExpansionBudgetExceeded', ...
            'The final expansion plan exceeds the strict budget.')
    end
    
    %% Record the results from the importance list based expansion planning
    results.showBran     = newBranches; % total branches to be upgraded
    results.branch       = data.branch; % updated branch topology
    results.costEP       = costEP;      % the cost of the expansion planning (costs for upgrade)
    if isfield(data,'adjustedRating')
        % Keep the final limits and topology together in the result state.
        results.adjustedRating = data.adjustedRating;
    end
    if contType == 1
        if exist('contBranchList','var') && exist('bfpList','var')
            results.contBranchList = contBranchList;
            results.bfpList = bfpList;
        elseif all(isfield(cp,{'contBranchList','bfpList'}))
            results.contBranchList = cp.contBranchList;
            results.bfpList = cp.bfpList;
        end
    end
    results.epStatus = struct('policy',riskSettings.policy,'targetMet',epTargetMet,'stopReason',epStopReason);
    if useShortlist, results.epIterations = iterationHistory; end
    if useMeanCVaR
        currentRisk.stopReason = epStopReason;
        results.epRisk = currentRisk;
    end

end


%% Update the contingency list
function itemp = updateExistCont(cp, branchMap, simHours)
    % Initialize
    itemp = cp;
    % Map every existing contingency to the same physical branch in the
    % final sorted topology.
    contBranchListi = cp.contBranchList;
    for n = 1 : length(simHours)
        contBranchListn = contBranchListi{n};
        for j = 1 : length(contBranchListn)
            sSet = contBranchListn{j}; % single contingency set
            invalidIndex = ~isfinite(sSet) | sSet < 1 | sSet > numel(branchMap.oldToNew) | sSet ~= fix(sSet);
            if any(invalidIndex)
                error('Cascades:InvalidContingencyBranchIndex', ...
                    'A branch contingency index does not identify a row in the pre-expansion topology.')
            end
            originalShape = size(sSet);
            sSet = reshape(branchMap.oldToNew(sSet),originalShape);
            contBranchListn{j} = sSet; % update the set in the list
        end
        contBranchListi{n} = contBranchListn; % update the list for each hour
    end
    itemp.contBranchList = contBranchListi;

    % Align each probability with its exact source circuit. Added parallel
    % circuits inherit the probability of the selected source row.
    bfpListi = cp.bfpList;
    if isempty(bfpListi)
        itemp.bfpList = bfpListi;
    elseif size(bfpListi,1) ~= numel(branchMap.oldToNew)
        error('Cascades:InvalidBranchProbabilityList', ...
            'bfpList must contain one row for every branch in the pre-expansion topology.')
    else
        itemp.bfpList = bfpListi(branchMap.newToOld,:);
    end

    % This update is limited to parallel upgrades of existing branch rows.
end
