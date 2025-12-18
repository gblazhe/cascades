function [ rDispatch ] = distributeReserves( reserves, delta, ramp  )
%RESERVESDISPATCH assures proportional distribution of reserves according to
%the ramp rates of the units

% Inputs:
% reserves         [Nunit_dis x 1] the amount of reserves of each dispatchable unit
% delta            power mismatch
% ramp             [Nunit_dis x 1] ramp rate of each dispatchable unit

% Outputs:
% rDispatch        [Nunit_dis x 1] utilization of the available reserves from each dispatchable generator

%% History of changes/modifications/upgrades
% When              % Who               % What
% 00.00.2018        B. Gjorgiev         Created

%% Initiate
    delta  = abs(delta);
    rDispatch = zeros(length(reserves),1);
    while delta > 0.0001 % this small number is used as a tolerance, in case we redispatch power available and the delta P are identical
        dR = zeros(1,length(reserves));
        rD = delta*(ramp./sum(ramp)); %reserves dispatch proportional to ramp up rate
        for i = 1 : length(reserves)
            if reserves(i) - rD(i) < 0       
                dR(i) = rD(i) - reserves(i); %remaining delta per unit
                rD(i) = reserves(i); %new reserves dispatch
                reserves(i) = 0; %no remaining reserves for the unit
                ramp(i) = 0; %do no participate in reserves
            else
                reserves(i) = reserves(i) - rD(i);
            end
        end
        delta = sum(dR);
        rDispatch = rDispatch + rD;
    end
    % rDispatch =  rDispatch';
end

