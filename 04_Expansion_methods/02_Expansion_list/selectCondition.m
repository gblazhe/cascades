function [ condition, remainingBudget ] = selectCondition( newBranches, branch, budget, ...
    disDiff, diffType, count, noUpgs )
%SELECTCONDITION selects the condition under which the execution of the
%Importance List based EP method will be executed.

% Inputs:
% newBranches       [Nupgrade x Nproperties] branches selected for upgrade
% branch            [Nbranch x Nproperties] a matrix containing all line properties
% budget            expansion budget; a positive value activates budget-driven
%                   expansion and takes precedence over risk/noUpgs stopping
% disDiff           distributions difference [1x2], containing the output of the distributions difference calculations
% diffType          which of the two provided disDiff to be used 1 or 2
% count             counter in the while loop
% noUpgs            minimum number of upgrades

% Outputs:      
% condition         0 or 1 feed to the while loop
% remainingBudget   unspent strict budget, or Inf when no usable budget
%                   constraint is active

%% History of changes/modifications/upgrades
% When              % Who               % What
% 00.04.2019        B.Gjorgiev          Created
% 26.07.2026        B.Gjorgiev          Enforced strict positive budgets
    
    %% Initialize
    maxIter = 10; % the maximum number of expansions/iterations
    remainingBudget = Inf;
    COST = MPTool.brch.COST;
    LENGTH = MPTool.brch.LENGTH;

    if ~isscalar(budget) || ~isfinite(budget) || budget < 0
        error('Cascades:InvalidExpansionBudget', ...
            'The expansion budget must be a finite nonnegative scalar.')
    end
    
    %% Initiate
    if budget > 0
        % Budget-driven mode: expansion continues while ranked investments fit
        % within the strict cap, irrespective of the current risk difference.
        if size(branch,2) < LENGTH
            error('Cascades:MissingExpansionCostData', ...
                ['A positive expansion budget requires branch cost and ' ...
                 'length data.'])
        end
        hasValidCostData = all(isfinite(branch(:,COST))) && all(branch(:,COST) > 0) && ...
            all(isfinite(branch(:,LENGTH))) && all(branch(:,LENGTH) > 0);
        if ~hasValidCostData
            error('Cascades:InvalidExpansionCostData', ...
                ['A positive expansion budget requires finite positive ' ...
                 'cost and length values for every branch.'])
        end
        spentBudget = costOfEP(newBranches);
        if spentBudget > budget
            error('Cascades:ExpansionBudgetExceeded', ...
                'The accumulated expansion cost exceeds the strict budget.')
        end
        remainingBudget = budget-spentBudget;
        condition = spentBudget < budget;
    elseif ~isempty(disDiff) && ~isempty(noUpgs)
        if count == 0 && disDiff(diffType)>=0
            condition = 0;
        else
            condition = (disDiff(diffType)<=0 && count<=maxIter) || size(newBranches,1)<noUpgs;
        end
    elseif ~isempty(disDiff) && isempty(noUpgs)
        condition = disDiff(diffType)<=0 && count<=maxIter;
    elseif isempty(disDiff) && ~isempty(noUpgs)
        condition = size(newBranches,1) <= noUpgs;
    else
        error('ERROR! The target security (disDiff=[]) and noUpgs are both empty variables! Set at least the minimum number of upgrades to be a positive integer number, e.g. noUpgs = 2.')
    end
end
