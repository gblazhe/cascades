function priorityList = buildCentIvPriorityList(data, cp, meResults, cfsResults)
% BUILDCENTIVPRIORITYLIST creates the branch priority table for CentIv.
%
% Inputs:
% data          Cascades data structure containing bus, branch, and branchInfoTable
% cp            control parameters for list type, size, and interconnector removal
% meResults     selected-method results; when empty, cfsResults are used
% cfsResults    Results from the initial cascading-failure simulation.
%
% Output:
% priorityList  CentIv candidate table with LineNum, idFromBus, idToBus, LineName, and Rank
%
% Importance-list indices are always resolved against the branch matrix that
% produced them.

%% History of changes/modifications/upgrades
% When              % Who                     % What
% 24.07.2026        B.Gjorgiev                Created
% 25.10.2026        B.Gjorgiev          Checked DNS basis of supplied priority results (assisted by Codex, Astra 6.0)

    %% Initialize output
    priorityList = emptyPriorityTable(data.branchInfoTable);

    %% Select one source for both lists and their branch matrix
    useMethodResults = ~isempty(meResults);
    if useMethodResults
        if ~isstruct(meResults) || ~isscalar(meResults) || ~isfield(meResults,'lineDNSList') || ...
                ~isfield(meResults,'lineFreList') || ~isfield(meResults,'branch')
            error('Cascades:InvalidMethodPriorityResults', ...
                'Nonempty method results must be a scalar structure with lineDNSList, lineFreList, and branch fields.')
        end
        list1 = meResults.lineDNSList;
        checkDNSResult(cp,meResults);
        list2 = meResults.lineFreList;
        branchSource = meResults.branch;
    else
        if ~isstruct(cfsResults) || ~isfield(cfsResults,'lineDNSList') || ~isfield(cfsResults,'lineFreList')
            error('Cascades:MissingPriorityLists', ...
                'The CFS results must contain lineDNSList and lineFreList to build the CentIv priority list.')
        end
        list1 = cfsResults.lineDNSList;
        checkDNSResult(cp,cfsResults);
        list2 = cfsResults.lineFreList;
        branchSource = data.branch;
    end

    % Canonical two-column empty matrices prevent indexing failures while
    % retaining the current meaning of a genuinely empty selected list.
    list1 = prepareImportanceList(list1,'lineDNSList');
    list2 = prepareImportanceList(list2,'lineFreList');

    %% Apply the interface interconnector option
    if isfield(cp,'candinterRem') && cp.candinterRem == 1
        [list1,list2] = filterCrossBorderCandidates(data,branchSource,list1,list2);
    end

    %% Normalize each available importance list
    list1 = normalizeImportanceList(list1);
    list2 = normalizeImportanceList(list2);

    %% Select or combine the configured importance criterion
    switch cp.candListType
        case 1
            brlist = list1;
        case 2
            brlist = list2;
        case 3
            brlist = sortrows([list1;list2],2,'descend');
        otherwise
            error('Cascades:InvalidCandidateListType', ...
                'candListType must be 1, 2, or 3.')
    end

    if isempty(brlist)
        return
    end

    %% Remove duplicate branch indices and apply the configured list size
    [~,uniqueBranch] = unique(brlist(:,1),'stable');
    brlist = brlist(uniqueBranch,:);

    if size(brlist,1) < cp.candListSize
        disp(['NOTE: The priority list size is reduced to ',num2str(size(brlist,1)), ...
            ' because the original size of the list is smaller.'])
    else
        brlist = brlist(1:cp.candListSize,:);
    end

    %% Map list row indices to the corresponding branch metadata
    branchIdx = brlist(:,1);
    invalidBranchIdx = ~isfinite(branchIdx) | branchIdx < 1 | branchIdx ~= fix(branchIdx) | ...
        branchIdx > size(branchSource,1);
    if any(invalidBranchIdx)
        error('Cascades:InvalidPriorityBranchIndex', ...
            'An importance list contains a branch index outside its associated branch matrix.')
    end

    branchList = branchSource(branchIdx,:);
    idxPriorityList = zeros(size(branchList,1),1);
    for i = 1 : size(branchList,1)
        branchEnds = table(branchList(i,1),branchList(i,2),'VariableNames',{'FromNodeNum','ToNodeNum'});
        matchingRows = find(ismember(data.branchInfoTable(:,3:4),branchEnds,'rows'));
        if isempty(matchingRows)
            error('Cascades:MissingPriorityBranchMetadata', ...
                'No branchInfoTable entry matches priority-list branch %g -> %g.', ...
                branchList(i,1),branchList(i,2))
        end
        % Parallel circuits share the same CentIv endpoint identifier, so the
        % first matching metadata row represents that endpoint pair.
        idxPriorityList(i) = matchingRows(1);
    end

    priorityList = data.branchInfoTable(idxPriorityList,[1 3 4 2]);
    priorityList.Properties.VariableNames = ["LineNum","idFromBus","idToBus","LineName"];
    priorityList.Rank = brlist(:,2);
end


%% Validate and canonicalize one importance list
function list = prepareImportanceList(list, listName)

    if ~isnumeric(list) || ~ismatrix(list)
        error('Cascades:InvalidPriorityList','%s must be a numeric matrix with at least two columns.',listName)
    end

    if isempty(list)
        list = zeros(0,2);
        return
    end

    if size(list,2) < 2
        error('Cascades:InvalidPriorityList','%s must be a numeric matrix with at least two columns.',listName)
    end

    list = list(:,1:2);
    if any(~isfinite(list),'all')
        error('Cascades:InvalidPriorityList', ...
            '%s must contain only finite branch indices and scores.',listName)
    end
end


%% Normalize a nonempty list while retaining valid all-zero scores
function list = normalizeImportanceList(list)

    if isempty(list)
        return
    end

    maximumImportance = max(list(:,2));
    if maximumImportance ~= 0
        list(:,2) = list(:,2)/maximumImportance;
    end
end


%% Create the required five-column empty interface table
function priorityList = emptyPriorityTable(branchInfoTable)

    if ~istable(branchInfoTable) || width(branchInfoTable) < 4
        error('Cascades:InvalidBranchInfoTable', ...
            'branchInfoTable must be a table containing at least four variables.')
    end

    priorityList = branchInfoTable([],[1 3 4 2]);
    priorityList.Properties.VariableNames = ["LineNum","idFromBus","idToBus","LineName"];
    priorityList.Rank = zeros(0,1);
end
