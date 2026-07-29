function settings = epRiskSettings(cp)
% EPRISKSETTINGS reads and validates the risk settings shared by both
% expansion-planning methods. If cp.epRiskPolicy is absent, Cascades keeps
% the existing distance-based behavior.

% Inputs:
% cp            control parameters
%
% Outputs:
% settings      validated expansion-risk settings

%% History of changes/modifications/upgrades
% When              % Who               % What
% 29.07.2026        B.Gjorgiev          Created

    settings.policy = 'distance';
    settings.cvarLevel = 0.99;
    settings.meanTolerance = 0;
    settings.cvarTolerance = 0;
    settings.minTailSamples = 20;
    settings.meanImprovementTolerance = 0;
    settings.cvarGuardTolerance = 0;

    if isfield(cp,'epRiskPolicy'),  settings.policy = cp.epRiskPolicy;  end
    validPolicies = {'distance','mean-cvar'};
    if ~(ischar(settings.policy) || (isstring(settings.policy) && isscalar(settings.policy))) || ...
            ~any(strcmp(settings.policy,validPolicies))
        error('Cascades:InvalidEPRiskPolicy', ...
            'cp.epRiskPolicy must be ''distance'' or ''mean-cvar''.')
    end
    settings.policy = char(settings.policy);

    % Distance-based expansion does not use the mean-CVaR policy settings.
    % Returning here keeps that established path independent of them.
    if strcmp(settings.policy,'distance'),  return;  end

    if isfield(cp,'cvarLevel'),  settings.cvarLevel = cp.cvarLevel;  end
    if isfield(cp,'epRisk')
        if ~isstruct(cp.epRisk) || ~isscalar(cp.epRisk)
            error('Cascades:InvalidEPRiskSettings','cp.epRisk must be a scalar structure.')
        end
        names = {'meanTolerance','cvarTolerance','minTailSamples'};
        validateFields(cp.epRisk,names,'cp.epRisk')
        for i = 1:numel(names)
            if isfield(cp.epRisk,names{i}),  settings.(names{i}) = cp.epRisk.(names{i});  end
        end
    end

    if isfield(cp,'listEP')
        if ~isstruct(cp.listEP) || ~isscalar(cp.listEP)
            error('Cascades:InvalidListEPRiskSettings','cp.listEP must be a scalar structure.')
        end
        names = {'meanImprovementTolerance','cvarGuardTolerance'};
        validateFields(cp.listEP,names,'cp.listEP')
        for i = 1:numel(names)
            if isfield(cp.listEP,names{i}),  settings.(names{i}) = cp.listEP.(names{i});  end
        end
    end

    if ~isnumeric(settings.cvarLevel) || ~isreal(settings.cvarLevel) || ...
            ~isscalar(settings.cvarLevel) || ~isfinite(settings.cvarLevel) || ...
            settings.cvarLevel <= 0 || settings.cvarLevel >= 1
        error('Cascades:InvalidCVaRLevel', ...
            'cp.cvarLevel must be a finite scalar strictly between 0 and 1.')
    end

    validateTolerance(settings.meanTolerance,'cp.epRisk.meanTolerance')
    validateTolerance(settings.cvarTolerance,'cp.epRisk.cvarTolerance')
    validateTolerance(settings.meanImprovementTolerance,'cp.listEP.meanImprovementTolerance')
    validateTolerance(settings.cvarGuardTolerance,'cp.listEP.cvarGuardTolerance')
    if ~isnumeric(settings.minTailSamples) || ~isreal(settings.minTailSamples) || ...
            ~isscalar(settings.minTailSamples) || ~isfinite(settings.minTailSamples) || ...
            settings.minTailSamples < 1 || settings.minTailSamples ~= fix(settings.minTailSamples)
        error('Cascades:InvalidMinimumTailSamples', ...
            'cp.epRisk.minTailSamples must be a positive integer scalar.')
    end
end


% Reject misspelled settings instead of silently using a default.
function validateFields(values,validNames,structureName)

    unknownFields = setdiff(fieldnames(values),validNames);
    if ~isempty(unknownFields)
        error('Cascades:UnknownEPRiskSetting', ...
            'Unknown %s setting: %s.',structureName,unknownFields{1})
    end
end


function validateTolerance(value,name)

    if ~isnumeric(value) || ~isreal(value) || ~isscalar(value) || ...
            ~isfinite(value) || value < 0
        error('Cascades:InvalidEPRiskTolerance', ...
            '%s must be a finite nonnegative scalar.',name)
    end
end
