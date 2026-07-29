function distance = jensenShannonDistance(referenceSample,simulatedSample,sampleType,nPositiveBins)
% JENSENSHANNONDISTANCE calculates a normalized Jensen-Shannon distance
% between two empirical distributions. For DNS, this is a reference-binned
% distance: exchanging the input samples can change the bins and the result.
% Natural logarithms are used and the square root of the divergence divided
% by log(2) gives a distance in [0,1].
%
% DNS samples use an exact zero-DNS category, positive linear bins fixed by
% the reference maximum, and one overflow category. Consequently, candidate
% comparisons use the same bins, while Wasserstein remains responsible for
% measuring how far DNS outcomes move. Count samples use their exact
% nonnegative integer categories.
%
% Inputs:
% referenceSample   complete empirical reference sample
% simulatedSample   complete empirical simulation sample
% sampleType        'dns' for nonnegative DNS or 'count' for integer counts
% nPositiveBins     number of positive DNS bins; used only for sampleType 'dns'
%
% Outputs:
% distance          normalized Jensen-Shannon distance in [0,1]

%% History of changes/modifications/upgrades
% When              % Who               % What
% 29.07.2026        B.Gjorgiev          Created

    if nargin < 4,  nPositiveBins = [];  end
    if ~(ischar(sampleType) || (isstring(sampleType) && isscalar(sampleType)))
        error('Cascades:InvalidJensenShannonSampleType', ...
            'The Jensen-Shannon sample type must be ''dns'' or ''count''.')
    end
    sampleType = char(sampleType);
    referenceSample = validateSample(referenceSample,'reference');
    simulatedSample = validateSample(simulatedSample,'simulation');

    switch sampleType
        case 'dns'
            referenceSample = cleanDNSRoundoff(referenceSample,'reference');
            simulatedSample = cleanDNSRoundoff(simulatedSample,'simulation');
            if ~isnumeric(nPositiveBins) || ~isreal(nPositiveBins) || ...
                    ~isscalar(nPositiveBins) || ~isfinite(nPositiveBins) || ...
                    nPositiveBins < 1 || nPositiveBins ~= fix(nPositiveBins)
                error('Cascades:InvalidJensenShannonBinCount', ...
                    'The number of positive DNS bins must be a positive integer.')
            end
            [referenceProbability,simulatedProbability] = ...
                dnsProbabilities(referenceSample,simulatedSample,nPositiveBins);
        case 'count'
            if any(referenceSample < 0) || any(simulatedSample < 0) || ...
                    any(referenceSample ~= fix(referenceSample)) || any(simulatedSample ~= fix(simulatedSample))
                error('Cascades:InvalidJensenShannonCountSample', ...
                    'Line-outage samples must contain nonnegative integer counts.')
            end
            [referenceProbability,simulatedProbability] = ...
                countProbabilities(referenceSample,simulatedSample);
        otherwise
            error('Cascades:InvalidJensenShannonSampleType', ...
                'The Jensen-Shannon sample type must be ''dns'' or ''count''.')
    end

    mixtureProbability = (referenceProbability+simulatedProbability)/2;
    referencePositive = referenceProbability > 0;
    simulatedPositive = simulatedProbability > 0;
    divergence = 0.5*sum(referenceProbability(referencePositive).* ...
        log(referenceProbability(referencePositive)./mixtureProbability(referencePositive)))+ ...
        0.5*sum(simulatedProbability(simulatedPositive).* ...
        log(simulatedProbability(simulatedPositive)./mixtureProbability(simulatedPositive)));

    % The normalized divergence is theoretically within [0,1]. Clamp only
    % floating-point roundoff before taking its square root.
    normalizedDivergence = divergence/log(2);
    tolerance = 64*eps(max(abs(normalizedDivergence),1));
    if normalizedDivergence < -tolerance || normalizedDivergence > 1+tolerance
        error('Cascades:InvalidJensenShannonResult', ...
            'The normalized Jensen-Shannon divergence is outside its theoretical range.')
    end
    distance = sqrt(min(max(normalizedDivergence,0),1));
end


% Validate the common requirements of a complete empirical sample.
function sample = validateSample(sample,sampleName)

    if ~isnumeric(sample) || ~isreal(sample) || ~isvector(sample) || isempty(sample)
        error('Cascades:InvalidJensenShannonSample', ...
            'The Jensen-Shannon %s sample must be a nonempty real numeric vector.',sampleName)
    end
    sample = sample(:);
    if any(~isfinite(sample))
        error('Cascades:InvalidJensenShannonSample', ...
            'The Jensen-Shannon %s sample must contain finite values.',sampleName)
    end
end


% Remove negligible negative DNS caused by numerical roundoff. Material
% negative values indicate invalid upstream results.
function sample = cleanDNSRoundoff(sample,sampleName)

    tolerance = 1e-12*max([abs(sample);1]);
    if any(sample < -tolerance)
        error('Cascades:InvalidJensenShannonSample', ...
            'The Jensen-Shannon %s DNS sample contains a negative value.',sampleName)
    end
    sample(sample < 0) = 0;
end


% Represent exact zero DNS separately from the positive DNS distribution.
% Bins above the reference maximum are deliberately combined because JS
% measures probability separation rather than outcome displacement.
function [referenceProbability,simulatedProbability] = ...
        dnsProbabilities(referenceSample,simulatedSample,nPositiveBins)

    referenceMaximum = max(referenceSample);
    if referenceMaximum == 0
        referenceCounts = [numel(referenceSample) 0];
        simulatedCounts = [sum(simulatedSample == 0) sum(simulatedSample > 0)];
    else
        positiveEdges = linspace(0,referenceMaximum,nPositiveBins+1);
        referencePositive = referenceSample(referenceSample > 0);
        simulatedPositive = simulatedSample( ...
            simulatedSample > 0 & simulatedSample <= referenceMaximum);
        referenceCounts = [sum(referenceSample == 0) ...
            histcounts(referencePositive,positiveEdges) ...
            sum(referenceSample > referenceMaximum)];
        simulatedCounts = [sum(simulatedSample == 0) ...
            histcounts(simulatedPositive,positiveEdges) ...
            sum(simulatedSample > referenceMaximum)];
    end
    referenceProbability = referenceCounts/numel(referenceSample);
    simulatedProbability = simulatedCounts/numel(simulatedSample);
end


% Each line-outage count is already a discrete category, so no smoothing or
% arbitrary bin width is required.
function [referenceProbability,simulatedProbability] = ...
        countProbabilities(referenceSample,simulatedSample)

    referenceSize = numel(referenceSample);
    [~,~,categoryIndex] = unique([referenceSample;simulatedSample]);
    categoryCount = max(categoryIndex);
    referenceCounts = accumarray(categoryIndex(1:referenceSize),1,[categoryCount 1])';
    simulatedCounts = accumarray(categoryIndex(referenceSize+1:end),1,[categoryCount 1])';
    referenceProbability = referenceCounts/numel(referenceSample);
    simulatedProbability = simulatedCounts/numel(simulatedSample);
end
