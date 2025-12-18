function [ pop ] = nuMutation( pop, mutr_max, mutr_min, mutpop, bet, it, niter, popsize, bounds, numVar )
% NUMUTATION performs non-uniform mutation operation.
% It is a two-step operator, where in the first step, with a given
% probability a chromosome/solution from the population is selected with
% given probability (mutpop) and in the second step a decision variable
% (gene) from the solution is selected with given probability (mutr) and
% mutated non-uniformly. It tunes solution in later stages of evolution.
% Furthermore, the mutation rate (mutr) is decreasing linearly as the 
% iterations count increases.
% NOTE! This operator is used for multi-objective optimization.

% Inputs:
% popsize       the size of the population
% pop           [popsize x Nvar] a population of possible solutions for the selected method
% it            iteration count
% bounds        [Nvar x 2] decision variables bounds
% rest          Optimizer parameters (look at the runGA, runJaya, or runNSGAII scripts)

% Output:
% pop           [popsize x Nvar] the population of possible solutions after mutation

%% History of changes/modifications/upgrades
% When              % Who               % What
% 00.03.2019        B.Gjorgiev          Created / Updated based on previous version, created 2011.

    %% Perform Non-uniform Mutation
    mutr = mutr_max*(1-it/niter) + mutr_min; % linear mutation rate   
    % mutr = mutr_max;                       % mutation rate
    for p = 1 : popsize 
        if rand(1) <= mutpop % select chromosomes to be mutated   
            % Mutation procedure
            for i = 1 : numVar % number of variables in a solution (chromosome)
                if rand(1) < mutr
                    tau = round(rand(1));
                    epselon = (1-it/niter)^bet;
                    delta = 1 - rand(1)^epselon;
                    if tau == 0
                        pop(p,i) = pop(p,i) + delta*(bounds(i,2)-pop(p,i));
                    else
                        pop(p,i) = pop(p,i) - delta*(pop(p,i)-bounds(i,1));
                    end
                end
            end
        end
    end

end