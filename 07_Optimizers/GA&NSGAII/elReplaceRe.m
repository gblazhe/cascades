function [ pop, fitness, obj, cfsResPop ] = elReplaceRe( popsize, pop, fitness, obj, ...
            cfsResPop, popNew, fitnessNew, objNew, cfsResPopNew )
% ELREPLACERE is and GA based replacement procedure consisting of:
% (1) Deterministic replacement - survival of the first half of the 
%     population. The old and the new population are combined and ranked
%     according to the fitness of each solution. Only the first half is
%     kept, the rest is discarded.
% (2) Substitute replacement - If in the survived population there are 
%     repeating solutions (chromosomes) it keeps only non-repeating 
%     solutions, the repeating solutions are replaced with solutions from
%     the discarded population.

% Inputs: Old and new populations and their related result structures
% popsize           the size of the population
% Parent population:
% pop               [popsize x Nvar] a parent population of possible solutions for the selected method
% fitness           [popsize x 1] a vector containing the fitness function values for each solution from the parent population
% obj               [popsize x 1] a vector containing the objective function values for each solution from the parent population
% cfsResPop         a data structure containing the CFS results for each solution from the parent population
% Child population:
% popNew            [popsize x Nvar] the child population of possible solutions for the selected method
% fitnessNew        [popsize x 1] a vector containing the fitness function values for each solution from the child population
% objNew            [popsize x 1] a vector containing the objective function values for each solution from the child population
% cfsResPopNew      a data structure containing the CFS results for each solution from the child population

% Output: The surviving population and its related result structures
% pop               [popsize x Nvar] the surviving population of possible solutions for the selected method
% fitness           [popsize x 1] a vector containing the fitness function values for each solution from the surviving population
% obj               [popsize x 1] a vector containing the objective function values for each solution from the surviving population
% cfsResPop         a data structure containing the CFS results for each solution from the surviving population

%% History of changes/modifications/upgrades
% When              % Who               % What
% 00.03.2019        B.Gjorgiev          Created / Updated based on previous version, created 2009.

    %% Flags
    sr = 1;
    % 0 for not using substitute replacement
    % 1 for using substitute replacement (DEFAULT!)
    
    %% Combine results of old and new population
    %combine old and new population
    popAll       = [pop; popNew];
    %combine old and new fitness
    fitnessAll   = [fitness; fitnessNew];
    %combine old and new objective value vectors 
    objAll       = [obj; objNew];
    %combine old and new simulation result structures
    cfsResPopAll = [cfsResPop; cfsResPopNew];
    
    %% Rank by fitness, the combined population
    [fitnessAll, ind] = sort(fitnessAll); 
    popAll            = popAll(ind,:);
    objAll            = objAll(ind);
    cfsResPopAll      = cfsResPopAll(ind);
    
    %% Select the new population (the best half)
    popBest       = popAll(1:popsize,:);
    fitnessBest   = fitnessAll(1:popsize);
    objBest       = objAll(1:popsize);
    cfsResPopBest = cfsResPopAll(1:popsize);
    
    %% Substitute replacement
    if sr
        %% Remember the Worst half of the population
        popWorst       = popAll(popsize+1 : 2*popsize,:);
        fitnessWorst   = fitnessAll(popsize+1 : 2*popsize);
        objWorst       = objAll(popsize+1 : 2*popsize);
        cfsResPopWorst = cfsResPopAll(popsize+1 : 2*popsize);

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
                fitnessBest(p)   = fitnessWorst(pp);
                objBest(p)       = objWorst(pp);
                cfsResPopBest(p) = cfsResPopWorst(pp);
            end
        end
    end
    
    %% Assign outputs
    pop       = popBest;
    fitness   = fitnessBest;
    obj       = objBest;
    cfsResPop = cfsResPopBest;
    
end