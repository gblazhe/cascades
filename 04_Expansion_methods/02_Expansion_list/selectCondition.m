function [ condition, remainingBudget ] = selectCondition( newBranches, branch, budget, ...
    disDiff, diffType, count, noUpgs, riskTargetNotMet )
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
% riskTargetNotMet  optional logical target status supplied by the
%                   mean-CVaR policy; [] retains disDiff-based behavior

% Outputs:      
% condition         0 or 1 feed to the while loop
% remainingBudget   unspent strict budget, or Inf when no usable budget
%                   constraint is active

%% History of changes/modifications/upgrades
% When              % Who               % What
% 00.04.2019        B.Gjorgiev          Created
% 26.07.2026        B.Gjorgiev          Enforced strict positive budgets
% 28.07.2026        B.Gjorgiev          Clarified minimum-upgrade stopping
% 28.07.2026        B.Gjorgiev          Accepted an explicit risk-target status
    
    %% Initialize
    maxRiskIter     = 10; % maximum risk-driven iterations; an explicit minimum can require more
    remainingBudget = Inf;
    COST            = MPTool.brch.COST;
    LENGTH          = MPTool.brch.LENGTH;
    if nargin < 8, riskTargetNotMet = []; end

    if ~isnumeric(budget) || ~isreal(budget) || ~isscalar(budget) || ...
            ~isfinite(budget) || budget < 0
        error('Cascades:InvalidExpansionBudget', ...
            'The expansion budget must be a finite nonnegative scalar.')
    end
    budget = double(budget);

    if ~isempty(noUpgs) && (~isnumeric(noUpgs) || ~isreal(noUpgs) || ~isscalar(noUpgs) || ...
            ~isfinite(noUpgs) || noUpgs < 0 || noUpgs ~= fix(noUpgs))
        error('Cascades:InvalidMinimumUpgrades', ...
            'noUpgs must be empty or a finite nonnegative integer scalar.')
    end

    if ~isempty(riskTargetNotMet) && (~islogical(riskTargetNotMet) || ~isscalar(riskTargetNotMet))
        error('Cascades:InvalidExpansionRiskStatus', ...
            'riskTargetNotMet must be empty or a logical scalar.')
    end

    % Positive and negative infinity retain their established security
    % meaning. NaN cannot provide a valid legacy stopping decision.
    if isempty(riskTargetNotMet) && ~isempty(disDiff) && isnan(disDiff(diffType))
        error('Cascades:InvalidExpansionObjective', ...
            'The selected distribution difference is NaN and cannot control expansion planning.')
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
        tolerance = expansionBudgetTolerance([spentBudget budget]);
        if spentBudget > budget+tolerance
            error('Cascades:ExpansionBudgetExceeded', ...
                'The accumulated expansion cost exceeds the strict budget.')
        end
        remainingBudget = budget-spentBudget;
        if abs(remainingBudget) <= tolerance,  remainingBudget = 0;  end
        condition = remainingBudget > 0;
    else
        if isempty(disDiff) && isempty(noUpgs) && isempty(riskTargetNotMet)
            error('Cascades:MissingExpansionStoppingCriterion', ...
                ['The target security (disDiff=[]) and noUpgs are both empty. ' ...
                 'Provide a security target or set noUpgs to a nonnegative integer.'])
        end

        % Equality means that the risk target has been met. The explicit
        % minimum remains active even after the risk-only iteration limit.
        minimumNotMet = ~isempty(noUpgs) && size(newBranches,1) < noUpgs;
        if isempty(riskTargetNotMet)
            riskTargetNotMet = ~isempty(disDiff) && disDiff(diffType) < 0;
        end
        condition = minimumNotMet || (riskTargetNotMet && count <= maxRiskIter);
    end
end
