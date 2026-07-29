function pop = repairSVPopulation(pop,nCandidates)
% REPAIRSVPOPULATION keeps vulnerability chromosomes inside their valid
% candidate domain and ensures that a branch appears only once per row.
%
% The vulnerability population stores positions in cp.idxBrMD, rather than
% branch-row numbers. Rounding and clamping therefore use the number of
% eligible branches. If an optimizer creates a repeated position, the later
% occurrence is replaced by a randomly selected unused position.
%
% Inputs:
% pop           [popsize x searCon] vulnerability population
% nCandidates   number of branches in the vulnerability candidate set
%
% Outputs:
% pop           repaired integer population with unique values in each row

%% History of changes/modifications/upgrades
% When              % Who               % What
% 29.07.2026        B. Gjorgiev         Created

    if ~isnumeric(pop) || ~isreal(pop) || any(~isfinite(pop(:)))
        error('Cascades:InvalidVulnerabilityPopulation', ...
            'The vulnerability population must contain finite real numeric values.')
    end
    if ~isnumeric(nCandidates) || ~isreal(nCandidates) || ~isscalar(nCandidates) || ...
            ~isfinite(nCandidates) || nCandidates < 1 || nCandidates ~= round(nCandidates)
        error('Cascades:InvalidVulnerabilityCandidateCount', ...
            'The number of vulnerability candidates must be a positive integer.')
    end
    if size(pop,2) > nCandidates
        error('Cascades:InsufficientVulnerabilityCandidates', ...
            'A chromosome with %d contingencies cannot be formed from %d eligible branches.', size(pop,2), nCandidates)
    end

    % Optimizer operators can create fractional or out-of-range values.
    pop = round(pop);
    pop = min(max(pop,1),nCandidates);

    % Keep the first occurrence and replace each later duplicate with an
    % unused candidate. The candidate pool is guaranteed to be large enough.
    for i = 1:size(pop,1)
        used = false(1,nCandidates);
        for j = 1:size(pop,2)
            gene = pop(i,j);
            if used(gene)
                available = find(~used);
                gene = available(randi(numel(available)));
                pop(i,j) = gene;
            end
            used(gene) = true;
        end
    end
end
