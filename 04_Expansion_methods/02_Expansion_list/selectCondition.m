function [ condition ] = selectCondition( newBranches, branch, budget, ...
    disDiff, diffType, count, noUpgs )
%SELECTCONDITION selects the condition under which the execution of the
%Importance List based EP method will be executed.

% Inputs:
% branch            [Nbranch x Nproperties] a matrix containing all line properties
% newBranches       [Nupgrade x Nproperties] a matrix containing the properties of the branches to be upgraded             the number of new lines/transformers, i.e. branches to be upgraded at each step
% budget            expansion budget
% disDiffF          distributions difference [1x2], containing the output of the distributions difference calculations
% diffType          which of the two provided disDiff to be used 1 or 2
% count             counter in the while loop
% noUpgs            minimum number of upgrades

% Outputs:      
% condition         0 or 1 feed to the while loop

%% History of changes/modifications/upgrades
% When              % Who               % What
% 00.04.2019        B.Gjorgiev          Created
    
    %% Initialize
    maxIter = 10; % the maximum number of expansions/iterations
    
    %% Initiate
    if budget>0 && size(branch,2)>21 && ~any(branch(:,22)<0) && ~any(branch(:,22)==0) %if budget and cost data is available
        condition = costOfEP( newBranches ) < budget;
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