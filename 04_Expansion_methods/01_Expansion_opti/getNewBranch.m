function [ newBranches ] = getNewBranch( solution, lines )
%GETNEWBRANCH gets the lines/transformers to be upgraded/built from the 
% line data for a given solution.

% Inputs:
% solution      [1 x Nbranch] a vector of integers pointing to each branch (0 for no action, 
%               1 for 1 upgrade/build, 2 for two upgrades/builds, etc.)
% lines         [Nbranch x Nproperties] a matrix containing all line properties

% Outputs:      
% newBranches   [Nnew x NbranchProperties] a matrix containing all branches selected for upgrade/build

%% History of changes/modifications/upgrades
% When              % Who                       % What
% 00.03.2019        A.David/B.Gjorgiev          Created based on the updateBranch.m

%% Initiate
    newBranches = zeros(sum(solution),size(lines,2));
    cnt = 1;
    for j = 1 : size(lines,1)
        numBr = solution(j);
        if numBr > 0
            addLine = lines(j,:);
            addLine(11) = 1;    % make sure all new lines are active
            addLine = repmat(addLine,numBr,1);
            newBranches(cnt:cnt+numBr-1,:) = addLine;
            cnt = cnt + numBr;
        end       
    end
end