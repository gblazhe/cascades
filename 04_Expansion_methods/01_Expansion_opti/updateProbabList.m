function [ bfpListNew ] = updateProbabList( solution, bfpList )
%UPDATEPROBABLIST updates the branch failure probability lists given that
% new branches were added to the branch list.

% Inputs:
% solution      [1 x Nbranch] a vector of integers pointing to each branch (0 for no action, 
%               1 for 1 upgrade/build, 2 for two upgrades/builds, etc.)
% bfpList       [Nbranches x 1] a vector containing the line failure probabilities

% Outputs:      
% bfpListNew    [Nbranch x 1] a vector containing the updated branch failure probabilities

%% History of changes/modifications/upgrades
% When              % Who               % What
% 15.08.2023        B.Gjorgiev          Created

    %% Execute
    % Check the format of the input and correct if not standard
    if length(solution) < length(bfpList)
       temp = zeros(1,length(bfpList));
       temp(solution) = 1;
       solution = temp;
    end
    
    % Update list
    bfpListNew = bfpList; adds = 0;
    for j = 1 : size(bfpList,1)
        numBr = solution(j);
        if numBr > 0
            addProb = bfpList(j);
            addProb = repmat(addProb,numBr,1); % if more than one upgrade
            bfpListNew = insertrows(bfpListNew,addProb,j+adds);
            adds = adds + numBr;
        end       
    end
end

