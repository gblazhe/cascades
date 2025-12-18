function [ pop ] = nsMutation( pop, popsize, mutpop, randPop, ~, cp )
% NSMUTATION creates a new solution by random. This function is not 
% performing any of the classical mutation operations, but instead is 
% creating a new solutions at random.

% Inputs:
% popsize       the size of the population
% pop           [popsize x Nvar] a population of possible solutions for the selected method
% mpc           the power system data
% cp            the control parameter data structure
% rest          Optimizer (look at the runGA, runJaya, or runNSGAII scripts)

% Output:
% pop           [popsize x Nvar] the population of possible solutions after mutation

%% History of changes/modifications/upgrades
% When              % Who               % What
% 00.03.2019        B.Gjorgiev          Created

%% Initiate
    cp.popsize = 1;
    for p = 1 : popsize 
        if rand(1) <= mutpop % select chromosomes to be replaced  
            % Mutation procedure
            pop(p,:) = randPop( cp );
        end
    end

end