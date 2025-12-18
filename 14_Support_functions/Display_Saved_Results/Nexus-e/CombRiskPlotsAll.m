% This script is used to combine 8 figures with risk plots in a single
% figure with four subplots

% Inputs:
% .fig              matlab figures

% Outputs
% .fig and .png     matlab figure with subplots

%% History of changes/modifications/upgrades
% When              % Who               % What
% 18.07.2020        B. Gjorgiev         Created

%% Initialize
close all
clear 

%% Filename
filename = 'S1_RiskPlot';

%% Font size and wight
axc = 1;
% 0 for no common axis
% 1 for common axis

% Display title
tit = 1;

% Fontsize, x-y axes
fsa = 9;

% Font weight, x-y axes
fwa = 'normal';

% Fontsize, x-y label
fsl = 9;

% Font weight, x-y label
fwl = 'normal';

% Fontsize, title
fst = 9;

% Font weight, title
fwt = 'normal';

% Font size, legend
fsle = 7;

% Font weight, title
fwle = 'normal';

% Marker size
markSizeRef = 3; 
markSizeSim = 3;

% Line and marker colors
lColorRef = 'k'; % the color of the simulated risk curve
lColorSim1 = [0.4660, 0.6740, 0.1880]; % the marker color for the simulated risk curve
lColorSim2 = 'r';

% Axes titles
XX = 'DNS (MW)';
YY = 'Exceedance probability (/)';

% Legend 
legR   = '2015 Reference risk curve';
leg201 = '2020 Risk curve - Expansion';
leg202 = '2020 Risk curve - No expansion';
leg301 = '2030 Risk curve - Expnasion';
leg302 = '2030 Risk curve - No expnasion';
leg401 = '2040 Risk curve - Expansion';
leg402 = '2040 Risk curve - No expansion';
leg501 = '2050 Risk curve - Expansion';
leg502 = '2050 Risk curve - No expansion';

dtstr = datestr(now,'dd-mmm-yyyy_HH-MM');

%% Load saved figures
a1 = hgload('WiE_2020.fig'); a11 = gca;
b1 = hgload('WiE_2030.fig'); b11 = gca;
c1 = hgload('WiE_2040.fig'); c11 = gca;
d1 = hgload('WiE_2050.fig'); d11 = gca;

a2 = hgload('NoE_2020.fig'); a22 = gca;
b2 = hgload('NoE_2030.fig'); b22 = gca;
c2 = hgload('NoE_2040.fig'); c22 = gca;
d2 = hgload('NoE_2050.fig'); d22 = gca;

%% Prepare subplots
figg = figure('DefaultAxesFontSize',fsa, 'DefaultAxesFontWeight', fwa);
tiledlayout(2,2,'TileSpacing','Compact','Padding','Compact');

% Subplot 1
h(1)=nexttile; grid on
if tit==1, title('2020', 'FontSize', fst, 'FontWeight', fwt); end
if ~axc, xlabel(XX, 'FontSize', fsl, 'FontWeight', fwl); end
ylabel(YY, 'FontSize', fsl, 'FontWeight', fwl)
    
% Subplot 2
h(2)=nexttile; grid on
if tit==1, title('2030', 'FontSize', fst, 'FontWeight', fwt); end
if ~axc, xlabel(XX, 'FontSize', fsl, 'FontWeight', fwl); end
if ~axc, ylabel(YY, 'FontSize', fsl, 'FontWeight', fwl); end

% Subplot 3
h(3)=nexttile; grid on
if tit==1, title('2040', 'FontSize', fst, 'FontWeight', fwt); end
xlabel(XX, 'FontSize', fsl, 'FontWeight', fwl)
ylabel(YY, 'FontSize', fsl, 'FontWeight', fwl)

% Subplot 4
h(4)=nexttile; grid on
if tit==1, title('2050', 'FontSize', fst, 'FontWeight', fwt); end
xlabel(XX, 'FontSize', fsl, 'FontWeight', fwl)
if ~axc, ylabel(YY, 'FontSize', fsl, 'FontWeight', fwl); end


