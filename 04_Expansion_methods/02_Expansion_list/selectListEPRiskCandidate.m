function [winner,decision] = selectListEPRiskCandidate(currentRisk,candidateRisks,settings,mandated)
% SELECTLISTEPRISKCANDIDATE applies the mean-primary, CVaR-guarded policy.
% Ordinary risk-driven expansion accepts only a mean improvement that does
% not worsen CVaR beyond its tolerance. When mean already meets its target,
% CVaR recovery may instead drive the selection while mean remains within
% target. A budget or unmet noUpgs mandate preserves its authority and
% selects the least tail-violating option.

% Inputs:
% currentRisk       risk metrics for the currently accepted topology
% candidateRisks    cell array of risk metrics for candidate topologies
% settings          validated output of epRiskSettings
% mandated          true when budget or noUpgs requires an investment
%
% Outputs:
% winner            selected candidate position, or [] when none is admissible
% decision          details of the guard and any mandate override

%% History of changes/modifications/upgrades
% When              % Who               % What
% 28.07.2026        B.Gjorgiev          Created

    if ~islogical(mandated) || ~isscalar(mandated)
        error('Cascades:InvalidListEPMandateStatus', ...
            'The list-EP mandate status must be a logical scalar.')
    end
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
    admissible = false(nCandidates,1);

    meanScale = max(abs([currentRisk.mean.simulation 1]));
    cvarScale = max(abs([currentRisk.cvar.simulation 1]));
    meanTolerance = settings.meanImprovementTolerance+1e-12*meanScale;
    cvarTolerance = settings.cvarGuardTolerance+1e-12*cvarScale;
    numericalCVaRTolerance = 1e-12*cvarScale;
    tailRecovery = currentRisk.meanTargetMet && ~currentRisk.cvarTargetMet;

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
        improvesMean = candidateMean(i) < currentRisk.mean.simulation-meanTolerance;
        respectsCVaR = candidateCVaR(i) <= currentRisk.cvar.simulation+cvarTolerance;
        preservesCVaRTarget = ~currentRisk.cvarTargetMet || candidate.cvarTargetMet;
        if tailRecovery
            improvesCVaR = candidateCVaR(i) < ...
                currentRisk.cvar.simulation-numericalCVaRTolerance;
            admissible(i) = candidate.meanTargetMet && improvesCVaR;
        else
            reachesTarget = ~currentRisk.targetMet && candidate.targetMet;
            admissible(i) = (reachesTarget && respectsCVaR) || ...
                (improvesMean && respectsCVaR && preservesCVaRTarget);
        end
    end

    decision.admissible = admissible;
    decision.guardOverridden = false;
    decision.cvarGuardOverridden = false;
    decision.policyOverridden = false;
    decision.mode = "mean primary";
    decision.reason = "admissible candidate";
    if tailRecovery,  decision.mode = "CVaR recovery";  end

    if any(admissible)
        positions = find(admissible);
        if tailRecovery
            order = sortrows([candidateCVaR(positions),candidateMean(positions),positions],[1 2 3]);
        else
            order = sortrows([candidateMean(positions),candidateCVaR(positions),positions],[1 2 3]);
        end
        winner = order(1,3);
    elseif ~mandated
        winner = [];
        if tailRecovery
            decision.reason = "no candidate improves CVaR while keeping mean DNS within its target";
        else
            decision.reason = "no candidate satisfies the mean-primary, CVaR-guarded policy";
        end
    else
        losesCVaRTarget = currentRisk.cvarTargetMet & ...
            ~cellfun(@(candidate) candidate.cvarTargetMet,candidateRisks(:));
        tailViolation = max(0,candidateCVaR-currentRisk.cvar.simulation-cvarTolerance);
        order = sortrows([losesCVaRTarget,tailViolation,candidateMean, ...
            candidateCVaR,(1:nCandidates)'],[1 2 3 4 5]);
        winner = order(1,5);
        decision.policyOverridden = true;
        decision.cvarGuardOverridden = candidateCVaR(winner) > ...
            currentRisk.cvar.simulation+cvarTolerance;
        decision.guardOverridden = decision.cvarGuardOverridden;
        if decision.cvarGuardOverridden
            decision.reason = "budget or noUpgs mandate selected the least-CVaR-violating candidate";
        else
            decision.reason = "budget or noUpgs mandate selected a candidate outside the ordinary risk policy";
        end
    end
end
