function [ idxOverload ] = hidFailMod( idxOverload, branch, hidProb )
%HIDFAILMOD finds/models the hidden failures, i.e. failures that occur
% after a branch is tripped by the protection. In this case the protection
% may also trip lines that are not overloaded.

% Inputs:
% indOverload       [Nover x 1] the overloaded line(s)/transformer(s)
% branch            the branch data
% hiddProb          probability of hidden failures

% Outputs:
% indOverload       [Nover x 1] the updated overloaded line(s)/transformer(s) including the hidden failures

%% History of changes/modifications/upgrades
% When              % Who               % What
% 24.02.2020        B. Gjorgiev         Created
% 22.10.2026        B. Gjorgiev         Limited hidden failures to online neighbours (assisted by Codex, Astra 6.0)

    %% Find hidden failures
    idxHidAll = [];
    for i = 1 : length(idxOverload)
        busesi    = branch(idxOverload(i),[1 2]); % the buses where the selected contingency is connected                   
        idxConn   = find(branch(:,MPTool.brch.BR_STATUS) == 1 & ...
            (ismember(branch(:,1),busesi) | ismember(branch(:,2),busesi))); % find the index of all branches in the contingency set connected to any of the buses
        prob      = rand(1,length(idxConn));     % assign a probability for each line index,uniform distribution
        idxHid    = idxConn(prob <= hidProb);    % the hidden failure associated with the current branch "i"
        idxHidAll = [idxHidAll; idxHid];         % all hidden failures
    end
    idxOverload   = [idxOverload; idxHidAll];    % add the hidden failures
    idxOverload   = unique(idxOverload,'first'); % remove repeating indices
    
end

