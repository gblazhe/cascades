close all
clear all

%% Filename
filename = 'S1_LoadPlot';

%% Font size and wight
% Display common axis labels
axc = 1;
% 0 for no common axis label
% 1 for common axis label

% Display common axis ticks
axt = 1;
% 0 for no common axis ticks
% 1 for common axis ticks

% Display title
tit = 0;

% Fontsize, x-y axes
fsa = 16;

% Font weight, x-y axes
fwa = 'normal';

% Fontsize, x-y label
fsl = 14;

% Font weight, x-y label
fwl = 'normal';

% Fontsize, title
fst = 13;

% Font weight, title
fwt = 'normal';

% Font size, legend
fsle = 13;

% Font weight, title
fwle = 'normal';

% Marker size
markSizeRef = 3; 
markSizeSim = 3;

% Line and marker colors
lColorRef = 'k'; % the color of the simulated risk curve
% lColorSim = [0.4660, 0.6740, 0.1880]; % the marker color for the simulated risk curve
lColorSim = 'r';

% Axes titles
XX = 'Scenario-year';
YY = 'Average line/transformer loading (%)';

% Legend 
legR  = '2015';
leg20 = '2020';
leg30 = '2030';
leg40 = '2040';
leg50 = '2050';

%% Load saved figures
x = hgload('Loading_2015.fig'); x1 = gca;
a = hgload('Loading_2020.fig'); a1 = gca;
b = hgload('Loading_2030.fig'); b1 = gca;
c = hgload('Loading_2040.fig'); c1 = gca;
d = hgload('Loading_2050.fig'); d1 = gca;

%% Prepare subplots
figg = figure('DefaultAxesFontSize',fsa, 'DefaultAxesFontWeight', fwa);
t = tiledlayout(1,5,'TileSpacing','Compact','Padding','Compact');
xlabel(t,XX, 'FontSize', fsl, 'FontWeight', fwl)
ylabel(t,YY, 'FontSize', fsl, 'FontWeight', fwl)
set(t,'DefaultAxesFontSize',fsa, 'DefaultAxesFontWeight', fwa)

% Subplot 1
h(1)=nexttile; box on
if tit==1, title('2015', 'FontSize', fst, 'FontWeight', fwt); end
xlabel(legR, 'FontSize', fsle, 'FontWeight', fwl);
if ~axc, ylabel(YY, 'FontSize', fsle, 'FontWeight', fwl); end

% Subplot 2
h(2)=nexttile; box on
if tit==1, title('2020', 'FontSize', fst, 'FontWeight', fwt); end
xlabel(leg20, 'FontSize', fsle, 'FontWeight', fwl);
if ~axc, ylabel(YY, 'FontSize', fsle, 'FontWeight', fwl); end
if axt==1, set(h(2), 'ytick',[]); end

% Subplot 3
h(3)=nexttile; box on
if tit==1, title('2030', 'FontSize', fst, 'FontWeight', fwt); end
xlabel(leg30, 'FontSize', fsle, 'FontWeight', fwl); 
if ~axc, ylabel(YY, 'FontSize', fsle, 'FontWeight', fwl); end
if axt==1, set(h(3), 'ytick',[]); end

% Subplot 4
h(4)=nexttile; box on
if tit==1, title('2040', 'FontSize', fst, 'FontWeight', fwt); end
xlabel(leg40, 'FontSize', fsle, 'FontWeight', fwl); 
if ~axc, ylabel(YY, 'FontSize', fsle, 'FontWeight', fwl); end
if axt==1, set(h(4), 'ytick',[]); end

% Subplot 5
h(5)=nexttile; box on
if tit==1, title('2050', 'FontSize', fst, 'FontWeight', fwt); end
xlabel(leg50, 'FontSize', fsle, 'FontWeight', fwl);
if ~axc, ylabel(YY, 'FontSize', fsle, 'FontWeight', fwl); end
if axt==1, set(h(5), 'ytick',[]); end

%% Paste figures on the subplots
%% Subplot 1
figx = get(x1,'children');
% set(fig1(1),'Color',lColorSim,'MarkerSize',markSizeSim,'MarkerEdgeColor','none','MarkerFaceColor',lColorSim)
copyobj(figx(1),h(1));


%% Subplot 1
fig1 = get(a1,'children');
% set(fig1(1),'Color',lColorSim,'MarkerSize',markSizeSim,'MarkerEdgeColor','none','MarkerFaceColor',lColorSim)
copyobj(fig1(1),h(2));

    
%% Subplot 2
fig2 = get(b1,'children');
% set(fig2(1),'Color',lColorSim,'MarkerSize',markSizeSim,'MarkerEdgeColor','none','MarkerFaceColor',lColorSim)
copyobj(fig2(1),h(3));


%% Subplot 3
fig3 = get(c1,'children');
% set(fig3(1),'Color',lColorSim,'MarkerSize',markSizeSim,'MarkerEdgeColor','none','MarkerFaceColor',lColorSim)
copyobj(fig3(1),h(4));


%% Subplot 4
fig4 = get(d1,'children');
% set(fig4(1),'Color',lColorSim,'MarkerSize',markSizeSim,'MarkerEdgeColor','none','MarkerFaceColor',lColorSim)
copyobj(fig4(1),h(5));


%% Set figure properties
% Axes range
set(h,'ylim',[0 200]);
set(h,'xtick', [])

% set(h,'xlim',[0.02 1.2e+3]);
% set(h,'xtick', [1e-1 1e+0 1e+1 1e+2 1e+3]);
%set(h,'xtick', [1e-3 1e-2 1e-1 1e+0 1e+1 1e+2 1e+3]);

%% Save figure
print(figg,'-r700','-dpng',filename);
saveas(figg,filename);