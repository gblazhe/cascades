function [lineDNSList, lineFreList] = filterCrossBorderCandidates(data, branchSource, lineDNSList, lineFreList)
% FILTERCROSSBORDERCANDIDATES removes cross-border importance-list rows.
%
% Inputs:
% data          reference Cascades data with row-aligned branchInfoTable metadata
% branchSource  branch topology indexed by the two importance lists; it may
%               include added parallel circuits
% lineDNSList   DNS-based branch importance list
% lineFreList   branch-overload-frequency importance list
%
% Outputs:
% lineDNSList   DNS list with cross-border rows removed
% lineFreList   frequency list with cross-border rows removed
%
% The order and columns of retained rows are not changed.

%% History of changes/modifications/upgrades
% When              % Who                     % What
% 26.07.2026        B.Gjorgiev                Created

    crossBorderBranch = identifyCrossBorderBranches(data,branchSource);
    lineDNSList = retainInternalRows(lineDNSList,crossBorderBranch,'lineDNSList');
    lineFreList = retainInternalRows(lineFreList,crossBorderBranch,'lineFreList');
end


%% Validate candidate indices and retain rows classified as internal
function list = retainInternalRows(list, crossBorderBranch, listName)

    if isempty(list)
        list = zeros(0,2);
        return
    end
    if ~isnumeric(list) || ~ismatrix(list) || size(list,2) < 2
        error('Cascades:InvalidPriorityList', ...
            '%s must be a numeric matrix with at least two columns.', ...
            listName)
    end

    branchIndex = list(:,1);
    invalidIndex = ~isfinite(branchIndex) | branchIndex < 1 | branchIndex > numel(crossBorderBranch) | ...
        branchIndex ~= fix(branchIndex);
    if any(invalidIndex)
        error('Cascades:InvalidPriorityBranchIndex', ...
            '%s contains a branch index outside its associated branch matrix.',listName)
    end
    list = list(~crossBorderBranch(branchIndex),:);
end


%% Map the current topology to the authoritative endpoint metadata
function crossBorderBranch = identifyCrossBorderBranches(data, currentBranch)

    requiredVariables = {'FromNodeNum','ToNodeNum','Ind_CrossBorder'};
    if ~isstruct(data) || ~isfield(data,'branch') || ~isnumeric(data.branch) || ...
            size(data.branch,2) < 2 || ~isfield(data,'branchInfoTable') || ...
            ~istable(data.branchInfoTable) || ...
            ~all(ismember(requiredVariables,data.branchInfoTable.Properties.VariableNames))
        error('Cascades:InvalidCrossBorderMetadata', ...
            ['candinterRem requires data.branch and branchInfoTable variables ' ...
             'FromNodeNum, ToNodeNum, and Ind_CrossBorder.'])
    end
    if ~isnumeric(currentBranch) || size(currentBranch,2) < 2 || ...
            any(~isfinite(currentBranch(:,1:2)),'all')
        error('Cascades:InvalidCrossBorderMetadata', ...
            'The current branch endpoints must be finite numeric values.')
    end
    if height(data.branchInfoTable) ~= size(data.branch,1)
        error('Cascades:InvalidCrossBorderMetadata', ...
            'branchInfoTable must contain one row for every reference branch.')
    end

    metadataPairs = [data.branchInfoTable.FromNodeNum data.branchInfoTable.ToNodeNum];
    crossBorderFlag = data.branchInfoTable.Ind_CrossBorder;
    if ~isnumeric(metadataPairs) || any(~isfinite(metadataPairs),'all') || ...
            ~(isnumeric(crossBorderFlag) || islogical(crossBorderFlag))
        error('Cascades:InvalidCrossBorderMetadata', ...
            'Branch endpoints and cross-border flags must be finite numeric values.')
    end

    crossBorderFlag = double(crossBorderFlag);
    if any(~isfinite(crossBorderFlag) | ...
            (crossBorderFlag ~= 0 & crossBorderFlag ~= 1))
        error('Cascades:InvalidCrossBorderMetadata', ...
            'Ind_CrossBorder must contain only zero or one.')
    end
    crossBorderFlag = logical(crossBorderFlag);

    % Endpoint sorting makes the classification independent of branch direction.
    metadataPairs = sort(double(metadataPairs),2);
    referencePairs = sort(double(data.branch(:,1:2)),2);
    if ~isequal(metadataPairs,referencePairs)
        error('Cascades:InvalidCrossBorderMetadata', ...
            'branchInfoTable endpoint pairs must be row-aligned with data.branch.')
    end

    % Parallel circuits with the same endpoints must use one classification.
    [uniquePairs,~,pairGroup] = unique(metadataPairs,'rows');
    crossBorderCount = accumarray(pairGroup,double(crossBorderFlag));
    pairCount = accumarray(pairGroup,1);
    if any(crossBorderCount > 0 & crossBorderCount < pairCount)
        error('Cascades:ConflictingCrossBorderMetadata', ...
            'Parallel branches with the same endpoints have inconsistent Ind_CrossBorder values.')
    end
    pairCrossBorder = crossBorderCount > 0;

    currentPairs = sort(double(currentBranch(:,1:2)),2);
    [hasMetadata,pairIndex] = ismember(currentPairs,uniquePairs,'rows');
    if ~all(hasMetadata)
        missingRows = find(~hasMetadata);
        error('Cascades:MissingCrossBorderMetadata', ...
            'No cross-border metadata are available for current branch row(s): %s.', ...
            mat2str(missingRows(:)'))
    end

    crossBorderBranch = pairCrossBorder(pairIndex);
end
