function [ linesNew, idxNew ] = updateBranch( solution, lines )
% UPDATEBRANCH generates the udated transmission system configuration
% including the branches to be upgraded/built.

% Inputs:
% solution      [1 x Nbranch] a vector of integers pointing to each branch (0 for no action, 
%               1 for 1 upgrade/build, 2 for two upgrades/builds, etc.)
% lines         [Nbranch x Nproperties] a matrix containing all line properties

% Outputs:      
% newBranches   [Nnew x NbranchProperties] a matrix containing all branches selected for upgrade/build

%% History of changes/modifications/upgrades
% When              % Who               % What
% 00.00.2017        B.Gjorgiev          Created

    %% Initiate
    linesNew = lines; adds = 0;
    idxNew = 1 : size(lines,1);
    for j = 1 : size(lines,1)
        numBr = solution(j);
        if numBr > 0
            addLine = lines(j,:);
            addLine(:,11) = 1;    % make sure all new lines are online
            addLine  = repmat(addLine,numBr,1); % if more than one upgrade
            idxNew   = [idxNew(1:j) idxNew(j+1:end) + numBr]; % 
            linesNew = insertrows(linesNew,addLine,j+adds);
            adds = adds + numBr;
        end       
    end
    
end