%% Paste figures on the subplots
%% Subplot 1
fig11 = get(a11,'children');
fig12 = get(a22,'children');
% Curve 1
set(fig11(1),'Color',lColorSim1,'MarkerSize',markSizeSim,'MarkerEdgeColor','none','MarkerFaceColor',lColorSim1)
copyobj(fig11(1),h(1));
% Curve 2
set(fig12(1),'Color',lColorSim2,'MarkerSize',markSizeSim,'MarkerEdgeColor','none','MarkerFaceColor',lColorSim2)
copyobj(fig12(1),h(1));
% Curve 3
set(fig11(2),'Color',lColorRef,'MarkerSize',markSizeRef,'MarkerEdgeColor','none','MarkerFaceColor',lColorRef)    
copyobj(fig11(2),h(1));
hold on
legend(h(1),leg201,leg202,legR,'Location','SouthWest','FontSize',fsle, 'FontWeight',fwle)

    
%% Subplot 2
fig21 = get(b11,'children');
fig22 = get(b22,'children');
% Curve 1
set(fig21(1),'Color',lColorSim1,'MarkerSize',markSizeSim,'MarkerEdgeColor','none','MarkerFaceColor',lColorSim1)
copyobj(fig21(1),h(2));
% Curve 2
set(fig22(1),'Color',lColorSim2,'MarkerSize',markSizeSim,'MarkerEdgeColor','none','MarkerFaceColor',lColorSim2)
copyobj(fig22(1),h(2));
% Curve 3
set(fig21(2),'Color',lColorRef,'MarkerSize',markSizeRef,'MarkerEdgeColor','none','MarkerFaceColor',lColorRef)    
copyobj(fig21(2),h(2));
hold on
legend(h(2),leg301,leg302,legR,'Location','SouthWest','FontSize',fsle, 'FontWeight',fwle)


%% Subplot 3
fig31 = get(c11,'children');
fig32 = get(c22,'children');
% Curve 1
set(fig31(1),'Color',lColorSim1,'MarkerSize',markSizeSim,'MarkerEdgeColor','none','MarkerFaceColor',lColorSim1)
copyobj(fig31(1),h(3));
% Curve 2
set(fig32(1),'Color',lColorSim2,'MarkerSize',markSizeSim,'MarkerEdgeColor','none','MarkerFaceColor',lColorSim2)
copyobj(fig32(1),h(3));
% Curve 3
set(fig31(2),'Color',lColorRef,'MarkerSize',markSizeRef,'MarkerEdgeColor','none','MarkerFaceColor',lColorRef)    
copyobj(fig31(2),h(3));
hold on
legend(h(3),leg401,leg402,legR,'Location','SouthWest','FontSize',fsle, 'FontWeight',fwle)


%% Subplot 4
fig41 = get(d11,'children');
fig42 = get(d22,'children');
% Curve 1
set(fig41(1),'Color',lColorSim1,'MarkerSize',markSizeSim,'MarkerEdgeColor','none','MarkerFaceColor',lColorSim1)
copyobj(fig41(1),h(4));
% Curve 2
set(fig42(1),'Color',lColorSim2,'MarkerSize',markSizeSim,'MarkerEdgeColor','none','MarkerFaceColor',lColorSim2)
copyobj(fig42(1),h(4));
% Curve 2
set(fig41(2),'Color',lColorRef,'MarkerSize',markSizeRef,'MarkerEdgeColor','none','MarkerFaceColor',lColorRef)    
copyobj(fig41(2),h(4));
hold on
legend(h(4),leg501,leg502,legR,'Location','SouthWest','FontSize',fsle, 'FontWeight',fwle)


%% Set figure properties
% Axes scale - loglog
set(h,'XScale', 'log', 'YScale', 'log');
% Axes range
set(h,'ylim',[1e-6 1e+0]);
set(h,'xlim',[0.02 1.2e+3]);
set(h,'xtick', [1e-1 1e+0 1e+1 1e+2 1e+3]);
%set(h,'xtick', [1e-3 1e-2 1e-1 1e+0 1e+1 1e+2 1e+3]);

%% Save figure
print(figg,'-r700','-dpng',filename);
saveas(figg,filename);