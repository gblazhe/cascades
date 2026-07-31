function printEPRiskStatus(res,showDistance)
% PRINTEPRISKSTATUS displays the expansion risk target and stopping reason.
% Mean-CVaR results additionally report the reference and simulated values.

% Inputs:
% res           expansion-planning results
% showDistance  display the selected signed distance when no result table follows

%% History of changes/modifications/upgrades
% When              % Who               % What
% 30.07.2026        B.Gjorgiev          Created (assisted by Codex, Sol 5.6)

    policy = "";
    targetMet = [];
    stopReason = "";
    if nargin < 2, showDistance = true; end
    if isfield(res,'epStatus') && isstruct(res.epStatus) && isscalar(res.epStatus)
        if isfield(res.epStatus,'policy'), policy = string(res.epStatus.policy); end
        if isfield(res.epStatus,'targetMet'), targetMet = res.epStatus.targetMet; end
        if isfield(res.epStatus,'stopReason'), stopReason = string(res.epStatus.stopReason); end
    elseif isfield(res,'epRisk') && isstruct(res.epRisk) && isscalar(res.epRisk)
        if isfield(res.epRisk,'policy'), policy = string(res.epRisk.policy); end
        if isfield(res.epRisk,'targetMet'), targetMet = res.epRisk.targetMet; end
        if isfield(res.epRisk,'stopReason'), stopReason = string(res.epRisk.stopReason); end
    end

    hasDistance = isfield(res,'disDiff') && isnumeric(res.disDiff) && ...
        ~isempty(res.disDiff) && ~isnan(res.disDiff(1));
    if isempty(targetMet) && hasDistance
        policy = "distance";
        targetMet = res.disDiff(1) >= 0;
    end

    if policy == "mean-cvar" && isfield(res,'epRisk') && ...
            all(isfield(res.epRisk,{'mean','cvar'}))
        units = "";
        if isfield(res.epRisk,'units'), units = " ("+string(res.epRisk.units)+")"; end
        cvarLevel = 0.99;
        if isfield(res.epRisk,'cvarLevel'), cvarLevel = res.epRisk.cvarLevel; end
        showTargets = all(isfield(res.epRisk,{'meanTarget','cvarTarget','meanTolerance','cvarTolerance'})) && ...
            (res.epRisk.meanTolerance > 0 || res.epRisk.cvarTolerance > 0);
        if showTargets
            fprintf('Mean DNS%s: reference = %.6g, target = %.6g, simulation = %.6g.\n', ...
                char(units),res.epRisk.mean.reference,res.epRisk.meanTarget,res.epRisk.mean.simulation)
            fprintf('CVaR%.4g%s: reference = %.6g, target = %.6g, simulation = %.6g.\n', ...
                100*cvarLevel,char(units),res.epRisk.cvar.reference, ...
                res.epRisk.cvarTarget,res.epRisk.cvar.simulation)
        else
            fprintf('Mean DNS%s: reference = %.6g, simulation = %.6g.\n', ...
                char(units),res.epRisk.mean.reference,res.epRisk.mean.simulation)
            fprintf('CVaR%.4g%s: reference = %.6g, simulation = %.6g.\n', ...
                100*cvarLevel,char(units),res.epRisk.cvar.reference,res.epRisk.cvar.simulation)
        end
    end
    if hasDistance && showDistance
        fprintf('The selected signed distribution difference is %.6g.\n',res.disDiff(1))
    end

    if isempty(targetMet)
        disp('The expansion risk-target status is unavailable.')
    elseif targetMet
        disp('The expansion risk target is met.')
    else
        disp('The expansion risk target remains unmet.')
    end
    if strlength(stopReason) > 0
        disp(['Expansion stopped because ',char(stopReason),'.'])
    end
end
