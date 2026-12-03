function [ disDiff, dnsMetrics ] = diffEstimation( dnsNo, dnsMw, lineTripped, cp )
% DIFFESTIMATION is used to calculate the difference/distance between
% distributions:
% (1) the difference between DNS risk curves (CCDFs)
% (2) the difference between PMFs of line-outage counts
% The obtained results are used as a measure for:
% (1) the difference between data and simulation results
% (2) the difference between two systems/configurations from security point of view
% (3) system expansion planning
% (4) to assess the difference between different simulation models

% NOTE! Different terminology may be used, i.e., "distance" instead of "difference".

% Inputs:
% lS1               [1 x nH*nC] a vector containing the normalized DNS occurring after simulating all contingencies
% lS2               [1 x nH*nC] a vector containing the DNS in MW occurring after simulating all contingencies
% lineTripped       [1 x nH*nC] a vector containing the Line tripped occurring after simulating all contingencies
% cp                a data structure containing all of the control parameters

% Outputs:
% disDiff           [2 x 1] vector containing the 1) DNS distributions
%                   difference; 2) Line failure occurrence distributions difference
% dnsMetrics        optional full-support mean, CVaR and Wasserstein DNS
%                   comparison, including zero-DNS outcomes; distance.logDNS
%                   identifies the scale of the selected comparison score

