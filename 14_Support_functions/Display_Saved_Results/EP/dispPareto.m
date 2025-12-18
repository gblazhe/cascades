close all

filename = 'Figure 6';

objND = cascadesResults.meResults.objND;
% objND = unique(objND,'rows','stable');
popND = cascadesResults.meResults.popND;
% popND = unique(popND,'rows','stable');
posBCS = [10]; %22 for Case Study 1; 10 for the Case Study 2

x = objND(:,1);
y = objND(:,2);
z = sum(popND,2);

if isempty(posBCS),  posBCS = cascadesResults.meResults.posBCS(1);  end

figg = figure('DefaultAxesFontSize',12, 'DefaultAxesFontWeight', 'normal');
pointsize = 30;
scatter(x, y, pointsize, z);
hold on
for i = 1 : length(posBCS)
    plot(x(posBCS(i)), y(posBCS(i)), 'r*')
end
xlabel('Risk improvement [/]', 'FontSize',12)
ylabel('Cost of TEP [USD]', 'FontSize',12);
hcb = colorbar;
set(get(hcb,'Title'), 'String','Number of branches', 'FontSize',11)
set(gca, 'FontSize', 11)
box on

print(figg,'-r900','-dpng',filename);
saveas(figg,filename);