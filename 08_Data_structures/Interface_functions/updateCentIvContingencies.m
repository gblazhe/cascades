function [ cp ] = updateCentIvContingencies( data, cp, previousBranch )
% UPDATECENTIVCONTINGENCIES aligns retained contingencies with the current CentIv grid.
%
% The branch contingencies stored in cp belong to the previously accepted
% topology. CentIv may return that topology with additional built lines and
% a different row ordering. Each previous branch is matched once to the
% current branch matrix before the contingencies are remapped. Failure
% probabilities of previous branches are preserved, while new branches
% receive probabilities calculated from the configured inputs.
%
% Inputs:
% data              Cascades data structure for the current accepted grid
% cp                Cascades input parameters from the previous iteration
% previousBranch    branch matrix used by the previous Cascades iteration
% Output:
% cp                input parameters aligned with data.branch

%% History of changes/modifications/upgrades
% When              % Who                     % What
% 27.07.2026        B.Gjorgiev                Created

    ZONE = 11; % MATPOWER bus-column index containing the zone number

    %% Return when branch contingencies are disabled
    if cp.contBranchSel == 0
        cp.bfpList = [];
        return
    end

    %% Match the previous topology to the current grid
    if ~isstruct(data) || ~isfield(data,'bus') || ~isfield(data,'branch') || ...
            ~isnumeric(data.bus) || ~isnumeric(data.branch) || ~isnumeric(previousBranch) || ...
            ~ismatrix(previousBranch) || ...
            size(previousBranch,2) ~= size(data.branch,2)
        error('Cascades:InvalidPreviousCentIvTopology', ...
            'The previous and current CentIv branch matrices must have the same number of columns.')
    end

    nOldBranch = size(previousBranch,1);
    nNewBranch = size(data.branch,1);
    if nNewBranch < nOldBranch
        error('Cascades:CentIvTopologyMismatch', ...
            'The current CentIv grid does not contain every branch from the previous iteration.')
    end

    branchMap = zeros(nOldBranch,1);
    availableRow = true(nNewBranch,1);
    for i = 1:nOldBranch
        matchingRow = find(availableRow & all(data.branch == previousBranch(i,:),2),1);
        if isempty(matchingRow)
            error('Cascades:CentIvTopologyMismatch', ...
                'The current CentIv grid does not contain every branch from the previous iteration.')
        end
        branchMap(i) = matchingRow;
        availableRow(matchingRow) = false;
    end

    %% Map the retained branch contingencies
    if ~isfield(cp,'contBranchList') || ~iscell(cp.contBranchList)
        error('Cascades:InvalidCentIvContingencies', ...
            'The previous input must contain a cell array named contBranchList.')
    end

    for n = 1:length(cp.contBranchList)
        contBranchListN = cp.contBranchList{n};
        if ~iscell(contBranchListN)
            error('Cascades:InvalidCentIvContingencies', ...
                'Each simulation hour in contBranchList must contain a cell array of contingencies.')
        end
        for j = 1:length(contBranchListN)
            contingency = contBranchListN{j};
            if isempty(contingency)
                continue
            end
            invalidIndex = ~isnumeric(contingency) || ~isvector(contingency) || ...
                any(~isfinite(contingency)) || any(contingency < 1) || any(contingency ~= fix(contingency)) || ...
                any(contingency > nOldBranch);
            if invalidIndex
                error('Cascades:InvalidCentIvContingencies', ...
                    'A retained branch contingency does not identify a branch in the previous grid.')
            end
            contingencySize = size(contingency);
            contBranchListN{j} = reshape(branchMap(contingency(:)),contingencySize);
        end
        cp.contBranchList{n} = contBranchListN;
    end

    %% Align branch-failure probabilities
    if ~isfield(cp,'bfpList') || ~isnumeric(cp.bfpList) || size(cp.bfpList,1) ~= nOldBranch || ...
            any(~isfinite(cp.bfpList),'all')
        error('Cascades:InvalidCentIvProbabilityList', ...
            'The previous bfpList must contain one finite row for every previous branch.')
    end
    if ~isfield(cp,'failBranchParams')
        cp.failBranchParams = [];
    end

    newBranchProbability = setBranchProbabilityList(data.bus,data.branch,cp.bfp,cp.failBranchParams, ...
        cp.contBranchSel,ZONE);
    newBranchProbability = repmat(newBranchProbability,1,size(cp.bfpList,2));
    newBranchProbability(branchMap,:) = cp.bfpList;
    cp.bfpList = newBranchProbability;
end
