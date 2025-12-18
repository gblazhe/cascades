clear all
close all
%% Data

st1 = [8089259.891	-7967263.149  8089259.891	-7967263.149;
       17217581.96	-36221192.09  13084345.36	-23353881.49;
       86038359.3	-29902478.69  46325722.94	-21594216.72;
       85597570.26	-24824027.97  76440491.37	-25301220.38;
       55960925.54	-20168775.25  49740273.15	-17030165.44];
   
Years = [2015, 2020, 2030, 2040, 2050];

%% Filename
filename = 'ReservesUtilization';

%% Axes properties
% Fontsize, x-y axes
fsa = 13;

% Font weight, x-y axes
fwa = 'normal';

% Fontsize, x-y label
fsl = 14;

% Font weight, x-y label
fwl = 'normal';

% Font size, legend
fsle = 12;

% Font weight, title
fwle = 'normal';

xa = 'Scenario-year';
ya = 'Reserves utilization (MW)';

leg1 = 'Baseline: Positive';
leg2 = 'Baseline: Negative';
leg3 = 'High Flexibility: Positive';
leg4 = 'High Flexibility: Negative';

xd = categorical({'2015','2020','2030','2040', '2050'});
xd = reordercats(xd,{'2015','2020','2030','2040', '2050'});

%% Plot figure
figg = figure('DefaultAxesFontSize',fsa, 'DefaultAxesFontWeight', fwa);

b = bar(xd,st1, 1, 'EdgeColor','none');%,'FaceColor',[0 0 0],'EdgeColor',[0 0 0],'LineWidth',0.0); 
b(1).FaceColor = [0 0 0];
b(2).FaceColor = [0.405 0.405 0.405];
b(3).FaceColor = [0 0 1];
b(4).FaceColor = [0.3010, 0.7450, 0.9330];

xlabel(xa, 'FontSize', fsl, 'FontWeight', fwl)
ylabel(ya, 'FontSize', fsl, 'FontWeight', fwl)
legend(leg1,leg2,leg3,leg4,'Location','SouthWest','FontSize',fsle, 'FontWeight',fwle);
set(gca,'ylim',[-10e+7 10e+7]);

%% Save figure
print(figg,'-r700','-dpng',filename);
saveas(figg,filename);