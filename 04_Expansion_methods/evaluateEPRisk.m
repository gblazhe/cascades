function risk = evaluateEPRisk(cp,cfsResults,settings)
% EVALUATEEPRISK calculates the full-support mean and upper-tail CVaR used
% by expansion planning. All simulated events, including zero-DNS events,
% participate in both quantities.

% Inputs:
% cp            control parameters containing the reference DNS data
% cfsResults    CFS results for the topology being evaluated
% settings      validated output of epRiskSettings
%
% Outputs:
% risk          DNS metrics, target violations and sampling information

%% History of changes/modifications/upgrades
% When              % Who               % What
% 29.07.2026        B.Gjorgiev          Created
% 25.10.2026        B.Gjorgiev          Checked matching DNS modes for planning risk (assisted by Codex, Astra 6.0)

    cp = checkDNSReference(cp);
    checkDNSResult(cp,cfsResults);
    if ~isfield(cp,'dnsResType') || ~isnumeric(cp.dnsResType) || ...
            ~isreal(cp.dnsResType) || ~isscalar(cp.dnsResType) || ...
            ~isfinite(cp.dnsResType) || ~ismember(cp.dnsResType,[1 2])
        error('Cascades:InvalidDNSResultType', ...
            'cp.dnsResType must be 1 (normalized DNS) or 2 (DNS in MW).')
    elseif cp.dnsResType == 1
        referenceDNS = cp.Ref.dnsNo;
        simulatedDNS = cfsResults.dnsNo;
        units = 'fraction of demand';
    else
        referenceDNS = cp.Ref.dnsMw;
        simulatedDNS = cfsResults.dnsMw;
        units = 'MW';
    end

    [referenceDNS,referenceSupport] = prepareDNSReference(referenceDNS,cp.Ref,true);
    risk = dnsDistributionMetrics(referenceDNS,simulatedDNS,settings.cvarLevel);
    if ~risk.valid
        error('Cascades:MissingEPRiskDistribution', ...
            'Mean-CVaR expansion requires nonempty reference and simulated DNS distributions.')
    end

    meanScale = max(abs([risk.mean.reference risk.mean.simulation 1]));
    cvarScale = max(abs([risk.cvar.reference risk.cvar.simulation 1]));
    meanTolerance = settings.meanTolerance+1e-12*meanScale;
    cvarTolerance = settings.cvarTolerance+1e-12*cvarScale;

    risk.units = units;
    risk.policy = settings.policy;
    risk.referenceSupport = referenceSupport;
    risk.meanTolerance = settings.meanTolerance;
    risk.cvarTolerance = settings.cvarTolerance;
    risk.effectiveMeanTargetTolerance = meanTolerance;
    risk.effectiveCVaRTargetTolerance = cvarTolerance;
    risk.meanTarget = risk.mean.reference+meanTolerance;
    risk.cvarTarget = risk.cvar.reference+cvarTolerance;
    risk.meanExcess = max(0,risk.mean.simulation-risk.meanTarget);
    risk.cvarExcess = max(0,risk.cvar.simulation-risk.cvarTarget);
    risk.normalizedViolation = risk.meanExcess/meanScale+risk.cvarExcess/cvarScale;
    risk.meanTargetMet = risk.meanExcess == 0;
    risk.cvarTargetMet = risk.cvarExcess == 0;
    risk.targetMet = risk.meanTargetMet && risk.cvarTargetMet;
    risk.tailAdequate = risk.tailMassReference >= settings.minTailSamples && ...
        risk.tailMassSimulation >= settings.minTailSamples;
end
