function [ popNew ] = cmReproCl( pop, popsize, par1, par2, cross_rate, cross_point, ...
    mutr_max, mutr_min, ~, bet, it, crossType, mutatType, randPop, mpc, cp )
% CMREPROCL is a function that performs crossover and mutation such that
% one portion of the population is created by crossover and the other by 
% mutation. The cross_rate serves as the parameter determining the portions.

% Input:
% pop           [popsize x Nvar] a parent population of possible solutions
% popsize       the size of the population
% par1 & par2   [1 x popsize/2] a vector containing the indices of the parent solutions (chromosomes)
% cp            a data structure containing all of the control parameters
% Optimizer     GA parameters (look at the runGA, runJaya, or runNSGAII scripts)

% Output:       
% popNew        [popsize x Nvar] a child (new) population of possible
%               solutions after reproduction (crossover and mutation)

%% History of changes/modifications/upgrades
% When              % Who               % What
% 00.03.2019        B.Gjorgiev          Created / Upgraded based on: https://ch.mathworks.com/matlabcentral/fileexchange/10429-nsga-ii-a-multi-objective-optimization-algorithm.
%                                       First version created 2012/2013.
% 22.10.2026        B.Gjorgiev          Used the selected pair for each crossover (assisted by Codex, Astra 6.0)

    %% Initialize variables
    niter      = cp.niter;      % number of iterations
    selMethod  = cp.selMethod;  % method: EP, MC, Max DNS
    bounds     = cp.bounds;     % parameter bounds
    
    %% Initialize
    p = 1; %counter
    child = zeros(size(pop));
    while p <= popsize
        % Probability to perform crossover
        if rand(1) < cross_rate %%probability rate
            pair = ceil(p/2);
            %% Crossover (BLX-rand or Two-point)
            % Perform crossover
            switch crossType
                case 1
                    %BLX-rand crossover
                    [ offsprngs ] = blCrossover( pop, 2, par1(pair), par2(pair), 1, cross_point, size(pop,2) );
                case 2
                    %Two-point crossover
                    [ offsprngs ] = tpCrossover( pop, 2, par1(pair), par2(pair), 1, cross_point, size(pop,2) );
            end        

            % Assign the offspring
            child1 = offsprngs(1,:);
            child2 = offsprngs(2,:); 

            % Set the crossover flag. When crossover is performed two children are 
            % generated, while when mutation is performed only only child is generated.
            crossFlag = 1;
            mutFlag   = 0;

        % With 1-cros_rate (in %) probability to perform mutation
        else
            %% Mutation
            % Select at random the parent.
            parent3 = pop(randi(size(pop,1),1),:);

            % Perform the mutation
            switch mutatType
                case 1
                    %Random-point mutation
                    [ child3 ] = rpMutation( parent3, mutr_max, mutr_min, 1, bet, it, niter, 1, bounds, size(pop,2) ); 
                case 2
                    %Non-uniform mutation
                    [ child3 ] = nuMutation( parent3, mutr_max, mutr_min, 1, bet, it, niter, 1, bounds, size(pop,2) ); 
                case 3
                    %New solution at random
                    [ child3 ] = nsMutation( parent3, 1, 1, randPop, mpc, cp );                       
            end

            % Set the crossover flag. When crossover is performed two children are 
            % generate, while when mutation is performed only only child is generated.        
            crossFlag = 0;
            mutFlag   = 1;

        end
        % Keep proper count and appropriately fill the child variable with all
        % the generated children for the particular generation.
        if crossFlag
            child(p,:)   = child1;
            child(p+1,:) = child2;
            p = p + 2;
        elseif mutFlag
            child(p,:) = child3;
            p = p + 1;
        end
    end

    %% Update population
    popNew = child(1:popsize,:);
    
    %% Adjust results according to the selected method
    % selMethod
    % 1 for expansion
    % 2 for calibration
    % 3 for search of max DNS
    
    % Round the population when integer variables are needed (selMethod 1 and 3)
    if selMethod ~= 2
        popNew = round(popNew); 
    end
    
end
