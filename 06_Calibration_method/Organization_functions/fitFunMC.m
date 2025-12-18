function [ obj, co, cfsResPop ] = fitFunMC( data, pop, cp )
%DIFDISTPOP assess the values for each objective function. Two objective
%functions are defined:
% (1) the difference between the reference and the simulations
%     based DNS distributions
% (2) the difference between the reference and the simulations 
%     based Line outage occurrences distributions

% Inputs:
% data          a data structure containing all of the power system parameters
% pop           [popsize x Nvar] a population of possible solutions for the MC method
%               Nvar is equal to the number of all line rating parameters and/or the
%               failure probability of the lines/transformers
% cp            a data structure containing all of the control parameters

% Outputs:      
% obj           a vector containing the objective function values for each solution from the population
% co            for NSGAII a matrix [popsize x 2], where the first column are the constraint violations 
%               and the second column is the feasibility of each solution in the population. For GA and 
%               Jaya a vector [popsize x 1] containing the constraint  violation values of each solution.
%               The MC method does not use any constraints, thus, co is field with zeros
% cfsResPop     a data structure containing the CFS results for each solution from the population

%% History of changes/modifications/upgrades
% When              % Who               % What
% 00.04.2019        B.Gjorgiev          Created

    %% Initialize parameters
    method = cp.SOA;        % optimization algorithm
    
    %% Runt the CFS for all of the population
    [ cfsResPop ] = runCFSpop( data, pop, cp );
    
    % Get the objective function values for the population
    obj = cat(2,cfsResPop.disDiff)';
    
    %% Calculate the objective function values
    switch method
        case 'NSGAII'
            % Constraints
            co1 = zeros(size(obj,1),1);
            % Feasibility
            co2 = zeros(size(obj,1),1); %all solutions are feasible
            % Combined
            co = [co1 co2];
            
        case {'GA','Jaya'}
            % Take the first column as an objective vector (the difference
            % between the DNS distributions)
            obj = obj(:,1);
            
            %% Set the constraints array to zaro
            co = zeros(length(obj),1);

    end
end