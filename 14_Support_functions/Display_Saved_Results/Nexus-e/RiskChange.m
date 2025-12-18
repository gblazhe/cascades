clear all
close all
%% Data
Scen = {'Scenario-year', 'Scenario 1', 'Scenario 2', 'Scenario 3'};
risk = -[-7.4218	-7.7675	-7.3956;
        -7.0055	-7.116	-8.757;
        -14.8597 -15.5659 -13.1288;
        -19.3177 -18.8533 -14.5879];
Years = [2020, 2030, 2040, 2050]';

%% Filename
filename = 'RiskDiff';

%% Axes properties
% Fontsize, x-y axes
fsa = 12;

% Font weight, x-y axes
fwa = 'normal';

% Fontsize, x-y label
fsl = 13;

% Font weight, x-y label
fwl = 'normal';

% Font size, legend
fsle = 12;

% Font weight, title
fwle = 'normal';

xa = 'Scenario-year';
ya = 'Function difference (/)';

leg1 = 'Baseline';
leg2 = 'Nuclear 60';
leg3 = 'High Flexibility';

%% Plot figure
figg = figure('DefaultAxesFontSize',fsa, 'DefaultAxesFontWeight', fwa);
colors = {'r',[0.9290, 0.6940, 0.1250],'b'};
shapes = {'-o','-s','-d'};
msize  = [5 5.4 5.5];
for i = 1 : size(risk,2)
    h = plot(Years,risk(:,i),shapes{i},'Color',colors{i},'LineWidth',1.5);
    set(h,'MarkerSize',msize(i),'MarkerEdgeColor','none','MarkerFaceColor',colors{i})
    hold on
end
xlabel(xa, 'FontSize', fsl, 'FontWeight', fwl)
ylabel(ya, 'FontSize', fsl, 'FontWeight', fwl)
legend(leg1,leg2,leg3,'Location','NorthWest','FontSize',fsle, 'FontWeight',fwle)
set(gca,'xtick', [2020 2030 2040 2050]);

%% Save figure
print(figg,'-r700','-dpng',filename);
saveas(figg,filename);