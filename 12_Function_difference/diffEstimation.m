function [ disDiff, dnsMetrics ] = diffEstimation( dnsNo, dnsMw, lineTripped, cp )
% DIFFESTIMATION is used to calculate the difference/distance between
% distributions:
% (1) the difference between CCDF of DNS distributions
% (2) the difference between CCDF of Line outage occurrence distributions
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
%                   comparison, including zero-DNS outcomes

%% History of changes/modifications/upgrades
% When              % Who               % What
% 00.00.2017        B. Gjorgiev         Created
% 00.07.2022        B. Gjorgiev         New methods are added: Area under
%                                       the curve difference, Wasserstein distance
% 28.07.2026        B.Gjorgiev          Added full-support DNS metrics and
%                                       mean direction for unsigned methods

    %% Select the DNS output and comparison method
    skipDifference = isfield(cp,'narMDNS') || isfield(cp,'assignSR');
    if cp.dnsResType == 1, loadShedded = dnsNo; else, loadShedded = dnsMw; end
    loadSheddedAll = loadShedded;
    lineTrippedAll = lineTripped;

    % Distribution difference reported by disDiff
    distM = 4;
    % Method 4 (Euclidean distance)
    % Method 5 (Kullback-Leibler divergence) is currently disabled because
    % its estimator does not reliably compare non-overlapping supports.
    % Method 6 (Area under the curve difference)
    % Method 7 (Wasserstein distance)
    % Programmatic callers may override this local selection without adding
    % it to the configuration files.
    if isfield(cp,'distM'),  distM = cp.distM;  end
    
    % CVaR is reported for every CFS result, independently of the EP policy.
    cvarLevel = 0.99;
    if isfield(cp,'cvarLevel'),  cvarLevel = cp.cvarLevel;  end

    % Function difference utilization 
    funUti = 1;
    % 1 Use them as separate entities (Default!)
    % 2 Aggregate them in one value
    
    % Methods
    % methods = {'Distance correlation','PMF difference','Kolmogorov-Smirnoff Test',...
    %    'Euclidean distance','Kullback–Leibler divergence','Area under the curve difference',...
    %    'Wasserstein distance'};
    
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

    % Methods 6 and 7 require complete empirical event samples. The optional
    % metrics retain support metadata without changing method 4. A
    % vulnerability or sample run has no distance objective, so it can
    % still report its simulation mean/CVaR without requiring a reference.
    requiresFullSupport = ~skipDifference && isnumeric(distM) && isreal(distM) && ...
        isscalar(distM) && isfinite(distM) && ismember(distM,[6 7]);
    if nargout > 1 || requiresFullSupport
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
    end

    % Vulnerability and sample runs do not use a distribution difference,
    % but their DNS mean and CVaR remain available in dnsMetrics.
    if skipDifference
        disDiff = repmat(' ',[1,2]);
        return
    end

    if ~isnumeric(distM) || ~isreal(distM) || ~isscalar(distM) || ...
            ~isfinite(distM) || ~ismember(distM,[4 6 7])
        error('Cascades:InvalidDistributionMetric', ...
            'cp.distM must select supported method 4, 6 or 7.')
    end

    % Zero removal is retained for the selected legacy distance. Complete
    % samples above remain unchanged for mean, CVaR and methods 6 and 7.
    [ loadShedded, lineTripped ] = zeroRem( loadShedded, lineTripped, cp );

    %% The difference between DNS distributions
    refDNS  = sort(refDNS);
    refN    = length(refDNS);
    refCCDF = 1-(0:(refN-1))'/refN;
    simDNS  = sort(loadShedded);
    simN    = length(simDNS);
    simCCDF = 1-(0:(simN-1))'/simN;

    comparisonRefDNS = refDNS;
    comparisonSimDNS = simDNS;
    if requiresFullSupport
        % Mean and Wasserstein compare the complete event samples. Unlike
        % the legacy Euclidean calculation, zero-DNS events are part of
        % these distributional quantities.
        comparisonRefDNS = metricsReferenceDNS;
        comparisonSimDNS = loadSheddedAll(:);
    end

    if ~isempty(comparisonRefDNS) % if the reference DNS vector is not empty
        if ~all(simDNS==0) || requiresFullSupport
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
                        signedDiffD = euclidean( refDNS, refCCDF, simDNS, simCCDF );
                        rawDiffD = abs(signedDiffD);
                    case 6
                        % Method 6 (full risk-curve area difference). For
                        % nonnegative DNS this equals the mean-DNS difference.
                        signedDiffD = dnsDirection;
                        rawDiffD = abs(signedDiffD);
                    case 7
                        % Method 7 (Wasserstein distance)
                        rawDiffD = wsdistance( comparisonRefDNS, comparisonSimDNS );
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

    if lineReferenceFromPMF && ~requiresFullSupport
        refPMF = Ref.pdfL;
        % Reconstruct the number of failure
        refNLF = [];
        countsRef = round(refPMF*18000);
        for i = 1 : length(countsRef)
            refNLF = [refNLF; i+zeros(countsRef(i),1)];
        end
    elseif requiresFullSupport && ~hasEmpiricalLineReference
        % A probability-only line reference cannot establish its zero-event
        % support. Leave the optional line comparison empty; the DNS
        % comparison remains valid and is the objective in single-objective
        % expansion and calibration.
        refNLF = [];
        refPMF = [];
    else
        if isfield(Ref,'nlf'),  refNLF = Ref.nlf;  else,  refNLF = [];  end
        if requiresFullSupport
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
    % Create difference/distance estimation components for simulation results
    simNLF = lineTripped;
    if isempty(simNLF)
        simH = [];
        simPMF = [];
    else
        simH = histcounts(simNLF,max(max(simNLF),1))';
        simPMF = simH/sum(simH);
    end
    
    
    if ~isempty(refPMF)     
        if ~all(simNLF==0) || requiresFullSupport
            comparisonSimNLF = simNLF;
            if requiresFullSupport,  comparisonSimNLF = lineTrippedAll(:);  end
            if isempty(comparisonSimNLF)
                diffL = Inf;
            else
                lineMeanReference = mean(refNLF);
                lineMeanSimulation = mean(comparisonSimNLF);
                lineDirection = lineMeanReference-lineMeanSimulation;
                lineDirectionScale = max(abs([lineMeanReference lineMeanSimulation]));
                [cltref, cen_cltref] = histcounts(refNLF,max(max(refNLF),1));
                % Only for method 1 and 2
                clts   = histcounts(simNLF,cen_cltref);
                ccdfLs = clts/sum(clts);
                switch distM
                    case 1
                        % Method 1 (Distance correlation)
                        % Create vectors
                        xl = [cen_cltref', refPMF];
                        yl = [cen_cltref', ccdfLs'];
                        % Calculate the error
                        diffL = distcorr(xl,yl);
                    case 2
                        % Method 2 (PMF difference)
                        % Calculate the error
                        diffL = mean(refPMF'-ccdfLs);
                    case 3
                        % Method 3 (Kolmogorov-Smirnoff Test)
                        [~, ~, diffL] = kstest2( refPMF, simPMF );
                        % The estimate is always positive number. To get a direction, i.e.
                        % "-" for ccdfLref < ccdfL or "+" for ccdfLref > ccdfL we perform
                        % additional checks
                        if euclidean( cltref, refPMF, simH, simPMF ) < 0
                            %Correct the sign
                            diffL = -1 * diffL;
                        end
                    case 4
                        % Method 4 (Euclidean distance)
                        diffL = euclidean( cltref, refPMF, simH, simPMF );
                    case 5
                        % Method 5 (Kullback-Leibler divergence)
                        rawDifference = abs(kullbackLF( refNLF, simNLF ));
                        % lvalid    = plotKullLF( emLref, emL ); %for ploting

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

    %% Calculate the objective function
    if funUti == 1
        disDiff = [diffD; diffL]; % separated objectives
    else
        disDiff = 0.5*diffD + 0.5*diffL; % aggregated objectives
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
