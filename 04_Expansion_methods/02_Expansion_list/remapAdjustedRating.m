function targetAdjusted = remapAdjustedRating( sourceBranch, sourceAdjusted, targetBranch, branchMap )
%REMAPADJUSTEDRATING maps branch limits to an expanded, sorted topology.
%
% The branch map identifies the exact source circuit for every
% row in targetBranch. This is necessary for parallel circuits that share
% endpoints or other properties but have different adjusted limits.
%
% Inputs:
% sourceBranch      branch matrix before the current expansion
% sourceAdjusted    adjusted-rating matrix aligned with sourceBranch
% targetBranch      expanded and sorted branch matrix
% branchMap         source-row mapping returned by updateBranchList:
%                   oldToNew maps original rows into targetBranch;
%                   newToOld maps every target row to its source row.
%
% Output:
% targetAdjusted    adjusted-rating matrix aligned with targetBranch

%% History of changes/modifications/upgrades
% When              % Who               % What
% 26.07.2026        B.Gjorgiev          Created

    BR_STATUS = MPTool.brch.BR_STATUS;

    %% Validate matrix shapes
    validMatrices = isnumeric(sourceBranch) && ismatrix(sourceBranch) && ...
        isnumeric(sourceAdjusted) && ismatrix(sourceAdjusted) && ...
        isnumeric(targetBranch) && ismatrix(targetBranch);
    sameColumnCount = size(sourceBranch,2) == size(sourceAdjusted,2) && size(sourceBranch,2) == size(targetBranch,2);
    if ~validMatrices || ~sameColumnCount || size(sourceBranch,1) ~= size(sourceAdjusted,1) || ...
            size(sourceBranch,2) < BR_STATUS
        error('Cascades:InvalidAdjustedRatingShape', ...
            'The source branch, adjusted-rating, and target branch matrices must have compatible dimensions.')
    end

    %% Validate the lineage maps
    if ~isstruct(branchMap) || ~all(isfield(branchMap,{'oldToNew','newToOld'}))
        error('Cascades:InvalidExpansionBranchMap', ...
            'The expansion branch map must contain oldToNew and newToOld.')
    end

    nSource = size(sourceBranch,1);
    nTarget = size(targetBranch,1);
    oldToNew = branchMap.oldToNew(:);
    newToOld = branchMap.newToOld(:);

    validOldMap = numel(oldToNew) == nSource && ...
        all(isfinite(oldToNew)) && all(oldToNew == fix(oldToNew)) && ...
        all(oldToNew >= 1) && all(oldToNew <= nTarget) && ...
        numel(unique(oldToNew)) == nSource;
    validNewMap = numel(newToOld) == nTarget && ...
        all(isfinite(newToOld)) && all(newToOld == fix(newToOld)) && ...
        all(newToOld >= 1) && all(newToOld <= nSource);
    if ~validOldMap || ~validNewMap || ~isequal(newToOld(oldToNew),(1:nSource)')
        error('Cascades:InvalidExpansionBranchMap', ...
            'The expansion branch map is incomplete or internally inconsistent.')
    end

    %% Confirm that the map describes this exact target topology
    expectedTarget = sourceBranch(newToOld,:);
    isOriginalRow = false(nTarget,1);
    isOriginalRow(oldToNew) = true;
    expectedTarget(~isOriginalRow,BR_STATUS) = 1;
    if ~isequaln(expectedTarget,targetBranch)
        error('Cascades:ExpansionBranchMapMismatch', ...
            'The expansion branch map does not reproduce the supplied target branch topology.')
    end

    %% Confirm that the source adjusted limits are row-aligned
    adjustedColumns = MPTool.brch.RATE_A:MPTool.brch.RATE_C;
    dcLimitColumns = MPTool.brch.PMIN:MPTool.brch.QMAXT;
    adjustedColumns = [adjustedColumns,dcLimitColumns(dcLimitColumns <= size(sourceBranch,2))];
    alignmentColumns = setdiff(1:size(sourceBranch,2),adjustedColumns);
    if ~isequaln(sourceAdjusted(:,alignmentColumns),sourceBranch(:,alignmentColumns))
        error('Cascades:MisalignedAdjustedRating', ...
            'The adjusted-rating matrix is not aligned with the source branch topology.')
    end

    %% Copy each exact source row and synchronize branch status
    targetAdjusted = sourceAdjusted(newToOld,:);
    targetAdjusted(:,BR_STATUS) = targetBranch(:,BR_STATUS);

    if ~isequaln(targetAdjusted(:,alignmentColumns),targetBranch(:,alignmentColumns))
        error('Cascades:MisalignedAdjustedRating', ...
            'The mapped adjusted-rating matrix is not aligned with the expanded branch topology.')
    end
end
