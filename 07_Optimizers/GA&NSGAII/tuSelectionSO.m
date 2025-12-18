function [ par1, par2 ] = tuSelectionSO( fitness, ~, tSize )
% TUSELECTIONSO is a tournament selection operator: compares two or more
% individuals according the fitness, the better solutions wins the
% tournament. This operator is designed for single-objective optimization
% problems, where the fitness of the solution is used to measure which 
% solution is a better solution.
% NOTE! This operator is used for single objective optimization.

% Input:
% fitness       [popsize x 7] matrix containing the info of each solution: (1) solution index,
%               (2) objective function 1 values, (3) objective function 2 values, (4) constraint 
%               violation values, (5) feasibility values, (6) non-dominance rank, (7) crowding distance
% tSize         tournament size

% Output:
% par1 & par2   [1 x popsize/2] a vector containing the indices of the
%               parent solutions (chromosomes)

%% History of changes/modifications/upgrades
% When              % Who               % What
% 00.03.2019        B.Gjorgiev          Created / Upgraded based on: https://ch.mathworks.com/matlabcentral/fileexchange/10429-nsga-ii-a-multi-objective-optimization-algorithm.
%                                       First version created 2012/2013.

    %% Create mating pool
    % Initialize
    popsize = length(fitness);
    matePop = zeros(1,popsize);    
    canFit = zeros(1,tSize);  
    for p = 1 : popsize
        candidate = zeros(1,tSize);
        for j = 1 : tSize
            candidate(j) = round(popsize*rand); %select individual at random
            if candidate(j) == 0 %make sure that the individual is not 0
                candidate(j) = 1;
            end
            if j > 1 %make sure that the candidates are not the same
                while any(candidate(1 : j - 1) == candidate(j))
                    candidate(j) = round(popsize*rand);
                    if candidate(j) == 0
                        candidate(j) = 1;
                    end
                end                
            end
        end
        
        % Collect information about the selected candidates
        for j = 1 : tSize %collect the fitness value of each candidate
            canFit(j) = fitness(candidate(j));
        end
        minCand = find(canFit == min(canFit)); %find the candidate with lower fitness
        
        % If both candidates have the same fitness, select the candidate by random
        if length(minCand) ~= 1
            minCand = ceil(tSize*rand);
            matePop(p) = candidate(minCand);
        else
            matePop(p) = candidate(minCand);
        end
    end
    
    %% Select parents
    par1 = zeros(1,round(popsize/2));
    par2 = zeros(1,round(popsize/2));
    for i = 1 : round(popsize/2)
        % Select the first parents
        pickPa1 = randi(size(matePop,2),1);
        % Select the second parent
        pickPa2 = randi(size(matePop,2),1);
        % Make sure both the parents are not the same
        while isequal(matePop(pickPa1),matePop(pickPa2))
            pickPa2 = randi(size(matePop,2),1);
        end
        par1(i) = pickPa1;
        par2(i) = pickPa2;
    end
    
end