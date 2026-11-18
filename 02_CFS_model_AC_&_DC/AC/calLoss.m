function [ aLosses ] = calLoss( mpcIsland, PD, PF, PT, cancLosses, cfsMode )
% CALLOSS calculates the loses depending on input parameters

% Inputs:
% mpcIsland         the mpc data structure of the current island
% cancLosses        the losses cancellation type
% cfsMode           1 for AC (default), 2 for DC approximation (HVDC losses only)
% the rest          mpc structure column identifiers

% Outputs:
% aLosses           the losses

%% History of changes/modifications/upgrades
% When              % Who               % What
% 00.00.2018        B. Gjorgiev         Created
% 07.11.2025        B. Gjorgiev         Updated for robustness
% 22.10.2026        B. Gjorgiev         Included converter losses with MATPOWER DC signs (assisted by Codex, Astra 6.0)
% 17.11.2026        B. Gjorgiev         Allowed zone preparation before dispatch exists (assisted by Codex, Astra 6.0)

    %% Assess losses
    if nargin < 6, cfsMode = 1; end
    
    % If unrealistic slack bus output followed by unrealistic losses
    if cancLosses == 1 
        aLosses = 0;
        return
    end
    isDc = MPTool.getBranchType(mpcIsland.branch);
    onlineDc = isDc & mpcIsland.branch(:,MPTool.brch.BR_STATUS) == 1;
    
    % DC approximation omits AC line losses but retains configured HVDC losses.
    if cfsMode == 2
        aLosses = sum(mpcIsland.branch(onlineDc, PF) - mpcIsland.branch(onlineDc, PT));

    % If power flow exists
    elseif abs(sum(mpcIsland.branch(~isDc,PF) - mpcIsland.branch(~isDc,PT))) > 0 ...
            || any(any(mpcIsland.branch(onlineDc,[PF PT]) ~= 0))
        % AC terminal flows are injections; DC PT is delivered power.
        aLosses = sum(mpcIsland.branch(~isDc, PF) + mpcIsland.branch(~isDc, PT)) ...
                + sum(mpcIsland.branch(onlineDc, PF) - mpcIsland.branch(onlineDc, PT));

    % Only supplied AC dispatch can use this estimate before a power flow.
    % Internally dispatched inputs have no disMethod during zone preparation.
    elseif isfield(mpcIsland,'disMethod') && strcmp(mpcIsland.disMethod,'AC')
        aLosses = 0.02 * sum(mpcIsland.bus(:,PD));
        % NOTE: this is a last resort. One should take care that the branch
        % flows are present.
    
    % Otherwise
    else
        aLosses = 0;
        
    end
    
end
