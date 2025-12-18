function [ pop, fitness, obj, cfsResPop ] = clReplaceJa( popsize, pop, fitness, obj, ...
            cfsResPop, popNew, fitnessNew, objNew, cfsResPopNew )
% CLREPLACEJA default Jaya replacement operator. Compares each new solution
% with the coresponding parent solution. The better one survives.

% Inputs: Old and new populations and their related result structures
% popsize           the size of the population
% Parent population:
% pop               [popsize x Nvar] a parent population of possible solutions
% fitness           [popsize x 1] a vector containing the fitness function values for each solution from the parent population
% obj               [popsize x 1] a vector containing the objective function values for each solution from the parent population
% cfsResPop         a data structure containing the CFS results for each solution from the parent population
% Child population:
% popNew            [popsize x Nvar] the child population of possible solutions
% fitnessNew        [popsize x 1] a vector containing the fitness function values for each solution from the child population
% objNew            [popsize x 1] a vector containing the objective function values for each solution from the child population
% cfsResPopNew      a data structure containing the CFS results for each solution from the child population

% Output: The surviving population and its related result structures
% pop               [popsize x Nvar] the surviving population of possible solutions
% fitness           [popsize x 1] a vector containing the fitness function values for each solution from the surviving population
% obj               [popsize x 1] a vector containing the objective function values for each solution from the surviving population
% cfsResPop         a data structure containing the CFS results for each solution from the surviving population

%% History of changes/modifications/upgrades
% When              % Who               % What
% 00.03.2019        B.Gjorgiev          Adapted based on: https://drive.google.com/file/d/0B96X2BLz4rx-OHlBeGF3VjdKcjg/view

%% Initiate
    for i = 1 : popsize
        if fitnessNew(i) < fitness(i)
            pop(i,:)     = popNew(i,:);        % population
            fitness(i)   = fitnessNew(i);      % fitness
            obj(i)       = objNew(i);          % objective value
            cfsResPop(i) = cfsResPopNew(i);    % CFS results structure for the population
        end
    end
end