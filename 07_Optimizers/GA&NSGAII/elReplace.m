function [ pop, fitness, obj, coFe, cfsResPop ] = ...
    elReplace( popsize, popAll, fitnessAll, objAll, coFeAll, cfsResPopAll )
% ELREPLACE is an elitist replacement operator used in the NSGAII optimizer.
% The replacement procedure consisting of:
% (1) Deterministic replacement - survival of the first half of the 
%     population. The old and the new population are combined and ranked
%     according to the fitness of each solution. Only the first half is
%     kept, the rest is discarded.
% (2) Substitute replacement - If in the survived population there are 
%     repeating solutions (chromosomes) it keeps only non-repeating 
%     solutions, the repeating solutions are replaced with solutions from
%     the discarded population.

% Inputs:
% popsize       the size of the population
% pop           [popsize x Nvar] a parent population of possible solutions for the selected method
% fitness       [popsize x 7] matrix containing the info of each solution: (1) solution index,
%               (2) objective function 1 values, (3) objective function 2 values, (4) constraint 
%               violation values, (5) feasibility values, (6) non-dominance rank, (7) crowding distance
% obj           [popsize x Nobj] a matrix containing the objective functions values for each solution from the parent population
% coFe          [popsize x 2], where the first column are the constraint violations 
%               and the second column is the feasibility of each solution in the population.
% cfsResPop     a data structure containing the CFS results for each solution from the parent population

% Output:
% pop           [popsize x Nvar] the surviving population of possible solutions for the selected method
% fitness       [popsize x 1] a vector containing the fitness function values for each solution from the surviving population
% obj           [popsize x 1] a vector containing the objective function values for each solution from the surviving population
% cfsResPop     a data structure containing the CFS results for each solution from the surviving population

%% History of changes/modifications/upgrades
% When              % Who               % What
% 00.03.2019        B.Gjorgiev          Created / Upgraded based on the work from Aravind Seshadri: https://ch.mathworks.com/matlabcentral/fileexchange/10429-nsga-ii-a-multi-objective-optimization-algorithm.
%                                       First version created 2013/2014.
    %% Flags
    sr = 0;
    % 0 for not using substitute replacement
    % 1 for using substitute replacement (DEFAULT!)
    
    %% Initialize
    bro = size(fitnessAll,2);
    
    % Sort population based on rank
    fitnessAll = sortrows(fitnessAll,bro-1);
    
    % Find the maximum rank in the current population
    maxRank = max(fitnessAll(:, bro-1));
    
    %% Start adding each front based on rank and crowing distance until the
    % whole population is filled.
    fitness   = zeros(popsize,bro);
    prevIndex = 0;
    for i = 1 : maxRank
        % Get the index for current rank i.e the last the last element in the
        % sorted_chromosome with rank i. 
        currIndex = find(fitnessAll(:, bro-1) == i, 1, 'last' );
        % Check to see if the population is filled if all the individuals with
        % rank i is added to the population. 
        if currIndex > popsize
            % If so then find the number of individuals within the current
            % rank i.
            remaining = popsize - prevIndex;
            % Get information about the individuals in the current rank i.
            tempPop = fitnessAll(prevIndex + 1 : currIndex, :);
            % Sort the individuals with rank i in the descending order based on
            % the crowding distance.
            [~,tempSortIndex] = sort(tempPop(:, bro),'descend');
            % Start filling individuals into the population in descending order
            % until the population is filled.
            for j = 1 : remaining
                fitness(prevIndex+j, :) = tempPop(tempSortIndex(j),:);
            end
            %return;
        elseif currIndex < popsize
            % Add all the individuals with rank i into the population.
            fitness(prevIndex+1 : currIndex, :) = fitnessAll(prevIndex+1 : currIndex, :);
        else
            % Add all the individuals with rank i into the population.
            fitness(prevIndex+1 : currIndex, :) = fitnessAll(prevIndex+1 : currIndex, :);
            %return;
        end
        % Get the index for the last added individual.
        prevIndex = currIndex;
    end
    
    %% Get the best population
    fitnessBest   = fitness;
    popBest       = popAll(fitness(:,1),:);
    objBest       = objAll(fitness(:,1),:);
    coFeBest      = coFeAll(fitness(:,1),:);
    cfsResPopBest = cfsResPopAll(fitness(:,1));
    
    %% Substitute replacement
    if sr == 1
        %% Remember the Worst half of the population
        fitnessWorst   = fitnessAll(~ismember(fitnessAll(:,1),fitnessBest(:,1)),:);
        popWorst       = popAll(fitnessWorst(:,1),:);
        objWorst       = objAll(fitnessWorst(:,1),:);
        coFeWorst      = coFeAll(fitnessWorst(:,1),:);
        cfsResPopWorst = cfsResPopAll(fitnessWorst(:,1));

        %% Check for chromosomes that are repeating in Best population
        pointEq = zeros(1, popsize);
        for p = 1 : popsize-1
            for i = p + 1 : popsize
                if isequal(popBest(p,:), popBest(i,:))
                    pointEq(i) = i;
                end
            end 
        end

        %% Replace the repeating chromosomes with chromosomes from the Worst population
        pp = 0;
        for p = 1 : popsize       
            if pointEq(p)
                pp               = pp + 1;
                popBest(p,:)     = popWorst(pp,:);
                fitnessBest(p,:) = fitnessWorst(pp,:);
                objBest(p,:)     = objWorst(pp,:);
                coFeBest(p,:)    = coFeWorst(pp,:);
                cfsResPopBest(p) = cfsResPopWorst(pp);
            end
        end
    end
    
    %% Assign outputs
    fitness   = fitnessBest;
    pop       = popBest;
    obj       = objBest;
    coFe      = coFeBest;
    cfsResPop = cfsResPopBest;
    
    %% Assign new indices
    fitness(1:popsize) = 1:popsize;
    
end

