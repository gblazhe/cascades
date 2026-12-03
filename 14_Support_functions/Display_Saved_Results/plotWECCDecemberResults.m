function comparison = plotWECCDecemberResults()
% PLOTWECCDECEMBERRESULTS plots the eight additional Euler fits against historical DNS.
%
% Inputs: Saved calibrations in Results/WECC/Additional_20261202,
%         original Case 4 in Results/WECC/Selected, and WECC refDL_Data.mat.
% Outputs: Individual PNG/FIG risk curves, an eight-panel view, an overlay,
%          and comparison.csv in Additional_20261202/RiskCurves.
%          The selected case's individual outputs stay in Selected/RiskCurves.
%
% Only saved results are read. No simulations or configurations are run.
% The plots support selection of a calibration figure for a paper. Scores
% describe each run's own sample, not independent predictive validation.

%% History of changes/modifications/upgrades
% When              % Who               % What
% 02.12.2026        B.Gjorgiev          Compared saved December fits for paper-figure selection (assisted by Codex, Astra 6.0)

%% Read the saved results and calculate common descriptive scores
projectRoot = fileparts(fileparts(fileparts(mfilename('fullpath'))));
resultsRoot = fullfile(projectRoot,'Results','WECC');
studyFolder = fullfile(resultsRoot,'Additional_20261202');
outputFolder = fullfile(studyFolder,'RiskCurves');
names = {'Case4_v4_mut1_8784h','CaseEuc_v1_lin_train', ...
    'CaseEuc_v2_log_train','CaseEuc_v3_lin','CaseEuc_v4_log','CaseEuc_v5_lin_8784h', ...
    'Case4_v2_8784h','CaseEuc_v6_log_8784h'};
samples = ["Full year, 8784 x 4";"Regenerated 90 x 200";"Preserved 90 x 200"; ...
    "Regenerated 90 x 200";"Regenerated 90 x 200";"Full year, 8784 x 4"; ...
    "Full year, 8784 x 4";"Full year, 8784 x 4";"Original Case 4 sample"];
folders = cellfun(@(name) fullfile(studyFolder,name),names,'UniformOutput',false);
[allScores,individualFigures] = plotWECCEulerRiskCurves(folders,outputFolder);
folders{9} = fullfile(resultsRoot,'Selected');
[selectedScore,selectedFigure] = plotWECCEulerRiskCurves(folders(9), ...
    fullfile(resultsRoot,'Selected','RiskCurves'));
allScores = [allScores;selectedScore];
individualFigures = [individualFigures;selectedFigure];
comparison = allScores(:,{'Case','Objective','Events','CalibratedBlackouts', ...
    'MW_W1','MW_LogW1','MW_Euclidean','MW_LogEuclidean', ...
    'Btr115','Btr230','Btr287','Btr345','Btr500'});
comparison.Sample = samples;
comparison.BlackoutMedianMW = zeros(9,1);
comparison.BlackoutsAtLeast1000Pct = zeros(9,1);
for k = 1:9
    files = dir(fullfile(folders{k},'*.mat'));
    saved = load(fullfile(files.folder,files.name),'cascadesResults');
    dns = saved.cascadesResults.meResults.dnsMw;
    dns = dns(dns > 0);
    comparison.BlackoutMedianMW(k) = median(dns);
    comparison.BlackoutsAtLeast1000Pct(k) = 100*mean(dns >= 1000);
end

%% Show all eight additional calibrated curves on identical axes
panels = figure('Name','All eight additional calibrated risk curves','NumberTitle','off', ...
    'Color','w','Position',[40 60 1800 1000]);
layout = tiledlayout(panels,2,4,'TileSpacing','compact','Padding','compact');
for k = 1:8
    ax = nexttile(layout);
    reference = findobj(individualFigures(k),'Type','line','DisplayName','Reference');
    fitted = findobj(individualFigures(k),'Type','line','DisplayName','Calibrated');
    copyobj(reference,ax);
    copyobj(fitted,ax);
    formatAxes(ax,11)
    title(ax,{names{k},char(samples(k))},'Interpreter','none','FontSize',12)
    legend(ax,{'Reference','Calibrated'},'Location','southwest')
end
title(layout,'Eight additional results against the historical reference','FontSize',16)
savePlot(panels,outputFolder,'all_new_reference_panels');

%% Overlay the distinct fitted curves, labelling the coincident pair
combined = figure('Name','All saved fits against the reference','NumberTitle','off', ...
    'Color','w','Position',[100 100 1050 750]);
ax = axes('Parent',combined);
reference = findobj(individualFigures(1),'Type','line','DisplayName','Reference');
copyobj(reference,ax);
indices = [9 1 2 3 5 6 7 8];
labels = {'Selected (original Case 4)','Case4_v4_mut1_8784h', ...
    'CaseEuc_v1_lin_train = CaseEuc_v3_lin','CaseEuc_v2_log_train', ...
    'CaseEuc_v4_log','CaseEuc_v5_lin_8784h','Case4_v2_8784h','CaseEuc_v6_log_8784h'};
colors = [0 0.45 0.74; 0.49 0.18 0.56; 0.47 0.67 0.19; ...
    0.30 0.75 0.93; 0.85 0.33 0.10; 0.72 0.52 0.05; ...
    0.64 0.08 0.18; 0.20 0.60 0.45];
styles = {'--','-','-','-.','-',':','-.',':'};
for j = 1:numel(indices)
    fitted = findobj(individualFigures(indices(j)),'Type','line','DisplayName','Calibrated');
    line = copyobj(fitted,ax);
    set(line,'DisplayName',labels{j},'Color',colors(j,:), ...
        'LineStyle',styles{j},'LineWidth',1.8)
end
formatAxes(ax,12)
title(ax,{'All new fits and original Case 4', ...
    'Saved calibration samples; v1 linear and v3 linear coincide'})
legend(ax,'Location','southwest','Interpreter','none','FontSize',10)
savePlot(combined,outputFolder,'all_fits_reference_overlay');
writetable(comparison,fullfile(outputFolder,'comparison.csv'))
disp(comparison(:,{'Case','MW_W1','MW_LogW1','BlackoutMedianMW'}))
fprintf('All figures use positive blackout events only. Different samples are labelled in the table.\n');
end

function formatAxes(ax,fontSize)
    set(ax,'XScale','log','YScale','log','FontSize',fontSize)
    grid(ax,'on');box(ax,'on');xlim(ax,[1 40000]);ylim(ax,[0.001 1]);
    xlabel(ax,'Demand not supplied [MW]');
    ylabel(ax,'Exceedance probability (blackout events only)');
end

function savePlot(fig,folder,name)
    exportgraphics(fig,fullfile(folder,[name '.png']),'Resolution',180)
    savefig(fig,fullfile(folder,[name '.fig']))
end
