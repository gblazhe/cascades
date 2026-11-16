function [ rDispatch ] = distributeReserves( reserves, delta, ramp  )
% DISTRIBUTERESERVES Allocate available capacity using ramp-rate weights.
% When remaining eligible units have no positive ramp weight, allocate by
% their remaining capacity. Zero ramp data do not disable static reserves;
% this allocation has no elapsed-time or ramp-delivery interpretation.

% Inputs:
% reserves         [Nunit_dis x 1] the amount of reserves of each dispatchable unit
% delta            power mismatch
% ramp             [Nunit_dis x 1] ramp rate of each dispatchable unit

% Outputs:
% rDispatch        [Nunit_dis x 1] utilization of the available reserves from each dispatchable generator

%% History of changes/modifications/upgrades
% When              % Who               % What
% 00.00.2018        B. Gjorgiev         Created
% 15.11.2026        B. Gjorgiev         Handled zero ramp weights after capacity saturation (assisted by Codex, Astra 6.0)

%% Initiate
    reserves = max(reserves(:),0);
    ramp = max(ramp(:),0);
    delta = min(abs(delta),sum(reserves));
    rDispatch = zeros(size(reserves));
    while delta > 0.0001
        weights = ramp;
        weights(reserves <= 0) = 0;
        if ~any(weights > 0)
            weights = reserves;
        end
        if ~any(weights > 0), break, end
        rD = min(reserves,delta*weights/sum(weights));
        rDispatch = rDispatch + rD;
        reserves = max(reserves-rD,0);
        delta = max(delta-sum(rD),0);
    end
end

