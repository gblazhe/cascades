function [ popNew ] = blCrossover( pop, popsize, par1, par2, cross_rate, cross_point, nVar )  
% BLX-rand performers a multi-point crossover, such that the exchanged
% variables are "blended" in order to introduce new variables instead of
% just exchange them between the chromosomes.

% Input:
% pop           [popsize x Nvar] a parent population of possible solutions
% popsize       the size of the population
% par1 & par2   [1 x popsize/2] a vector containing the indices of the
%               parent solutions (chromosomes)
% rest          Optimizer (look at the runGA, runJaya, or runNSGAII scripts)

% Output:       
% popNew        [popsize x Nvar] a child (new) population of possible solutions

%% History of changes/modifications/upgrades
% When              % Who               % What
% 00.03.2019        B.Gjorgiev          Created / Updated based on previous version, created 2010.

    %% Initialize
    idx     = 1:2:popsize;             % crossover index
    rs      = ceil((popsize)/2);       % reproduction size (half is the typical)
    Ch1     = zeros(rs,nVar);          % zero matrix
    Ch2     = zeros(rs,nVar);          % zero matrix
    popTemp = zeros(popsize,nVar);     % set zero temporary population

    %% Perform crossover
    for i = 1 : rs
        if rand(1) <= cross_rate
            for j = 1 : nVar
                beta = rand;
                if rand(1) <= cross_point
                   Ch1(i,j) = pop(par1(i),j);
                   Ch2(i,j) = pop(par2(i),j);
                else
                   Ch1(i,j) = pop(par1(i),j) - beta*(pop(par1(i),j)-pop(par2(i),j));
                   Ch2(i,j) = pop(par2(i),j) + beta*(pop(par1(i),j)-pop(par2(i),j));
                end
            end       
            popTemp(idx(i),:)   = Ch1(i,:); % child 1
            popTemp(idx(i)+1,:) = Ch2(i,:); % child 2
        else
            popTemp(idx(i),:)   = pop(par1(i),:); % child 1
            popTemp(idx(i)+1,:) = pop(par2(i),:); % child 2
        end
    end
    popNew = popTemp(1:popsize,:);

end