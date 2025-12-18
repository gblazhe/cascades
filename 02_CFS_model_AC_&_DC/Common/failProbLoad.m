function [ p ] = failProbLoad( Loading, model )
% failProbLoad calculates branch failure probability as a function of the
% loading of the branches.

% Inputs:    [n x 1] vector of branch loading in % (only overloaded branches)
%            model falg

% Outputs:  [x x 1] vector of failure probabilities

%% History of changes/modifications/upgrades
% When              % Who               % What
% 01.11.2023        B. Gjorgiev         Created

    %% Parameters
    k1   = 100;  % Lower bound (below this value the failure probability is zero
    k2   = 150;  % Upper bound (above this value the failure probability is one)
    pind = 5e-2; % Initial failure probability (tuning parameter for the exponential model)
    
    %% Models
    if model == 1
        % Linear model
        p = (Loading-k1)/(k2-k1);
    else
        % Exponential model
        p = pind*(pind.^(-(Loading-k1)./(k2-k1)) - 1);
    end
end