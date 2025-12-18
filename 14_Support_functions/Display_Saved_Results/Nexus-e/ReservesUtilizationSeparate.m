clear all
close all
%% Data

st1 = [8089259.891	8089259.891	8089259.891
       14480848.3	13084345.36	14224652.94
       86038359.3	46325722.94	64817625.3
       85597570.26	76440491.37	75113477.57
       55960925.54	49740273.15	21271402.09];

st2 = [-7967263.149	-7967263.149	-7967263.149
       -18090803.25	-23353881.49	-17630865.2
       -29902478.69	-21594216.72	-27044151.82
       -24824027.97	-25301220.38	-17497375.98
       -20168775.25	-17030165.44	-14727040.7];
   
Years = [2015, 2020, 2030, 2040, 2050];

%% Filename
filename = 'ReservesUtilization';

%% Axes properties
% Fontsize, x-y axes
fsa = 13;

% Font weight, x-y axes
fwa = 'normal';

% Fontsize, x-y label
fsl = 13.5;

% Font weight, x-y label
fwl = 'normal';

% Fontsize, title
fst = 13;

% Font weight, title
fwt = 'normal';

% Font size, legend
fsle = 13;

% Font weight, legend
fwle = 'normal';

xa = 'Scenario-year';
ya = 'Reserves utilization (MW)';

leg1 = 'Baseline';
leg2 = 'Nuclear 60';
leg3 = 'High Flexibility';

tit1 = 'Positive reserves';
tit2 = 'Negative reserves';

xd = categorical({'2015','2020','2030','2040', '2050'});
xd = reordercats(xd,{'2015','2020','2030','2040', '2050'});

%% Plot figure
figg = figure('DefaultAxesFontSize',fsa, 'DefaultAxesFontWeight', fwa);
t = tiledlayout(1,2,'TileSpacing','Compact','Padding','Compact');
xlabel(t,xa, 'FontSize', fsl, 'FontWeight', fwl)
ylabel(t,ya, 'FontSize', fsl, 'FontWeight', fwl)
set(t,'DefaultAxesFontSize',fsa, 'DefaultAxesFontWeight', fwa)

% Subplot 1
nexttile; box on
b = bar(xd,st1(:,[1, 3]), 1, 'EdgeColor','none');%,'FaceColor',[0 0 0],'EdgeColor',[0 0 0],'LineWidth',0.0); 
b(1).FaceColor = [0, 0, 1];%[0 0.5 0];
b(2).FaceColor = [0.3010, 0.7450, 0.9330];
%b(3).FaceColor = [0.3, 0.75, 0.75];%[0.3010, 0.7450, 0.9330];%[0, 0.75, 0.75];
title(tit1, 'FontSize', fst, 'FontWeight', fwt);
legend(leg1,leg3,'Location','NorthWest','FontSize',fsle, 'FontWeight',fwle);
%legend(leg1,leg2,leg3,'Location','NorthWest','FontSize',fsle, 'FontWeight',fwle);
set(gca,'ylim',[0 12e+7]);
set(gca,'ticklength',[0 0]);

% Subplot 1
nexttile; box on
b = bar(xd,st2(:,[1, 3]), 1, 'EdgeColor','none');%,'FaceColor',[0 0 0],'EdgeColor',[0 0 0],'LineWidth',0.0); 
b(1).FaceColor = [0, 0, 1];%[0 0.5 0];
b(2).FaceColor = [0.3010, 0.7450, 0.9330];
%b(3).FaceColor = [0.3, 0.75, 0.75];%[0.3010, 0.7450, 0.9330];%[0, 0.75, 0.75];
title(tit2, 'FontSize', fst, 'FontWeight', fwt);
legend(leg1,leg3,'Location','SouthWest','FontSize',fsle, 'FontWeight',fwle);
%legend(leg1,leg2,leg3,'Location','SouthWest','FontSize',fsle, 'FontWeight',fwle);
set(gca,'ylim',[-4e+7 0]);
set(gca,'ticklength',[0 0]);

%% Save figure
print(figg,'-r800','-dpng',filename);
saveas(figg,filename);