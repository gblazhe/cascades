function [selectedSystems,selectedBranches,selectedMaps] = ...
    selectListExpansionCandidates(strategy,systems,branches,maps,sourceAvailable)
%SELECTLISTEXPANSIONCANDIDATES applies the requested list strategy.
%
% Each importance list is allowed to produce an independently sized
% candidate. Strategy 0 compares every nonempty candidate, while fixed
% strategies fall back only when their requested source list is genuinely
% empty. An unaffordable leading prefix is not treated as an empty source,
% because doing so would bypass the strict budget rule.
%
% Inputs:
% strategy          list strategy selected in the configuration
% systems           DNS, frequency, and hybrid candidate branch matrices
% branches          selected branch-row indices for the three candidates
% maps              topology maps corresponding to the three candidates
% sourceAvailable   availability of the DNS and frequency source lists
%
% Outputs:
% selectedSystems   candidate systems to evaluate
% selectedBranches  branch indices corresponding to selectedSystems
% selectedMaps      topology maps corresponding to selectedSystems

%% History of changes/modifications/upgrades
% When              % Who               % What
% 26.07.2026        B.Gjorgiev          Created

    if ~iscell(systems) || ~iscell(branches) || ~iscell(maps) || numel(systems) ~= 3 || ...
            numel(branches) ~= 3 || ...
            numel(maps) ~= 3 || numel(sourceAvailable) ~= 2
        error('Cascades:InvalidExpansionCandidateSet', ...
            'List expansion requires three systems, branch sets, maps, and two source-availability flags.')
    end

    sourceAvailable = logical(sourceAvailable(:)');
    counts = cellfun(@numel,branches);

    switch strategy
        case 0
            % Compare every viable strategy, even when budget or list
            % exhaustion gives the candidates different numbers of lines.
            candidateIndex = find(counts > 0);
        case 1
            if sourceAvailable(1)
                candidateIndex = find(counts(1) > 0,1);
            elseif sourceAvailable(2) && counts(2) > 0
                candidateIndex = 2;
            else
                candidateIndex = [];
            end
        case 2
            if sourceAvailable(2)
                candidateIndex = 1 + find(counts(2) > 0,1);
            elseif sourceAvailable(1) && counts(1) > 0
                candidateIndex = 1;
            else
                candidateIndex = [];
            end
        case 3
            if counts(3) > 0
                candidateIndex = 3;
            else
                candidateIndex = [];
            end
        otherwise
            error('Cascades:InvalidExpansionStrategy', ...
                'The list expansion strategy must be between 0 and 3.')
    end

    % Stable de-duplication avoids evaluating the same expanded topology
    % twice when two importance strategies select an identical branch set.
    selectedSystems = cell(1,numel(candidateIndex));
    selectedBranches = cell(1,numel(candidateIndex));
    selectedMaps = cell(1,numel(candidateIndex));
    nSelected = 0;
    for i = candidateIndex
        isDuplicate = false;
        for j = 1:nSelected
            if isequal(branches{i},selectedBranches{j})
                isDuplicate = true;
                break;
            end
        end
        if ~isDuplicate
            nSelected = nSelected + 1;
            selectedSystems{nSelected} = systems{i};
            selectedBranches{nSelected} = branches{i};
            selectedMaps{nSelected} = maps{i};
        end
    end
    selectedSystems = selectedSystems(1:nSelected);
    selectedBranches = selectedBranches(1:nSelected);
    selectedMaps = selectedMaps(1:nSelected);
end
