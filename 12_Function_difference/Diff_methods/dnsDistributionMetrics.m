function metrics = dnsDistributionMetrics(referenceDNS,simulatedDNS,cvarLevel)
% DNSDISTRIBUTIONMETRICS compares two empirical DNS distributions.
% All events, including zero-DNS outcomes, are retained. Positive
% differences mean that the simulated system is safer than the reference.
%
% Inputs:
% referenceDNS      DNS outcomes in the reference distribution
% simulatedDNS      DNS outcomes in the simulated distribution
% cvarLevel         upper-tail CVaR confidence level, strictly between 0 and 1
%
% Outputs:
% metrics           structure containing mean DNS, Wasserstein-1 distance,
%                   beneficial/adverse distribution areas and empirical CVaR

%% History of changes/modifications/upgrades
% When              % Who               % What
% 28.07.2026        B.Gjorgiev          Created

    if nargin < 3 || isempty(cvarLevel), cvarLevel = 0.99; end
    if ~isnumeric(cvarLevel) || ~isreal(cvarLevel) || ~isscalar(cvarLevel) || ...
            ~isfinite(cvarLevel) || cvarLevel <= 0 || cvarLevel >= 1
        error('Cascades:InvalidCVaRLevel', ...
            'The DNS CVaR level must be a finite numeric scalar strictly between 0 and 1.')
    end

    referenceDNS = validateDNS(referenceDNS,'reference');
    simulatedDNS = validateDNS(simulatedDNS,'simulated');

    metrics.hasReference = ~isempty(referenceDNS);
    metrics.hasSimulation = ~isempty(simulatedDNS);
    metrics.valid = metrics.hasReference && metrics.hasSimulation;
    metrics.status = "valid";
    metrics.cvarLevel = cvarLevel;
    metrics.nReference = numel(referenceDNS);
    metrics.nSimulation = numel(simulatedDNS);
    metrics.tailMassReference = effectiveTailMass(numel(referenceDNS),cvarLevel);
    metrics.tailMassSimulation = effectiveTailMass(numel(simulatedDNS),cvarLevel);
    metrics.tailCountReference = ceil(metrics.tailMassReference);
    metrics.tailCountSimulation = ceil(metrics.tailMassSimulation);

    meanReference = NaN;
    meanSimulation = NaN;
    cvarReference = NaN;
    cvarSimulation = NaN;
    if metrics.hasReference
        meanReference = mean(referenceDNS);
        cvarReference = empiricalCVaR(referenceDNS,metrics.tailMassReference);
    end
    if metrics.hasSimulation
        meanSimulation = mean(simulatedDNS);
        cvarSimulation = empiricalCVaR(simulatedDNS,metrics.tailMassSimulation);
    end

    metrics.mean.reference = meanReference;
    metrics.mean.simulation = meanSimulation;
    metrics.mean.difference = NaN;
    metrics.wasserstein.raw = NaN;
    metrics.wasserstein.signed = NaN;
    metrics.wasserstein.beneficial = NaN;
    metrics.wasserstein.adverse = NaN;
    metrics.cvar.reference = cvarReference;
    metrics.cvar.simulation = cvarSimulation;
    metrics.cvar.difference = NaN;
    if ~metrics.valid
        if ~metrics.hasReference && metrics.hasSimulation
            metrics.status = "reference unavailable";
        elseif metrics.hasReference && ~metrics.hasSimulation
            metrics.status = "simulation unavailable";
        else
            metrics.status = "distributions unavailable";
        end
        return
    end

    meanDifference = meanReference-meanSimulation;
    rawWasserstein = wsdistance(referenceDNS,simulatedDNS);

    % In one dimension, W1 is the sum of the beneficial and adverse areas
    % between the risk curves. Their difference equals the mean-DNS
    % difference, which provides the security direction missing from W1.
    beneficialArea = max(0,(rawWasserstein+meanDifference)/2);
    adverseArea = max(0,(rawWasserstein-meanDifference)/2);
    signTolerance = max(1e-12,1e-12*max(abs([meanReference meanSimulation])));
    if abs(meanDifference) <= signTolerance
        signedWasserstein = 0;
    else
        signedWasserstein = sign(meanDifference)*rawWasserstein;
    end

    metrics.mean.difference = meanDifference;
    metrics.wasserstein.raw = rawWasserstein;
    metrics.wasserstein.signed = signedWasserstein;
    metrics.wasserstein.beneficial = beneficialArea;
    metrics.wasserstein.adverse = adverseArea;
    metrics.cvar.difference = cvarReference-cvarSimulation;
end


% Validate one empirical DNS sample and remove only negligible negative
% roundoff. Material negative DNS values indicate invalid upstream data.
function dns = validateDNS(dns,distributionName)

    if ~isnumeric(dns) || ~isreal(dns) || (~isvector(dns) && ~isempty(dns))
        error('Cascades:InvalidDNSDistribution', ...
            'The %s DNS distribution must be a real numeric vector.',distributionName)
    end

    dns = dns(:);
    if any(~isfinite(dns))
        error('Cascades:InvalidDNSDistribution', ...
            'The %s DNS distribution contains a nonfinite value.',distributionName)
    end

    scale = max([abs(dns);1]);
    tolerance = 1e-12*scale;
    if any(dns < -tolerance)
        error('Cascades:InvalidDNSDistribution', ...
            'The %s DNS distribution contains a negative value.',distributionName)
    end
    dns(dns < 0) = 0;
end


% Calculate the effective number of upper-tail observations. Values that
% should be integers are snapped to that integer to remove binary
% floating-point roundoff, e.g. CVaR99 with exactly 100 observations.
function tailMass = effectiveTailMass(nSamples,cvarLevel)

    tailMass = (1-cvarLevel)*nSamples;
    nearestInteger = round(tailMass);
    tolerance = 16*eps(max(abs(tailMass),1));
    if abs(tailMass-nearestInteger) <= tolerance
        tailMass = nearestInteger;
    end
end


% Calculate expected shortfall using exactly the requested upper-tail
% probability mass. Fractional boundary weighting avoids changing the CVaR
% level when the sample count is not a multiple of the tail percentage.
function cvar = empiricalCVaR(dns,tailMass)

    dns = sort(dns,'descend');
    completeSamples = floor(tailMass);
    fractionalSample = tailMass-completeSamples;

    tailSum = sum(dns(1:completeSamples));
    if fractionalSample > 0
        tailSum = tailSum+fractionalSample*dns(completeSamples+1);
    end
    cvar = tailSum/tailMass;
end
