function [winner,selectionMode] = selectListEPRiskCandidate(currentRisk,candidateRisks)
% SELECTLISTEPRISKCANDIDATE ranks list-EP candidates under the mean-CVaR
% policy. Mean DNS is the primary ranking quantity until its reference
% target is met. If only the CVaR target remains unmet, CVaR becomes primary.
% The other metric and the candidate position provide deterministic
% tie-breaks. Candidate selection does not require an improvement in one
% iteration because list EP evaluates convergence over successive upgrades.

% Inputs:
% currentRisk       risk metrics for the currently accepted topology
% candidateRisks    cell array of risk metrics for candidate topologies
%
% Outputs:
% winner            selected candidate position
% selectionMode     primary metric used to rank the candidates

%% History of changes/modifications/upgrades
% When              % Who               % What
% 28.07.2026        B.Gjorgiev          Created (assisted by Codex, Sol 5.6)
% 30.07.2026        B.Gjorgiev          Restored iterative list-EP selection (assisted by Codex, Sol 5.6)

    if ~iscell(candidateRisks) || isempty(candidateRisks)
        error('Cascades:InvalidListEPRiskCandidates', ...
            'candidateRisks must be a nonempty cell array.')
    end
    requiredCurrentFields = {'valid','mean','cvar','meanTargetMet','cvarTargetMet','targetMet'};
    if ~isstruct(currentRisk) || ~isscalar(currentRisk) || ...
            ~all(isfield(currentRisk,requiredCurrentFields)) || ~currentRisk.valid || ...
            ~isfinite(currentRisk.mean.simulation) || ~isfinite(currentRisk.cvar.simulation) || ...
            ~islogical(currentRisk.meanTargetMet) || ~isscalar(currentRisk.meanTargetMet) || ...
            ~islogical(currentRisk.cvarTargetMet) || ~isscalar(currentRisk.cvarTargetMet) || ...
            ~islogical(currentRisk.targetMet) || ~isscalar(currentRisk.targetMet)
        error('Cascades:InvalidCurrentListEPRisk', ...
            'The current topology has invalid DNS risk metrics.')
    end

    nCandidates = numel(candidateRisks);
    candidateMean = zeros(nCandidates,1);
    candidateCVaR = zeros(nCandidates,1);

    for i = 1 : nCandidates
        candidate = candidateRisks{i};
        if ~isstruct(candidate) || ~isscalar(candidate) || ...
                ~all(isfield(candidate,{'valid','mean','cvar','meanTargetMet', ...
                'cvarTargetMet','targetMet'})) || ...
                ~candidate.valid || ~isfinite(candidate.mean.simulation) || ...
                ~isfinite(candidate.cvar.simulation) || ...
                ~islogical(candidate.meanTargetMet) || ~isscalar(candidate.meanTargetMet) || ...
                ~islogical(candidate.cvarTargetMet) || ~isscalar(candidate.cvarTargetMet) || ...
                ~islogical(candidate.targetMet) || ~isscalar(candidate.targetMet)
            error('Cascades:InvalidListEPRiskCandidate', ...
                'Expansion candidate %d has invalid DNS risk metrics.',i)
        end
        candidateMean(i) = candidate.mean.simulation;
        candidateCVaR(i) = candidate.cvar.simulation;
    end

    candidatePosition = (1:nCandidates)';
    if currentRisk.meanTargetMet && ~currentRisk.cvarTargetMet
        selectionMode = "CVaR recovery";
        order = sortrows([candidateCVaR candidateMean candidatePosition],[1 2 3]);
    else
        selectionMode = "mean primary";
        order = sortrows([candidateMean candidateCVaR candidatePosition],[1 2 3]);
    end
    winner = order(1,3);
end
