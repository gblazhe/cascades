close all
% File name
filename = 'Figure 5';

% Get the non-dominated objective values
A = meResults.objND;
% Sort the non-dominated objective values according to risk improvement
[AA,Aidx] = sortrows(-A,1); 
x = AA(:,1);
c = -AA(:,2); 

% Get the dns for the non-dominated solution
dns = meResults.dnsNoND;
% Sort the dns according to Aidx
dns = dns(Aidx);

% Get the ccdf
dns1 = dns{1};
% Sort the dns and crate the ccdf vector
emD  = sort(dns1);
n    = length(emD);
z    = 1-(0:(n-1))'/n;

y = zeros(length(x),length(z));
for i = 1 : size(AA,1)
    y(i,:) = sort(dns{i});
end

X = repmat(x,1,18000)';
Y = y';
Z = repmat(z,1,70);     % 70 for Case Study 1; 100 for Case Study 2
C = repmat(c,1,18000)';

figg = figure('DefaultAxesFontSize',12, 'DefaultAxesFontWeight', 'normal');
surf(X,Y,Z,C, 'FaceAlpha',1, 'EdgeColor','none', 'FaceColor','interp');
set(gca, 'YScale', 'log')
set(gca, 'ZScale', 'log')
% set( gca, 'xdir', 'reverse' )
% set( gca, 'ydir', 'reverse' )
% set(gca,'TickDir','in')
set(gca, 'FontSize', 11)
xlim([0 1.4])
xlabel('Risk improvement [/]', 'FontSize',12)
ylabel('Exceedance probability [/]', 'FontSize',12)
zlabel('Power lost / Total power [/]', 'FontSize',12)
hcb = colorbar;
set(get(hcb,'Title'), 'String','Cost of TEP [USD]', 'FontSize',11)

% figure(2)
% mesh(X,Y,Z,C)
% set(gca, 'YScale', 'log')
% set(gca, 'ZScale', 'log')
% set( gca, 'xdir', 'reverse' )
% set( gca, 'ydir', 'reverse' )
% set(gca,'TickDir','in')
% hcb = colorbar;
% xlabel('Risk Improvement')
% ylabel('CCDF')
% zlabel('Power Lost / Total Power')
% set(get(hcb,'Title'),'String','Cost of EP')

% figure(3)
% plot3(X,Y,Z)
% set(gca, 'YScale', 'log')
% set(gca, 'ZScale', 'log')
% set( gca, 'xdir', 'reverse' )
% set( gca, 'ydir', 'reverse' )
% set(gca,'TickDir','in')
% xlabel('Risk Improvement')
% ylabel('CCDF')
% zlabel('Power Lost / Total Power')

print(figg,'-r900','-dpng',filename);
saveas(figg,filename);