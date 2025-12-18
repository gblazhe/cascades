function [ aLosses ] = calLoss( mpcIsland, PD, PF, PT, cancLosses )
% CALLOSS calculates the loses depending on input parameters

% Inputs:
% mpcIsland         the mpc data structure of the current island
% cancLosses        the losses cancellation type
% the rest          mpc structure column identifiers

% Outputs:
% aLosses           the losses

%% History of changes/modifications/upgrades
% When              % Who               % What
% 00.00.2018        B. Gjorgiev         Created
% 07.11.2025        B. Gjorgiev         Updated for robustness

    %% Assess losses
    
    % If unrealistic slack bus output followed by unrealistic losses
    if cancLosses == 1 
        aLosses = 0;
    
    % If power flow exists
    elseif abs(sum(mpcIsland.branch(:,PF) - mpcIsland.branch(:,PT))) > 0
        % Keep only AC branches (TYPE == 0)
        mask = mpcIsland.branch(:, MPTool.brch.TYPE) == 0;
        % Compute total branch active power losses (MW)
        aLosses = sum(mpcIsland.branch(mask, PF) + mpcIsland.branch(mask, PT));

    % If the dispatch is AC but no power flow exists 
    elseif strcmp(mpcIsland.disMethod,'AC')
        aLosses = 0.02 * sum(mpcIsland.bus(:,PD));
        % NOTE: this is a last resort. One should take care that the branch
        % flows are present.
    
    % Otherwise
    else
        aLosses = 0;
        
    end
    
end