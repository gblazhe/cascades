function [ referenceDNS, support ] = prepareDNSReference(referenceDNS,Ref,requireFullSupport)
% PREPAREDNSREFERENCE establishes the zero-event support of reference DNS.
% A full empirical DNS distribution must include events with zero DNS.
% Current Cascades references retain the complete sample; older positive-
% only references may omit every zero outcome. Ref.numC gives the total
% event count, while Ref.zeroDNSOmitted must explicitly confirm that any
% missing outcomes are zeros. Without that declaration, missing outcomes
% are not inferred.

% Inputs:
% referenceDNS          stored reference DNS outcomes
% Ref                   complete reference structure, optionally with numC
% requireFullSupport    true when ambiguity must stop the calculation
%
% Outputs:
% referenceDNS          full-support reference, with known omitted zeros added
% support               metadata describing the reference support contract

%% History of changes/modifications/upgrades
% When              % Who               % What
% 28.07.2026        B.Gjorgiev          Created

    if nargin < 3,  requireFullSupport = false;  end
    if ~islogical(requireFullSupport) || ~isscalar(requireFullSupport)
        error('Cascades:InvalidDNSReferenceRequirement', ...
            'requireFullSupport must be a logical scalar.')
    end
    if ~isstruct(Ref) || ~isscalar(Ref)
        error('Cascades:InvalidDNSReferenceMetadata', ...
            'Ref must be a scalar structure.')
    end
    if ~isnumeric(referenceDNS) || ~isreal(referenceDNS) || ...
            (~isvector(referenceDNS) && ~isempty(referenceDNS))
        error('Cascades:InvalidDNSDistribution', ...
            'The reference DNS distribution must be a real numeric vector.')
    end

    referenceDNS = referenceDNS(:);
    if any(~isfinite(referenceDNS))
        error('Cascades:InvalidDNSDistribution', ...
            'The reference DNS distribution contains a nonfinite value.')
    end
    scale = max([abs(referenceDNS);1]);
    tolerance = 1e-12*scale;
    if any(referenceDNS < -tolerance)
        error('Cascades:InvalidDNSDistribution', ...
            'The reference DNS distribution contains a negative value.')
    end
    referenceDNS(referenceDNS < 0) = 0;
    zeroDNSOmitted = false;
    if isfield(Ref,'zeroDNSOmitted') && ~isempty(Ref.zeroDNSOmitted)
        zeroDNSOmitted = Ref.zeroDNSOmitted;
        if ~islogical(zeroDNSOmitted) || ~isscalar(zeroDNSOmitted)
            error('Cascades:InvalidDNSReferenceZeroOmissionFlag', ...
                'Ref.zeroDNSOmitted must be empty or a logical scalar.')
        end
    end
    if zeroDNSOmitted && any(referenceDNS == 0)
        error('Cascades:ContradictoryDNSReferenceZeroOmission', ...
            ['Ref.zeroDNSOmitted is true, but the stored DNS vector already contains zero outcomes. ' ...
             'Correct either the vector or its representation marker.'])
    end

    support.known = isempty(referenceDNS) || any(referenceDNS == 0);
    support.zerosAdded = 0;
    support.zeroOmissionDeclared = zeroDNSOmitted;
    support.totalEvents = numel(referenceDNS);
    support.status = "observed sample";

    if isfield(Ref,'numC') && ~isempty(Ref.numC)
        totalEvents = Ref.numC;
        if ~isnumeric(totalEvents) || ~isreal(totalEvents) || ~isscalar(totalEvents) || ...
                ~isfinite(totalEvents) || totalEvents < numel(referenceDNS) || ...
                totalEvents ~= fix(totalEvents)
            error('Cascades:InvalidDNSReferenceEventCount', ...
                'Ref.numC must be an integer no smaller than the stored DNS sample.')
        end

        missingEvents = totalEvents-numel(referenceDNS);
        if missingEvents > 0
            if zeroDNSOmitted
                referenceDNS = [zeros(missingEvents,1); referenceDNS];
                support.zerosAdded = missingEvents;
                support.known = true;
                support.status = "declared omitted zeros reconstructed from Ref.numC";
            else
                % Reporting may retain the observed sample, but it must not
                % treat unknown missing outcomes as zeros.
                support.known = false;
                support.status = "stored sample is shorter than Ref.numC";
            end
        else
            support.known = true;
            support.status = "sample count verified by Ref.numC";
        end
        support.totalEvents = totalEvents;
    elseif zeroDNSOmitted
        support.known = false;
        support.status = "zero omission declared without total event count";
    elseif ~isempty(referenceDNS) && all(referenceDNS > 0)
        support.known = false;
        support.status = "all-positive reference without total event count";
    elseif hasLongerEmpiricalReference(Ref,numel(referenceDNS))
        % A shorter zero-containing field can be a legacy placeholder, as
        % in references where only the MW vector stores every event.
        support.known = false;
        support.status = "selected DNS sample is shorter than another reference vector";
    end

    if requireFullSupport && ~support.known
        if support.status == "stored sample is shorter than Ref.numC"
            error('Cascades:IncompleteDNSReference', ...
                ['Ref.numC exceeds the stored DNS sample length, but the missing values are unknown. ' ...
                 'Provide the complete event vector, or set Ref.zeroDNSOmitted = true only when ' ...
                 'the stored representation is known to have removed every zero-DNS outcome.'])
        end
        error('Cascades:AmbiguousDNSReferenceSupport', ...
            ['The selected comparison requires the complete reference event distribution. ' ...
            'Provide all DNS outcomes, including zeros, and set Ref.numC to the vector length. ' ...
            'Alternatively, if only zero-DNS outcomes were removed, provide the original total ' ...
            'event count in Ref.numC and set Ref.zeroDNSOmitted = true; the missing zeros will ' ...
            'be reconstructed. If the original count is unknown, this full-distribution comparison ' ...
            'cannot be established from the positive-only data.'])
    end
end


% Use only larger empirical vectors as evidence. A shorter companion field
% may itself be an older representation that omitted zero outcomes.
function longerReferenceExists = hasLongerEmpiricalReference(Ref,nSelected)

    longerReferenceExists = false;
    names = {'dnsNo','dnsMw','nlf'};
    for i = 1:numel(names)
        if isfield(Ref,names{i})
            values = Ref.(names{i});
            if isnumeric(values) && isreal(values) && ...
                    (isvector(values) || isempty(values)) && numel(values) > nSelected
                longerReferenceExists = true;
                return
            end
        end
    end
end
