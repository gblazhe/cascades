function [ popCon ] = randPopEP( cp  )
% RANDPOPEP creates the population of potential solution, used for the 
% transmission system expansion planning method.

% Inputs:
% data          a data structure containing all of the power system data
% cp            a data structure containing all of the control parameters

% Outputs:      
% pop           [popsize x Nvar] a population of possible solutions for the EP method
%               Nvar is equal to the number of all branches in the branch data, including  
%               the potential new branches

%% History of changes/modifications/upgrades
% When              % Who               % What
% 00.02.2019        B.Gjorgiev          Created

    %% Extract variables
    popsize    = cp.popsize;    % the size of the population
    maxConnect = cp.maxConnect; % maximum new connections
    maxLines   = cp.maxLines;   % maximum new lines per connection
    candNum    = cp.candNum;    % number of candidate branches
    
    %% Generate a random population of new lines to be added
    popCon = zeros(popsize,candNum);
    for p = 1 : popsize
        solution = zeros(1,candNum);    % set all to zero
        ix = randperm(numel(solution)); % randomize the linear indices
        ix = ix(1:randi(maxConnect,1)); % select randomly between 1 and maxConnect
        solution(ix) = 1;               % set the corresponding positions to 1
        solution = solution .* ceil(rand(1, candNum) * maxLines); % Randomize the number of branches within a coridor/connection
        popCon(p,:) = solution;         % store the solution in the population
    end
end