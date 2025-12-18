close all
clear all

%% Font size and wight
axc = 1;
% 0 for no common axis
% 1 for common axis

% Display title
tit = 1;

% Fontsize, x-y axes
fsa = 10;

% Font weight, x-y axes
fwa = 'normal';

% Fontsize, x-y label
fsl = 10;

% Font weight, x-y label
fwl = 'normal';

% Fontsize, title
fst = 9;

% Font weight, title
fwt = 'normal';

% Font size, legend
fsle = 8;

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
XX = 'DNS [MW]';
YY = 'Probability [/]';

% Legend 
legR  = '2015 Reference risk curve';
leg20 = '2020 Risk curve';
leg30 = '2030 Risk curve';
leg40 = '2040 Risk curve';
leg50 = '2050 Risk curve';

%% Load saved figures
a = hgload('NoE_2020.fig'); a1 = gca;
b = hgload('NoE_2030.fig'); b1 = gca;
c = hgload('NoE_2040.fig'); c1 = gca;
d = hgload('NoE_2050.fig'); d1 = gca;

ax = [a1, b1, c1 d1];

%% Prepare subplots
figure('DefaultAxesFontSize',fsa, 'DefaultAxesFontWeight', fwa)
%figure

% Subplot 1
h(1)=subplot(2,2,1,'XScale', 'log', 'YScale', 'log'); grid on
if tit==1, title('2020', 'FontSize', fst, 'FontWeight', fwt); end
if ~axc, xlabel(XX, 'FontSize', fsl, 'FontWeight', fwl); end
ylabel(YY, 'FontSize', fsl, 'FontWeight', fwl)
    
% Subplot 2
h(2)=subplot(2,2,2,'XScale', 'log', 'YScale', 'log'); grid on
if tit==1, title('2030', 'FontSize', fst, 'FontWeight', fwt); end
if ~axc, xlabel(XX, 'FontSize', fsl, 'FontWeight', fwl); end
if ~axc, ylabel(YY, 'FontSize', fsl, 'FontWeight', fwl); end

% Subplot 3
h(3)=subplot(2,2,3,'XScale', 'log', 'YScale', 'log'); grid on
if tit==1, title('2040', 'FontSize', fst, 'FontWeight', fwt); end
xlabel(XX, 'FontSize', fsl, 'FontWeight', fwl)
ylabel(YY, 'FontSize', fsl, 'FontWeight', fwl)

% Subplot 4
h(4)=subplot(2,2,4,'XScale', 'log', 'YScale', 'log'); grid on
if tit==1, title('2050', 'FontSize', fst, 'FontWeight', fwt); end
xlabel(XX, 'FontSize', fsl, 'FontWeight', fwl)
if ~axc, ylabel(YY, 'FontSize', fsl, 'FontWeight', fwl); end


%% Paste figures on the subplots
%% Subplot 1
fig1 = get(a1,'children');
% Curve 1
set(fig1(1),'Color',lColorSim,'MarkerSize',markSizeSim,'MarkerEdgeColor','none','MarkerFaceColor',lColorSim)
copyobj(fig1(1),h(1));
% Curve 2
set(fig1(2),'Color',lColorRef,'MarkerSize',markSizeRef,'MarkerEdgeColor','none','MarkerFaceColor',lColorRef)    
copyobj(fig1(2),h(1));
hold on
legend(h(1),leg20,legR,'Location','SouthWest','FontSize',fsle, 'FontWeight',fwle)

    
%% Subplot 2
fig2 = get(b1,'children');
% Curve 1
set(fig2(1),'Color',lColorSim,'MarkerSize',markSizeSim,'MarkerEdgeColor','none','MarkerFaceColor',lColorSim)
copyobj(fig2(1),h(2));
% Curve 2
set(fig2(2),'Color',lColorRef,'MarkerSize',markSizeRef,'MarkerEdgeColor','none','MarkerFaceColor',lColorRef)    
copyobj(fig2(2),h(2));
hold on
legend(h(2),leg30,legR,'Location','SouthWest','FontSize',fsle, 'FontWeight',fwle)


%% Subplot 3
fig3 = get(c1,'children');
% Curve 1
set(fig3(1),'Color',lColorSim,'MarkerSize',markSizeSim,'MarkerEdgeColor','none','MarkerFaceColor',lColorSim)
copyobj(fig3(1),h(3));
% Curve 2
set(fig3(2),'Color',lColorRef,'MarkerSize',markSizeRef,'MarkerEdgeColor','none','MarkerFaceColor',lColorRef)    
copyobj(fig3(2),h(3));
hold on
legend(h(3),leg40,legR,'Location','SouthWest','FontSize',fsle, 'FontWeight',fwle)


%% Subplot 4
fig4 = get(d1,'children');
% Curve 1
set(fig4(1),'Color',lColorSim,'MarkerSize',markSizeSim,'MarkerEdgeColor','none','MarkerFaceColor',lColorSim)
copyobj(fig4(1),h(4));
% Curve 2
set(fig4(2),'Color',lColorRef,'MarkerSize',markSizeRef,'MarkerEdgeColor','none','MarkerFaceColor',lColorRef)    
copyobj(fig4(2),h(4));
hold on
legend(h(4),leg50,legR,'Location','SouthWest','FontSize',fsle, 'FontWeight',fwle)


%% Set figure properties
% Axes range
set(h,'ylim',[1e-6 1e+0]);
set(h,'xlim',[0.0005 1.2e+3]);
%set(h,'xtick', [0.1 1 10 100 1200]);
set(h,'xtick', [1e-3 1e-2 1e-1 1e+0 1e+1 1e+2 1e+3]);