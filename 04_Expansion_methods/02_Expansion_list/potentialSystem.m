function [ systemS, systemF, systemSF, branchS, branchF, branchSF, mapS, mapF, mapSF ] = ...
    potentialSystem( branch, lineDNSList, lineFreList, numNB, remainingBudget )
% POTENTIALSYSTEM creates potential transmission system configurations based
% on the importance lists

% Inputs:
% branch            [Nbranch x Nproperties] a matrix containing all line properties
% lineDNSList       a matrix containing the line index (first column) and line importance (second column)
% lineFreList       a matrix containing the line index (first column) and line importance (second column)     
% numNB             the requested number of branches to upgrade at each step
% remainingBudget   strict unspent budget; Inf when no budget is active

% Outputs:      
% systemS, F, SF    [Nbranch x Nproperties] a matrix containing all line properties, including the branches to be upgraded
% branchS, F, SF    branch-row index vectors selected by each strategy
% mapS, F, SF       source-row mappings for contingency and probability updates

%% History of changes/modifications/upgrades
% When              % Who               % What
% 00.00.2017        B.Gjorgiev          Created
% 26.07.2026        B.Gjorgiev          Decoupled the three strategy lists
% 26.07.2026        B.Gjorgiev          Enforced ranked-prefix affordability

    if nargin < 5
        remainingBudget = Inf;
    end
    if ~isnumeric(numNB) || ~isreal(numNB) || ~isscalar(numNB) || ...
            ~isfinite(numNB) || numNB < 1 || numNB ~= fix(numNB)
        error('Cascades:InvalidExpansionBatchSize', ...
            'numNB must be a positive integer.')
    end

    %% Preserve importance order until affordability has been decided
    rankedS = unique(lineDNSList(:,1),'stable');
    rankedF = unique(lineFreList(:,1),'stable');

    rankedS = rankedS(1:min(numNB,numel(rankedS)));
    rankedF = rankedF(1:min(numNB,numel(rankedF)));
    rankedSF = interleaveUnique(lineDNSList(:,1),lineFreList(:,1),numNB);

    rankedS = affordablePrefix(branch,rankedS,remainingBudget);
    rankedF = affordablePrefix(branch,rankedF,remainingBudget);
    rankedSF = affordablePrefix(branch,rankedSF,remainingBudget);

    % Topology construction uses sorted row indices, but ranking and budget
    % decisions above use the original importance order.
    branchS = sort(rankedS);
    branchF = sort(rankedF);
    branchSF = sort(rankedSF);

    %% Create each strategy topology independently
    [ systemS, systemF, systemSF, mapS, mapF, mapSF ] = updateBranchList( branch, branchS, branchF, branchSF );
end


%% Build the hybrid ranking by alternating both source lists
function selected = interleaveUnique(rankedS,rankedF,numNB)
    rankedS = unique(rankedS(:),'stable');
    rankedF = unique(rankedF(:),'stable');
    selected = zeros(0,1);
    depth = 1;
    maxDepth = max(numel(rankedS),numel(rankedF));

    while numel(selected) < numNB && depth <= maxDepth
        if depth <= numel(rankedS) && ~ismember(rankedS(depth),selected)
            selected(end+1,1) = rankedS(depth); %#ok<AGROW>
        end
        if numel(selected) < numNB && depth <= numel(rankedF) && ~ismember(rankedF(depth),selected)
            selected(end+1,1) = rankedF(depth); %#ok<AGROW>
        end
        depth = depth + 1;
    end
end


%% Retain only the leading ranked branches that fit the remaining budget
function selected = affordablePrefix(branch,rankedSelection,remainingBudget)
    selected = rankedSelection(:);
    if ~isnumeric(remainingBudget) || ~isreal(remainingBudget) || ...
            ~isscalar(remainingBudget) || isnan(remainingBudget) || ...
            remainingBudget < 0 || remainingBudget == -Inf
        error('Cascades:InvalidRemainingExpansionBudget', ...
            ['The remaining expansion budget must be nonnegative and ' ...
             'either finite or positive infinity.'])
    end
    remainingBudget = double(remainingBudget);
    if isinf(remainingBudget) || isempty(selected)
        return;
    end

    COST = MPTool.brch.COST;
    LENGTH = MPTool.brch.LENGTH;
    if size(branch,2) < LENGTH
        error('Cascades:MissingExpansionCostData', ...
            'Branch cost and length data are required to enforce a budget.')
    end
    lineCosts = branch(selected,COST).*branch(selected,LENGTH);
    if any(~isfinite(lineCosts)) || any(lineCosts <= 0)
        error('Cascades:InvalidExpansionCostData', ...
            'Expansion line costs must be finite and positive.')
    end

    cumulativeCosts = cumsum(lineCosts);
    tolerance = expansionBudgetTolerance([cumulativeCosts; remainingBudget]);
    affordableCount = find(cumulativeCosts <= remainingBudget+tolerance,1,'last');
    if isempty(affordableCount)
        selected = zeros(0,1);
    else
        selected = selected(1:affordableCount);
    end
end