%% History of changes/modifications/upgrades
% When              % Who               % What
% 00.00.2017        B.Gjorgiev          Created
% 00.07.2022        B.Gjorgiev          New methods are added: Area under the curve difference, Wasserstein distance
% 28.07.2026        B.Gjorgiev          Added full-support DNS metrics and mean direction for unsigned methods
% 29.07.2026        B.Gjorgiev          Replaced the disabled KL estimator with normalized Jensen-Shannon distance
% 29.07.2026        B.Gjorgiev          Corrected the Euclidean line-outage support and security direction
% 29.07.2026        B.Gjorgiev          Validated simulated samples before calculating distribution differences
% 25.10.2026        B.Gjorgiev          Matched DNS modes and complete event distributions (assisted by Codex, Astra 6.0)
% 27.11.2026        B.Gjorgiev          Enabled historical DNS comparisons for every distance method (assisted by Codex, Astra 6.0)
% 30.11.2026        B.Gjorgiev          Added optional log10 DNS comparisons for methods 4, 6 and 7 (assisted by Codex, Astra 6.0)

    %% Select the DNS output and comparison method
    cp = checkDNSReference(cp);
    skipDifference = isfield(cp,'narMDNS') || isfield(cp,'assignSR');
    if cp.dnsResType == 1, loadShedded = dnsNo; else, loadShedded = dnsMw; end
    loadSheddedAll = loadShedded;
    lineTrippedAll = lineTripped;

    % Distribution difference reported by disDiff
    distM = 7;
    % Method 4 (Euclidean distance)
    % Method 5 (Normalized Jensen-Shannon distance)
    % Method 6 (Area under the curve difference)
    % Method 7 (Wasserstein distance) (Default)

    logDNS = false;
    % false: compare DNS in its original units (Default).
    % true: methods 4, 6 and 7 compare on the log10(DNS) axis.
    % Wasserstein and area difference then have units of decades; Euclidean
    % compares CCDF probabilities at evenly spaced log10(DNS) values.
    % Compared DNS values must be positive after the existing historical
    % blackout-only selection. No zero values are replaced or newly omitted.
    % Line-outage scores and full-support DNS summary metrics stay linear.

    % Programmatic callers may override this local selection without adding
    % it to the configuration files.
    if isfield(cp,'distM'),  distM = cp.distM;  end
    if isfield(cp,'logDNS'),  logDNS = cp.logDNS;  end

    % Set JS bins
    jsPositiveBins = 100;
    % Method 5 keeps exact zero DNS as a separate probability mass, uses
    % fixed positive-DNS bins based on the reference, and adds one overflow
    % bin. Wasserstein remains the appropriate measure of DNS displacement.

    % CVaR is reported for every CFS result, independently of the EP policy.
    cvarLevel = 0.99;
    if isfield(cp,'cvarLevel'),  cvarLevel = cp.cvarLevel;  end

    %% Initialize the reference and shared DNS metrics
    if isfield(cp,'Ref'),  Ref = cp.Ref;  else,  Ref = [];  end
    % Reference DNS and line-outage distributions are optional in
    % vulnerability and simple-CFS runs.
    if isempty(Ref)
        Ref = struct('dnsNo',[],'dnsMw',[],'nlf',[]);
    elseif ~isstruct(Ref) || ~isscalar(Ref)
        error('Cascades:InvalidDistributionReference', ...
            'cp.Ref must be empty or a scalar structure.')
    end
    if ~isfield(Ref,'dnsNo'),  Ref.dnsNo = [];  end
    if ~isfield(Ref,'dnsMw'),  Ref.dnsMw = [];  end
    if isfield(cp,'selMethod'),  selMethod = cp.selMethod;  else,  selMethod = 0;  end % method selected
    if cp.dnsResType == 1,  refDNS = Ref.dnsNo;  else,  refDNS = Ref.dnsMw; end

    % Every distance method supports historical blackout-only references.
    % Full-distribution summary metrics still require complete DNS samples.
    % Vulnerability and sample runs have no distance objective, so they can
    % still report simulation mean/CVaR without requiring a reference.
    validDistributionMetric = isnumeric(distM) && isreal(distM) && ...
        isscalar(distM) && isfinite(distM) && ismember(distM,[4 5 6 7]);
    blackoutOnly = false;
    if ~skipDifference && validDistributionMetric
        loadSheddedAll = validateSimulatedDNS(loadSheddedAll);
        loadShedded = loadSheddedAll;
        [loadShedded,lineTripped,blackoutOnly] = zeroRem(loadShedded,lineTripped,cp);
        if distM ~= 4
            % DNS conditioning does not change the line-outage sample.
            lineTripped = lineTrippedAll;
        end
    end
    requiresFullSupport = ~skipDifference && validDistributionMetric && ...
        ismember(distM,[5 6 7]) && ~blackoutOnly;
    if nargout > 1 || (~skipDifference && validDistributionMetric)
        [metricsReferenceDNS,referenceSupport] = ...
            prepareDNSReference(refDNS,Ref,requiresFullSupport);
    end
    if nargout > 1
        dnsMetrics = dnsDistributionMetrics(metricsReferenceDNS,loadSheddedAll,cvarLevel);
        dnsMetrics.referenceSupport = referenceSupport;
        if cp.dnsResType == 1
            dnsMetrics.units = 'fraction of demand';
        else
            dnsMetrics.units = 'MW';
        end
        dnsMetrics.comparisonValid = dnsMetrics.valid && referenceSupport.known;
        if dnsMetrics.valid && ~referenceSupport.known
            dnsMetrics.status = "reference support unknown";
        end
        if skipDifference,  dnsMetrics.distance.method = [];  else,  dnsMetrics.distance.method = distM;  end
        dnsMetrics.distance.raw = [];
        dnsMetrics.distance.signed = [];
        dnsMetrics.distance.logDNS = [];
    end

    % Vulnerability and sample runs do not use a distribution difference,
    % but their DNS mean and CVaR remain available in dnsMetrics.
    if skipDifference
        disDiff = repmat(' ',[1,2]);
        return
    end

    % Method selection check
    if ~validDistributionMetric
        error('Cascades:InvalidDistributionMetric', ...
            'cp.distM must select supported method 4, 5, 6 or 7.')
    end
    if ~islogical(logDNS) || ~isscalar(logDNS)
        error('Cascades:InvalidLogDNSFlag', ...
            'logDNS must be true or false.')
    end
    if logDNS && distM == 5
        error('Cascades:UnsupportedLogDNSMethod', ...
            'logDNS supports methods 4, 6 and 7; Jensen-Shannon (method 5) requires logDNS = false.')
    end
    validateSimulatedLineFailures(lineTrippedAll);

    if ~referenceSupport.known && ~blackoutOnly
        % A known total count with unexplained missing values is not a
        % documented blackout-only sample and cannot be repaired by guessing.
        prepareDNSReference(refDNS,Ref,true);
    end
    if nargout > 1
        dnsMetrics.distance.blackoutOnly = blackoutOnly;
        dnsMetrics.distance.logDNS = logDNS;
    end

    %% The difference between DNS distributions
    refDNS  = sort(metricsReferenceDNS);
    refN    = length(refDNS);
    refCCDF = 1-(0:(refN-1))'/refN;
    simDNS  = sort(loadShedded);
    simN    = length(simDNS);
    simCCDF = 1-(0:(simN-1))'/simN;

    comparisonRefDNS = refDNS;
    comparisonSimDNS = simDNS;
    if requiresFullSupport
        % Complete references retain all simulation outcomes.
        comparisonRefDNS = metricsReferenceDNS;
        comparisonSimDNS = loadSheddedAll(:);
    end

    if logDNS && ~isempty(comparisonRefDNS) && ...
            (any(comparisonRefDNS <= 0) || any(comparisonSimDNS <= 0))
        error('Cascades:NonpositiveLogDNS', ...
            ['Log10 DNS comparison requires positive values in both compared samples. ' ...
             'This comparison includes zero-DNS outcomes; set logDNS = false to retain them.'])
    end

    if ~isempty(comparisonRefDNS) % if the reference DNS vector is not empty
        if ~blackoutOnly || ~isempty(simDNS)
            if isempty(comparisonSimDNS)
                rawDiffD = Inf;
                signedDiffD = Inf;
            else
                dnsMeanReference = mean(comparisonRefDNS);
                dnsMeanSimulation = mean(comparisonSimDNS);
                dnsDirection = dnsMeanReference-dnsMeanSimulation;
                dnsDirectionScale = max(abs([dnsMeanReference dnsMeanSimulation]));
                switch distM
                    case 4
                        % Method 4 (Euclidean distance)
                        signedDiffD = euclidean(refDNS,refCCDF,simDNS,simCCDF,logDNS);
                        rawDiffD = abs(signedDiffD);
                    case 5
                        % Method 5 (normalized Jensen-Shannon distance)
                        rawDiffD = jensenShannonDistance( ...
                            comparisonRefDNS,comparisonSimDNS,'dns',jsPositiveBins);
                        signedDiffD = applyDirection(rawDiffD,dnsDirection,dnsDirectionScale);
                    case 6
                        % Method 6 (signed risk-curve area difference).
                        % Log mode compares geometric means through their
                        % logarithms; positive and negative gaps can cancel.
                        if logDNS
                            signedDiffD = mean(log10(comparisonRefDNS))-mean(log10(comparisonSimDNS));
                        else
                            signedDiffD = dnsDirection;
                        end
                        rawDiffD = abs(signedDiffD);
                    case 7
                        % Method 7 (Wasserstein distance)
                        if logDNS
                            rawDiffD = wsdistance(log10(comparisonRefDNS),log10(comparisonSimDNS));
                        else
                            rawDiffD = wsdistance(comparisonRefDNS,comparisonSimDNS);
                        end
                        % Security direction still follows mean DNS in the
                        % original units; calibration uses the raw distance.
                        signedDiffD = applyDirection(rawDiffD,dnsDirection,dnsDirectionScale);
                end
            end
            if selMethod == 2,  diffD = rawDiffD;  else,  diffD = signedDiffD;  end
        else
            diffD = inf;
            rawDiffD = inf;
            signedDiffD = inf;
        end
    else
        diffD = [];
        rawDiffD = [];
        signedDiffD = [];
    end
    if nargout > 1
        dnsMetrics.distance.raw = rawDiffD;
        dnsMetrics.distance.signed = signedDiffD;
    end

    %% The difference between Line outage occurrences distributions
    requiresFullLineSupport = ismember(distM,[5 6 7]);
    %__________________________________________________________________________
    % Read the reference data (historical data or configuration of interest)   
    lineReferenceFromPMF = isfield(Ref,'pdfL') && ~isempty(Ref.pdfL);
    lineOmissionDeclared = false;
    if isfield(Ref,'zeroNLFOmitted') && ~isempty(Ref.zeroNLFOmitted)
        if ~islogical(Ref.zeroNLFOmitted) || ~isscalar(Ref.zeroNLFOmitted)
            error('Cascades:InvalidLineReferenceZeroOmissionFlag', ...
                'Ref.zeroNLFOmitted must be empty or a logical scalar.')
        end
        lineOmissionDeclared = Ref.zeroNLFOmitted;
    end
    hasEmpiricalLineReference = ...
        (isfield(Ref,'nlf') && ~isempty(Ref.nlf)) || lineOmissionDeclared;

    if lineReferenceFromPMF && ~requiresFullLineSupport
        storedLinePMF = Ref.pdfL;
        if ~isnumeric(storedLinePMF) || ~isreal(storedLinePMF) || ...
                ~isvector(storedLinePMF) || isempty(storedLinePMF) || ...
                any(~isfinite(storedLinePMF)) || any(storedLinePMF < 0) || ...
                sum(storedLinePMF) <= 0
            error('Cascades:InvalidLineFailurePMF', ...
                'Ref.pdfL must be a nonempty finite nonnegative probability vector.')
        end
        refPMF = storedLinePMF(:)/sum(storedLinePMF);
        refNLF = [];
    elseif requiresFullLineSupport && ~hasEmpiricalLineReference
        % A probability-only line reference cannot establish its zero-event
        % support. Leave the optional line comparison empty; the DNS
        % comparison remains valid and is the objective in single-objective
        % expansion and calibration.
        refNLF = [];
        refPMF = [];
    else
        if isfield(Ref,'nlf'),  refNLF = Ref.nlf;  else,  refNLF = [];  end
        if requiresFullLineSupport || (lineOmissionDeclared && referenceSupport.known)
            refNLF = prepareLineFailureReference( ...
                refNLF,referenceSupport.totalEvents,Ref);
        end
        if ~isempty(refNLF)
            refH   = histcounts(refNLF, max(max(refNLF),1))';
            refPMF = refH/sum(refH);
        else
            refPMF = [];
        end
    end
    
    %__________________________________________________________________________
    % Read the simulated line-outage counts
    simNLF = lineTripped;
    
    if ~isempty(refPMF)     
        if ~blackoutOnly || ~isempty(simNLF)
            comparisonSimNLF = simNLF;
            if requiresFullLineSupport,  comparisonSimNLF = lineTrippedAll(:);  end
            if isempty(comparisonSimNLF)
                diffL = Inf;
            else
                if lineReferenceFromPMF && isempty(refNLF)
                    lineMeanReference = sum((1:numel(refPMF))'.*refPMF);
                else
                    lineMeanReference = mean(refNLF);
                end
                lineMeanSimulation = mean(comparisonSimNLF);
                lineDirection = lineMeanReference-lineMeanSimulation;
                lineDirectionScale = max(abs([lineMeanReference lineMeanSimulation]));
                switch distM
                    case 4
                        % Method 4 (Euclidean distance). Both PMFs use the
                        % same outage-count categories, including missing
                        % categories and the longer tail of either sample.
                        lineSamples = [refNLF(:); comparisonSimNLF(:)];
                        if any(~isfinite(lineSamples)) || any(lineSamples < 0) || ...
                                any(lineSamples ~= fix(lineSamples))
                            error('Cascades:InvalidLineFailureSample', ...
                                'Line-outage samples must contain finite nonnegative integer counts.')
                        end
                        if lineReferenceFromPMF && isempty(refNLF)
                            referenceCategories = (1:numel(refPMF))';
                            referenceProbability = refPMF;
                        else
                            [referenceCategories,~,referenceIndex] = unique(refNLF(:));
                            referenceProbability = accumarray(referenceIndex,1)/numel(refNLF);
                        end
                        [simulationCategories,~,simulationIndex] = unique(comparisonSimNLF(:));
                        simulationProbability = accumarray(simulationIndex,1)/numel(comparisonSimNLF);
                        minimumCategory = min([referenceCategories;simulationCategories]);
                        maximumCategory = max([referenceCategories;simulationCategories]);
                        categoryCount = maximumCategory-minimumCategory+1;
                        referenceLinePMF = zeros(categoryCount,1);
                        simulationLinePMF = zeros(categoryCount,1);
                        referenceLinePMF(referenceCategories-minimumCategory+1) = referenceProbability;
                        simulationLinePMF(simulationCategories-minimumCategory+1) = simulationProbability;
                        % A translated positive axis retains a possible
                        % zero-outage category in the generic Euclidean helper.
                        categoryAxis = (1:categoryCount)';
                        rawDifference = abs(euclidean( categoryAxis, referenceLinePMF, ...
                            categoryAxis, simulationLinePMF ));
                        if selMethod == 2
                            diffL = rawDifference;
                        else
                            diffL = applyDirection(rawDifference,lineDirection,lineDirectionScale);
                        end
                    case 5
                        % Method 5 (normalized Jensen-Shannon distance)
                        rawDifference = jensenShannonDistance( ...
                            refNLF,comparisonSimNLF,'count');
                        if selMethod == 2
                            diffL = rawDifference;
                        else
                            diffL = applyDirection(rawDifference,lineDirection,lineDirectionScale);
                        end
                    case 6
                        % Method 6 (full risk-curve area difference)
                        diffL = lineDirection;
                    case 7
                        % Method 7 (Wasserstein distance)
                        rawDifference = wsdistance( refNLF, comparisonSimNLF );
                        if selMethod == 2
                            diffL = rawDifference;
                        else
                            diffL = applyDirection(rawDifference,lineDirection,lineDirectionScale);
                        end
                end

                % Calculate the absolute value if calibration is performed
                if selMethod == 2
                    diffL = abs(diffL);
                end
            end
        else
            diffL = inf;
        end
    else
        diffL = [];
    end

    %% Return the DNS and line-outage differences as separate objectives
    disDiff = [diffD; diffL];
end


% Validate full-support DNS independently of whether optional metrics are
% requested. Negligible negative roundoff is treated consistently with the
% reported DNS metrics.
function dns = validateSimulatedDNS(dns)

    if ~isnumeric(dns) || ~isreal(dns) || (~isvector(dns) && ~isempty(dns))
        error('Cascades:InvalidDNSDistribution', ...
            'The simulated DNS distribution must be a real numeric vector.')
    end
    dns = dns(:);
    if any(~isfinite(dns))
        error('Cascades:InvalidDNSDistribution', ...
            'The simulated DNS distribution contains a nonfinite value.')
    end
    tolerance = 1e-12*max([abs(dns);1]);
    if any(dns < -tolerance)
        error('Cascades:InvalidDNSDistribution', ...
            'The simulated DNS distribution contains a negative value.')
    end
    dns(dns < 0) = 0;
end


% Validate the raw simulated line-failure sample before zero removal or a
% distribution metric can hide or propagate an invalid count.
function validateSimulatedLineFailures(lineFailures)

    if ~isnumeric(lineFailures) || ~isreal(lineFailures) || ...
            (~isvector(lineFailures) && ~isempty(lineFailures)) || ...
            any(~isfinite(lineFailures)) || any(lineFailures < 0) || ...
            any(lineFailures ~= fix(lineFailures))
        error('Cascades:InvalidLineFailureSample', ...
            'Simulated line-outage samples must contain finite nonnegative integer counts.')
    end
end


% Add security direction to an unsigned distance. Values within numerical
% roundoff of equal means are treated as directionally neutral.
function signedDistance = applyDirection(distance,direction,scale)

    tolerance = max(1e-12,1e-12*scale);
    if abs(direction) <= tolerance
        signedDistance = 0;
    else
        signedDistance = sign(direction)*distance;
    end
end


% Validate the line-failure reference against the same event count as DNS.
% Missing zero-failure outcomes are restored only when the reference
% explicitly declares that representation.
function referenceNLF = prepareLineFailureReference(referenceNLF,totalEvents,Ref)

    if ~isnumeric(referenceNLF) || ~isreal(referenceNLF) || ...
            (~isvector(referenceNLF) && ~isempty(referenceNLF))
        error('Cascades:InvalidLineFailureReference', ...
            'Ref.nlf must be a real numeric vector.')
    end
    referenceNLF = referenceNLF(:);
    if any(~isfinite(referenceNLF)) || any(referenceNLF < 0) || ...
            any(referenceNLF ~= fix(referenceNLF))
        error('Cascades:InvalidLineFailureReference', ...
            'Ref.nlf must contain finite nonnegative integer event counts.')
    end

    zeroNLFOmitted = false;
    if isfield(Ref,'zeroNLFOmitted') && ~isempty(Ref.zeroNLFOmitted)
        zeroNLFOmitted = Ref.zeroNLFOmitted;
        if ~islogical(zeroNLFOmitted) || ~isscalar(zeroNLFOmitted)
            error('Cascades:InvalidLineReferenceZeroOmissionFlag', ...
                'Ref.zeroNLFOmitted must be empty or a logical scalar.')
        end
    end
    if zeroNLFOmitted && any(referenceNLF == 0)
        error('Cascades:ContradictoryLineReferenceZeroOmission', ...
            ['Ref.zeroNLFOmitted is true, but Ref.nlf already contains zero outcomes. ' ...
             'Correct either the vector or its representation marker.'])
    end
    if isempty(referenceNLF) && ~zeroNLFOmitted
        return
    end

    if numel(referenceNLF) > totalEvents
        error('Cascades:InvalidLineFailureReferenceCount', ...
            'Ref.nlf contains more outcomes than the complete DNS reference.')
    end
    missingEvents = totalEvents-numel(referenceNLF);
    if missingEvents > 0
        if ~zeroNLFOmitted
            error('Cascades:IncompleteLineFailureReference', ...
                ['Ref.nlf is shorter than the complete DNS event sample, but the missing values are unknown. ' ...
                 'Provide the complete vector, or set Ref.zeroNLFOmitted = true only when ' ...
                 'the stored representation is known to have removed every zero-failure outcome.'])
        end
        referenceNLF = [zeros(missingEvents,1); referenceNLF];
    end
end
