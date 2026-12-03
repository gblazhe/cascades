function data = applyCentIvLineInvestments(data,newLineInvest)
% APPLYCENTIVLINEINVESTMENTS adds the lines selected by CentIv to the grid.
%
% CentIv returns its selected branches in NewLineInvest. A selected line is
% represented in Cascades by retaining its source row and appending an
% active copy. The branch matrix and its metadata are then sorted together
% so their rows remain aligned.
%
% Inputs:
% data              Cascades data structure containing branch data and the
%                   aligned branchInfoTable
% newLineInvest     CentIv line-investment table, or empty when CentIv did
%                   not provide line investments
%
% Output:
% data              updated Cascades data structure

%% History of changes/modifications/upgrades
% When              % Who                     % What
% 30.07.2026        B.Gjorgiev                Created (assisted by Codex, Sol 5.6)
    
    %% Assess investments
    [~, ~, ~, ~, ~, ~, ~, ~, ~, ~, BR_STATUS] = idx_brch;

    % Keep the optional interface result well-defined when CentIv builds no
    % line. Do not sort or otherwise change the accepted grid in this case.
    data.branchFromCentIv = zeros(0,size(data.branch,2));
    if isempty(newLineInvest)
        return
    end

    % Continuous TEP decisions below 50% are not treated as built lines.
    if ismember('NewInvestment',newLineInvest.Properties.VariableNames)
        newLineInvest = newLineInvest(newLineInvest.NewInvestment>=0.5,:);
    end
    if isempty(newLineInvest)
        return
    end

    % Match the selected CentIv identifiers to their database branch rows.
    newBranchIdx = find(ismember(data.branchInfoTable.LineID,newLineInvest.LineName));
    if isempty(newBranchIdx)
        return
    end

    % Retain each source candidate and append an active non-candidate copy.
    branchNew = data.branch(newBranchIdx,:);
    branchNewTable = data.branchInfoTable(newBranchIdx,:);
    branchNew(:,BR_STATUS) = 1;
    branchNewTable.Status(:) = 1;
    branchNewTable.Candidate(:) = 0;
    data.branch = [data.branch; branchNew];
    data.branchInfoTable = [data.branchInfoTable; branchNewTable];

    % Keep branch metadata aligned with the sorted topology.
    [data.branch,sortIdx] = sortrows(data.branch,[1 2]);
    data.branchInfoTable = data.branchInfoTable(sortIdx,:);
    data.branchFromCentIv = branchNew;
end
