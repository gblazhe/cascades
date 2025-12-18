function [ obj ] = objFunCost( branch, pop )
%OBJFUNCOST calculates the cost of proposed expansion for each solution in
%the population of potential solutions.
% NOTE! this and costOfEP.m are independent functions end used for different
% purposes.

% Inputs:
% branch        [Nbranch x Nproperties] a matrix containing all line properties
% pop           [popsize x Nvar] a population of possible solutions for the EP method

% Outputs:      
% obj           [1 x popsize] an array containing the cost of expansion
%               planning for each potential solution from the population

%% Initiate
costBra = pop .* repmat((branch(:,MPTool.brch.COST).*branch(:,MPTool.brch.LENGTH))',size(pop,1),1); %cost of every single branch upgrade
obj     = sum(costBra,2); %total cost per solution
end

