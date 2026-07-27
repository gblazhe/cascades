function [ systemS, systemF, systemSF, mapS, mapF, mapSF ] = ...
    updateBranchList( branch, selBranchS, selBranchF, selBranchSF )
% UPDATEBRANCHLIST creates the transmission system configurations.

% Inputs:
% branch            [Nbranch x Nproperties] a matrix containing all line properties
% selBranchS, F, SF branch-row index vectors selected by each strategy

% Outputs:
% systemS, F, SF    branch matrices including the selected parallel circuits
% mapS, F, SF       source-row mappings for the corresponding systems:
%                   oldToNew maps each input row to its final sorted row;
%                   newToOld maps each final row to its exact input source.

%% History of changes/modifications/upgrades
% When              % Who               % What
% 00.00.2017        B.Gjorgiev          Created
% 26.07.2026        B.Gjorgiev          Tracked source rows through sorting
    
    [systemS,mapS] = expandAndSort(branch,selBranchS);
    [systemF,mapF] = expandAndSort(branch,selBranchF);
    [systemSF,mapSF] = expandAndSort(branch,selBranchSF);
    
end


%% Add the selected circuits and retain their exact source-row identity
function [system, branchMap] = expandAndSort(branch, selectedBranch)

    selectedBranch = sort(selectedBranch(:));
    nBranch = size(branch,1);
    invalidSelection = ~isfinite(selectedBranch) | selectedBranch < 1 | selectedBranch > nBranch | ...
        selectedBranch ~= fix(selectedBranch);
    if any(invalidSelection)
        error('Cascades:InvalidExpansionBranchIndex', ...
            'Expansion branch indices must identify rows in the input branch matrix.')
    end

    addedBranch = branch(selectedBranch,:);
    addedBranch(:,11) = 1;
    [expandedBranch,originalRows,addedRows] = insertrows(branch,addedBranch,selectedBranch);

    sourceBeforeSort = zeros(size(expandedBranch,1),1);
    sourceBeforeSort(originalRows) = (1:nBranch)';
    sourceBeforeSort(addedRows) = selectedBranch;

    [system,sortOrder] = sortrows(expandedBranch,[1 2]);
    inverseSort = zeros(size(sortOrder));
    inverseSort(sortOrder) = (1:numel(sortOrder))';

    branchMap.oldToNew = inverseSort(originalRows)';
    branchMap.newToOld = sourceBeforeSort(sortOrder)';
end
