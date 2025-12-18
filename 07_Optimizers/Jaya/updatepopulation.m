function [ popNew ] = updatepopulation( pop, fitness )
% UPDATEPOPULATION creates the new population of possible solutions. The
% method used creates the new solutions by modifying the existing one using
% the best and the worst solution in the population. The objective is always
% to reach the best solution.

% Inputs:
% pop           [popsize x Nvar] a population of possible solutions 
% fitness       [popsize x 1] a vector containing the fitness function values 
%               for each solution from the current (parent) population

% Outputs:      
% popNew        [popsize x Nvar] the new population of possible solutions

%% History of changes/modifications/upgrades
% When              % Who               % What
% 00.03.2019        B.Gjorgiev          Adapted based on: https://drive.google.com/file/d/0B96X2BLz4rx-OHlBeGF3VjdKcjg/view
    
%% Initiate
    [row,col]  = size(pop);      % number of rows and columns in the population
    [~,tindex] = min(fitness);   % the index of the best solution
    Best       = pop(tindex,:);  % the best solution
    [~,windex] = max(fitness);   % the index of the worst solution
    worst      = pop(windex,:);  % the worst solution
    popNew     = zeros(row,col); % zero matrix of the new population
    % Create the new population
    for i = 1 : row
        for j = 1 : col
            r = rand(1,2);
            popNew(i,j) = pop(i,j) + r(1)*(Best(j)-abs(pop(i,j))) -r(2)*(worst(j)-abs(pop(i,j)));
        end
    end

end

