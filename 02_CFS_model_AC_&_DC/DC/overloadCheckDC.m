function [ idxOverload ] = overloadCheckDC( mpc, branTripType, branFailMethod, hidFail, hidProb, RATE )
% OVERLOADCHECK this function checks the line overload based on the line
% maximum allowed flow. Two line tripping methods exist: 
% (1) all overloaded lines are tripped at ones; 
% (2) one overloaded line is tripped at a time.

% Inputs:
% mpc               the data structure of the power system
% olMethod          the overload method
% hidFail           the flag that controls the use of the hidden failure model
% hidProb           the probability of hidden failures
% the rest          mpc structure column identifiers

% Outputs:
% indOverload       [Nover x 1] the overloaded line(s)/transformer(s)

%% History of changes/modifications/upgrades
% When              % Who               % What
% 08.08.2019        B. Gjorgiev         Created / Based on the AC overload check
% 18.08.2023        B. Gjorgiev         Modified with adjusted ratings
% 03.11.2023        B. Gjorgiev         Upgraded with stochastic failures
% 00.05.2025        B. Akbari           Upgraded for DC lines consideration
% 15.12.2025        B. Gjorgiev         Small indexing updates
% 22.10.2026        B. Gjorgiev         Excluded disconnected branches from protection (assisted by Codex, Astra 6.0)

    %% Initialize
    % Get index notations
    F_BUS = MPTool.brch.F_BUS;
    BR_B  = MPTool.brch.BR_B;
    
    % Get branch data
    branch = mpc.branch;
    online = branch(:,MPTool.brch.BR_STATUS) == 1;
    
    % Update the branch data which holds the adjusted branch ratings
    mpc.adjustedRating = mpc.adjustedRating(ismember(mpc.adjustedRating(:,F_BUS:BR_B), mpc.branch(:,F_BUS:BR_B),'rows'),:);

    %% Find lines to be tripped
    idxOverload = []; % clear the overload line
    
    % Deterministic disconnection
    if branTripType == 0
        % Get flows and ratings
        [maxFlow, rating] = calcFlowsAndRatings(mpc.branch, mpc.adjustedRating, RATE);
        maxFlow(~online) = -Inf; % disconnected branches cannot trip

        % Method 1: All overloaded lines are tripped at the same time
        if branFailMethod == 1
            % Find all overloaded branches
            idxOverload = find(maxFlow > rating + 0.001); %disconnected branches
            
        % Method 2: One line is tripped at a time
        elseif branFailMethod == 2                     
            % Find the most loaded line(s) with respect to its rating
            [~, indTemp] = max(maxFlow./rating);
            
            % Find the line(s) with the highest overload
            if maxFlow(indTemp) > rating(indTemp) + 0.001
                idxOverload = indTemp; % index of the overloaded lines/transformers             
            end
        end
        
    % Stochastic disconnection
    elseif branTripType > 0
        % Linear model:      branTripType == 1
        % Exponential model: branTripType == 2
        
        % Get flows and ratings
        [maxFlow, rating] = calcFlowsAndRatings(mpc.branch, mpc.branch, RATE);
        maxFlow(~online) = -Inf; % disconnected branches cannot trip

        % Find all overloaded branches
        overloads = find(maxFlow > rating + 0.001); %disconnected branches

        % Calculate overloads in %
        Load = 100*maxFlow(overloads)./rating(overloads);

        % Calculate the probability (Linear or Exponential model)
        prob = failProbLoad(Load, branTripType);
        
        % Sample the failures
        idxOverload = overloads(rand(length(prob),1) < prob);

    end
    
    % Implement hidden failures
    if hidFail,  idxOverload = hidFailMod( idxOverload, branch, hidProb );  end
            
    % NOTE: adjusted stands for line ratings that have been multiplied
    % with the line rating threshold coefficient, btr.
    % NOTE: the +0.001 is added to avoid tripping lines due to numerical
    % imprecision.
end