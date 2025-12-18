function [ surfDiff ] = numint( x1, y1, x2, y2 )
% NUMINT calculates the difference between the areas below the risk curves.
% The areas are calculated using Trapezoidal numerical integration. 

% Inputs:
% Distribution 1: data
% x1        [1 x Nevents] a vector of events - x-axis
% y1        [1 x Nevents] a distribution of the x1 events - y-axis
% Distribution 2: simulations
% x2        [1 x Nevents] a vector of events - x-axis
% y2        [1 x Nevents] a distribution of the x2 events - y-axis

% Outputs:
% surfDiff   the Area difference (difference between the areas below the risk curves)

%% History of changes/modifications/upgrades
% When              % Who               % What
% 14.07.2022        B. Gjorgiev         Created
    
    %% Convert NaN
    x1(isnan(x1))=0;
    x2(isnan(x2))=0;
    y1(isnan(y1))=0;
    y2(isnan(y2))=0;
    
    %% Calculate the surface under the curves
    surfRef = trapz(x1,y1); % surface under the reference risk curve
    surfSim = trapz(x2,y2); % surface under the simulated risk curve
    
    %% Calculate the surface difference
    surfDiff = surfRef - surfSim;

end