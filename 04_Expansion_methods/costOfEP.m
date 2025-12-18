function [ costEP ] = costOfEP( newBranches )
%COSTOFEP calculates the cost of upgrading/building new lines/transformers.
% NOTE! this and objFunCost.m are independent functions end used for different
% purposes.

% Inputs:
% newBranches   [NnewBranch x Nproperties] a matrix containg the
%               properties of the proposed new lines/transformers

% Outputs:      
% costEP        the cost of expansion planning

%% History of changes/modifications/upgrades
% When              % Who               % What
% 00.03.2019        B.Gjorgiev          Created

%% Initiate
COST = MPTool.brch.COST;
if size(newBranches,2)>=COST && ~any(newBranches(:,COST)<0) && ~any(newBranches(:,COST)==0) %if cost data is available
    costEP = sum(newBranches(:,COST).*newBranches(:,MPTool.brch.LENGTH)); %total cost of the expansion plan
else
    costEP = 0;
end
end

