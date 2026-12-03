function [comparison,figureHandles] = plotWECCEulerRiskCurves(caseFolders,outputFolder)
% PLOTWECCEULERRISKCURVES compares saved Euler calibrations.
%
% Inputs: caseFolders is a cell array of full paths, each containing one MAT
%         file with cascadesResults.cfsResults and cascadesResults.meResults.
%         With no inputs, use the selected original Case 4 in Results/WECC/Selected.
%         Each case's configStandAlone.m supplies its tripping-method label.
%         referenceFile supplies the historical Ref omitted from those files.
%         outputFolder defaults to Results/WECC/Selected/RiskCurves.
% Outputs: comparison is a table; figureHandles contains one figure per case.
%          PNG/FIG figures and a CSV table are also saved in outputFolder.
%
% Call without arguments for the selected case. No simulation,
% configuration execution or MATPOWER setup is needed. All curves use positive blackout events only,
% matching the historical reference and the saved calibration objectives.
% Both linear and log objectives are displayed on log-log axes, in the
% original DNS units. A log objective does not transform the plotted data.

%% History of changes/modifications/upgrades
% When              % Who               % What
% 01.12.2026        B.Gjorgiev          Compared saved Euler calibrations (assisted by Codex, Astra 6.0)
% 02.12.2026        B.Gjorgiev          Accepted selected result folders for further comparisons (assisted by Codex, Astra 6.0)
% 02.12.2026        B.Gjorgiev          Compared Euclidean and Wasserstein objectives on common bases (assisted by Codex, Astra 6.0)

%% Select the saved results and reference
projectRoot = fileparts(fileparts(fileparts(mfilename('fullpath'))));
resultsFolder = fullfile(projectRoot,'Results','WECC');
referenceFile = fullfile(projectRoot,'10_Power_system','WECC','refDL_Data.mat');
originalPath = path;
restorePath = onCleanup(@() path(originalPath));
addpath(fullfile(projectRoot,'12_Function_difference','Diff_methods'))
if nargin < 1 || isempty(caseFolders)
    caseFolders = {fullfile(resultsFolder,'Selected')};
end
if nargin < 2 || isempty(outputFolder)
    outputFolder = fullfile(resultsFolder,'Selected','RiskCurves');
end
saveFigures = true;

referenceData = load(referenceFile,'Ref');
reference = referenceData.Ref;
if saveFigures && ~isfolder(outputFolder)
    mkdir(outputFolder)
end
figureHandles = gobjects(numel(caseFolders),1);
comparisonRows = cell(numel(caseFolders),1);

