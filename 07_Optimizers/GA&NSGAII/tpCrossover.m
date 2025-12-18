function  [ pop ] = tpCrossover( pop, popsize, par1, par2, ~, ~, numVar )
% TPCROSSOVER selects two points in the chromosomes of the parents and 
% swaps the variables among the parents, creating two new chromosomes.

% Input:
% pop           [popsize x Nvar] a parent population of possible solutions
% popsize       the size of the population
% par1 & par2   [1 x popsize/2] a vector containing the indices of the
%               parent solutions (chromosomes)
% rest          GA parameters (look at the runGA, runJaya, or runNSGAII scripts)

% Output:       
% popNew        [popsize x Nvar] a child (new) population of possible solutions

%% History of changes/modifications/upgrades
% When              % Who               % What
% 00.03.2019        B.Gjorgiev          Created / Updated based on previous version, created 2015.

%% Initiate
    matePop = [par1, par2];
    crosSLpop = zeros(popsize, numVar);
    for p = 1 : 2 : popsize  
        parPos1 = ceil(popsize*rand); %select the position of the first parent       
        parPos2 = ceil(popsize*rand); %select the position of the second parent        
        % Make sure both the parents are not the same. 
        k = 0;
        while isequal(matePop(parPos1),matePop(parPos2)) && k < 100
            parPos1 = ceil(popsize*rand);
            k = k + 1;
        end
        
        % Select the parents
        parent1 = pop(matePop(parPos1),:); %select the first parent
        parent2 = pop(matePop(parPos2),:); %select the second parent
        
        %Select the point of variable swap
        twopoint = sort(ceil(rand(1,2)*numVar));
        
        % Perform two point crossover
        child1 = parent1; 
        child2 = parent2;
        child1(:,twopoint(1):twopoint(2)) = parent2(:,twopoint(1):twopoint(2));
        child2(:,twopoint(1):twopoint(2)) = parent1(:,twopoint(1):twopoint(2));
        
        % Fill the new population
        crosSLpop(p,:) = child1;
        crosSLpop(p+1,:) = child2;
    end 
    pop = crosSLpop;
    
end