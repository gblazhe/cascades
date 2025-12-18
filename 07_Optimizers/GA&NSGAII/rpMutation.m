function [ pop ] = rpMutation( pop, mutr_max, mutr_min, mutpop, ~, it, niter, popsize, bounds, numVar )
% RPMUTATION performs uniform mutation operation.
% It is a two-step operator, where in the first step, with a given
% probability a chromosome/solution from the population is selected with
% given probability (mutpop) and in the second step a decision variable
% (gene) from the solution is selected with given probability (mutr) and
% mutated uniformly, i.e. the selected variable is replaced with a new
% variable in the range [vmin vmax]. 
% Furthermore, the mutation rate (mutr) is decreasing linearly as the 
% iterations count increases.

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
% 00.03.2019        B.Gjorgiev          Created / Updated based on previous version, created 2010.

    %% Perform Random-point Mutation
    mutr = (mutr_max-mutr_min)*(1-it/niter) + mutr_min; % linear mutation rate   
    % mutr = mutr_max;                                  % static mutation rate
    
    for p = 1 : popsize 
        if rand(1) <= mutpop %select chromosomes to be mutated   
            % Mutation procedure
            for i = 1 : numVar %number of variables in a solution (chromosome)
                if rand(1) < mutr
                    pop(p,i) = bounds(i,1) + rand*(bounds(i,2)-bounds(i,1));
                end
            end
        end
    end
end