%% Read each run, check the reference and plot its three risk curves
for caseNumber = 1:numel(caseFolders)
    caseFolder = caseFolders{caseNumber};
    [~,caseName] = fileparts(caseFolder);
    % Read the label without executing configuration code or changing paths.
    configText = fileread(fullfile(caseFolder,'configStandAlone.m'));
    methodToken = regexp(configText, ...
        '(?m)^\s*cp\.branFailMethod\s*=\s*([12])\s*;','tokens','once');
    assert(~isempty(methodToken),'Missing tripping method in %s config.',caseName)
    branchMethod = str2double(methodToken{1});
    resultFiles = dir(fullfile(caseFolder,'*.mat'));
    assert(isscalar(resultFiles), ...
        'Expected exactly one result MAT file in %s.',caseName)
    resultFile = fullfile(resultFiles(1).folder,resultFiles(1).name);
    saved = load(resultFile,'cascadesResults');
    uncalibrated = saved.cascadesResults.cfsResults;
    calibrated = saved.cascadesResults.meResults;
    metrics = calibrated.dnsMetrics;
    distanceMethod = metrics.distance.method;
    assert(ismember(distanceMethod,[4 7]) && ...
        uncalibrated.dnsMetrics.distance.method == distanceMethod, ...
        'Expected matching Euclidean or Wasserstein objectives in %s.',caseName)
    assert(metrics.distance.blackoutOnly && ...
        uncalibrated.dnsMetrics.distance.blackoutOnly, ...
        'This script expects historical blackout-only comparisons.')
    assert(strcmp(uncalibrated.dnsMode,calibrated.dnsMode) && ...
        strcmp(calibrated.dnsMode,'total'), ...
        'The historical reference requires total DNS.')
    assert(strcmp(uncalibrated.dnsMetrics.units,metrics.units) && ...
        uncalibrated.dnsMetrics.distance.logDNS == metrics.distance.logDNS, ...
        'Baseline and calibrated objective settings differ in %s.',caseName)

    if strcmp(metrics.units,'MW')
        dnsField = 'dnsMw';
        unitLabel = 'MW';
        xLabel = 'Demand not supplied [MW]';
    else
        assert(strcmp(metrics.units,'fraction of demand'),'Unknown DNS units.')
        dnsField = 'dnsNo';
        unitLabel = 'Normalized';
        xLabel = 'Demand not supplied / demand [fraction]';
    end
    referenceDNS = positiveDNS(reference.(dnsField));
    baselineDNS = positiveDNS(uncalibrated.(dnsField));
    calibratedDNS = positiveDNS(calibrated.(dnsField));
    useLog = logical(metrics.distance.logDNS);
    objectiveLabel = 'Linear Wasserstein';
    scoreUnits = metrics.units;
    if useLog
        objectiveLabel = 'Log10 Wasserstein';
        scoreUnits = 'decades';
    end
    if distanceMethod == 4
        objectiveLabel = 'Linear Euclidean';
        if useLog
            objectiveLabel = 'Log10 Euclidean';
        end
        scoreUnits = 'dimensionless';
        baselineScore = empiricalEuclidean(referenceDNS,baselineDNS,useLog);
        calibratedScore = empiricalEuclidean(referenceDNS,calibratedDNS,useLog);
    else
        baselineScore = empiricalW1(referenceDNS,baselineDNS,useLog);
        calibratedScore = empiricalW1(referenceDNS,calibratedDNS,useLog);
    end
    % Detect a wrong reference instead of silently drawing unrelated data.
    assert(abs(baselineScore-uncalibrated.dnsMetrics.distance.raw) <= ...
        1e-9*max(1,baselineScore), 'Baseline reference mismatch in %s.',caseName)
    assert(abs(calibratedScore-metrics.distance.raw) <= ...
        1e-9*max(1,calibratedScore), 'Calibrated reference mismatch in %s.',caseName)

    methodLabel = sprintf('Tripping method %d',branchMethod);
    figureHandles(caseNumber) = figure('Name',caseName,'NumberTitle','off', ...
        'Color','w','Position',[100 100 900 650]);
    ax = axes('Parent',figureHandles(caseNumber));
    hold(ax,'on')
    plotBlackoutCurve(ax,referenceDNS,'k-','Reference');
    plotBlackoutCurve(ax,baselineDNS,'--','Uncalibrated',[0.00 0.45 0.74]);
    plotBlackoutCurve(ax,calibratedDNS,'-','Calibrated',[0.85 0.33 0.10]);
    set(ax,'XScale','log','YScale','log','FontSize',12)
    grid(ax,'on')
    box(ax,'on')
    xlabel(ax,xLabel)
    ylabel(ax,'Exceedance probability (blackout events only)')
    title(ax,{sprintf('%s | %s | %s',caseName,unitLabel,objectiveLabel), ...
        sprintf('%s | Score: %.5g to %.5g %s',methodLabel,baselineScore,calibratedScore,scoreUnits)}, ...
        'Interpreter','none')
    legend(ax,'Location','southwest')
    allDNS = [referenceDNS; baselineDNS; calibratedDNS];
    xlim(ax,[min(allDNS)/1.2 max(allDNS)*1.2])
    ylim(ax,[0.8/max([numel(referenceDNS),numel(baselineDNS),numel(calibratedDNS)]) 1])

    %% Collect comparable scores and fitted thresholds
    best = calibrated.bestSolution(:)';
    assert(numel(best) == 5,'Expected five voltage-level multipliers.')
    row = table(string(caseName),branchMethod,string(unitLabel),useLog, ...
        baselineScore,calibratedScore,100*(1-calibratedScore/baselineScore), ...
        numel(uncalibrated.dnsMw),numel(baselineDNS),numel(calibratedDNS), ...
        uncalibrated.dnsCutoffMW,calibrated.dnsCutoffMW, ...
        best(1),best(2),best(3),best(4),best(5), ...
        'VariableNames',{'Case','TrippingMethod','DNSUnits','LogObjective', ...
        'BaselineW1','CalibratedW1','ImprovementPct','Events', ...
        'BaselineBlackouts','CalibratedBlackouts','BaselineCutoffMW','CalibratedCutoffMW', ...
        'Btr115','Btr230','Btr287','Btr345','Btr500'});
    % Rescore every saved calibrated outcome on common comparison bases.
    % These remain in-sample scores, not independent validation results.
    row.MW_W1 = empiricalW1(positiveDNS(reference.dnsMw),positiveDNS(calibrated.dnsMw),false);
    row.MW_LogW1 = empiricalW1(positiveDNS(reference.dnsMw),positiveDNS(calibrated.dnsMw),true);
    row.Normalized_W1 = empiricalW1(positiveDNS(reference.dnsNo),positiveDNS(calibrated.dnsNo),false);
    row.Normalized_LogW1 = empiricalW1(positiveDNS(reference.dnsNo),positiveDNS(calibrated.dnsNo),true);
    row.W1Units = string(scoreUnits);
    row.DistanceMethod = distanceMethod;
    row.BaselineScore = baselineScore;
    row.CalibratedScore = calibratedScore;
    row.Objective = string(objectiveLabel);
    row.ObjectiveUnits = string(scoreUnits);
    if distanceMethod == 4
        % Preserve the earlier W1 columns without mislabelling Euclidean scores.
        row.BaselineW1 = NaN;
        row.CalibratedW1 = NaN;
        row.W1Units = "";
    end
    row.MW_Euclidean = empiricalEuclidean(positiveDNS(reference.dnsMw),positiveDNS(calibrated.dnsMw),false);
    row.MW_LogEuclidean = empiricalEuclidean(positiveDNS(reference.dnsMw),positiveDNS(calibrated.dnsMw),true);
    comparisonRows{caseNumber} = row;

    if saveFigures
        exportgraphics(figureHandles(caseNumber),fullfile(outputFolder,[caseName '_risk_curves.png']), ...
            'Resolution',180)
        savefig(figureHandles(caseNumber),fullfile(outputFolder,[caseName '_risk_curves.fig']))
    end
