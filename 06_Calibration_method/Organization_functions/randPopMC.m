function [ pop ] = randPopMC( cp )
%RANDPOPMC creates the population when model calibration is performed. In
%this case the initial population is created of random real numbers.

% Inputs:
% cp            a data structure containing all of the control parameters

% Outputs:      
% pop           [popsize x Nvar] a population of possible solutions for the MC method
%               Nvar is equal to the number of all line rating parameters and/or the
%               failure probability of the lines/transformers

%% History of changes/modifications/upgrades
% When              % Who               % What
% 00.04.2019        B.Gjorgiev          Created

    %% Initialize parameters
    popsize = cp.popsize; % the size of the population
    bounds  = cp.bounds;  % boundaries of the decision variables
    
    %% Create the initial population
    pop = zeros(popsize, size(bounds,1));
    for i = 1 : popsize
        for j = 1 : size(bounds,1)             
            pop(i,j) = rand*(bounds(j,2)-bounds(j,1)) + bounds(j,1);          
        end     
    end
    
end