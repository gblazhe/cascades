function [ popNew ] = cmReproAl( pop, popsize, par1, par2, cross_rate, cross_point, ...
    mutr_max, mutr_min, mutpop, bet, it, crossType, mutatType, randPop, mpc, cp )
% CMREPROAL is a function that performs crossover and mutation
% independently. After the crossover is performed the mutation is applied
% on selected chromosomes from the population with very low probability of 
% selecting individual variables (mutpop).

% Input:
% pop           [popsize x Nvar] a parent population of possible solutions
% popsize       the size of the population
% par1 & par2   [1 x popsize/2] a vector containing the indices of the parent solutions (chromosomes)
% cp            a data structure containing all of the control parameters
% rest          Optimizer parameters (look at the runGA, runJaya, or runNSGAII scripts)

% Output:       
% popNew        [popsize x Nvar] a child (new) population of possible
%               solutions after reproduction (crossover and mutation)

%% History of changes/modifications/upgrades
% When              % Who               % What
% 00.03.2019        B.Gjorgiev          Created / Updated based on previous version, created 2015.

    %% Initilize variables
    niter      = cp.niter;      % number of iterations
    selMethod  = cp.selMethod;  % method: EP, MC, Max DNS
    bounds     = cp.bounds;     % parameter bounds
    
    %% Crossover
    switch crossType
        case 1
            %BLX-rand crossover
            [ popNew ] = blCrossover( pop, popsize, par1, par2, cross_rate, cross_point, size(pop,2) ); 
        case 2
            %Two-point crossover
            [ popNew ] = tpCrossover( pop, popsize, par1, par2, cross_rate, cross_point, size(pop,2) ); 
    end
    
    %% Mutation (Random-point or Non-uniform)
    switch mutatType
        case 1
            %Random-point mutation
            [ popNew ] = rpMutation( popNew, mutr_max, mutr_min, mutpop, bet, it, niter, popsize, bounds, size(pop,2) ); 
        case 2
            %Non-uniform mutation
            [ popNew ] = nuMutation( popNew, mutr_max, mutr_min, mutpop, bet, it, niter, popsize, bounds, size(pop,2) ); 
        case 3
            %New solution at random
            [ popNew ] = nsMutation( popNew, popsize, mutpop, randPop, mpc, cp );
    end
    
    %% Adjust results according to the selected method
    % selMethod:
    % 1 for expansion
    % 2 for calibration
    % 3 for search of max DNS
    
    % Round the population when integer variables are needed (selMethod 1 and 3)
    if selMethod ~= 2
        popNew = round(popNew);       
    end
    
end