end

%% Display and optionally save the comparison
comparison = vertcat(comparisonRows{:});
disp(comparison)
fprintf('W1 units: MW or fraction of demand for linear objectives; decades for log10 objectives.\n')
fprintf('Euclidean scores are dimensionless norms over the configured interpolation grid.\n')
fprintf('All scores describe the saved calibration samples; they are not held-out validation.\n')
if saveFigures
    writetable(comparison,fullfile(outputFolder,'comparison.csv'))
    fprintf('Figures and comparison saved in %s\n',outputFolder)
end
end

%% Local calculation and plotting functions
function dns = positiveDNS(dns)
    dns = double(dns(:));
    assert(all(isfinite(dns) & dns >= 0),'DNS must be finite and nonnegative.')
    dns = sort(dns(dns > 0));
    assert(~isempty(dns),'A blackout curve requires positive DNS outcomes.')
end

function plotBlackoutCurve(ax,dns,lineStyle,label,color)
    % At each distinct size, count every blackout at least that large.
    [sizes,firstIndex] = unique(dns,'first');
    probability = (numel(dns)-firstIndex+1)/numel(dns);
    curve = loglog(ax,sizes,probability,lineStyle,'LineWidth',1.6,'DisplayName',label);
    if nargin == 5
        curve.Color = color;
    end
end

function distance = empiricalW1(reference,simulation,useLog)
    if useLog
        reference = log10(reference);
        simulation = log10(simulation);
    end
    % Exact integral of the absolute difference between empirical CDFs.
    [support,~,group] = unique([reference; simulation]);
    nReference = numel(reference);
    referenceMass = accumarray(group(1:nReference),1,[numel(support),1])/nReference;
    simulationMass = accumarray(group(nReference+1:end),1,[numel(support),1])/numel(simulation);
    cdfDifference = cumsum(referenceMass-simulationMass);
    distance = sum(abs(cdfDifference(1:end-1)).*diff(support));
end

function distance = empiricalEuclidean(reference,simulation,useLog)
    referenceProbability = 1-(0:numel(reference)-1)'/numel(reference);
    simulationProbability = 1-(0:numel(simulation)-1)'/numel(simulation);
    distance = abs(euclidean(reference,referenceProbability, ...
        simulation,simulationProbability,useLog));
end
