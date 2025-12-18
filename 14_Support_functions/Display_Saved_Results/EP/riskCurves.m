%PRINTFIGURES creates figures of the DNS and Line failure probability
%distributions.

% Inputs:
% res           a data structure containing all of the obtained results
% ip            a data structure containing all of the input parameters
% iter          a indicator used to aacount for the figure number when
%               piloting the results from the CFS and the methods

% Outputs:      Figures of the DNS and Line failure occurrence probabilities

%% History of changes/modifications/upgrades
% When              % Who               % What
% 00.00.2018        B. Gjorgiev         Created
    
%% Initialize
close all

% Plot the Literature solution
LS = 1;

% Filename
filename = 'Figure 7';

% Solutions
Nbcs = 10; % the BCS solution position / %22 for Case Study 1; 10 for the Case Study 2
Nbri = 2;  % the best RI solution position / %1 for Case Study 1; 10 for the Case Study 2

% Line and marker colors
lColorRef = 'k'; % the color of the simulated risk curve
lColorSim1 = [0.00,0.45,0.74]; % the marker color for the simulated risk curve
lColorSim2 = [0.47,0.67,0.19];
lColorSim3 = [1.00,0.00,0.00];

% Marker size
markSizeRef = 4;
markSizeSim = 4.5;

%% Risk curves
% Reference risk curve
dnsRef   = sort(cfsResults.dnsNo);
n        = length(dnsRef);
ccdfRef = 1-(0:(n-1))'/n;

% Risk curve BCS
dnsS1   = sort(meResults.dnsNoND{Nbcs});
n     = length(dnsS1);
ccdfS1 = 1-(0:(n-1))'/n;

% Risk curve best RI
dnsS2   = sort(meResults.dnsNoND{Nbri});
n     = length(dnsS2);
ccdfS2 = 1-(0:(n-1))'/n;

% Risk curve Literature solution
if LS
    dnsS3   = sort(LiteratureRiskCurve.dns);
    n     = length(dnsS3);
    ccdfS3 = 1-(0:(n-1))'/n;
end

%% Print Results
figg = figure('DefaultAxesFontSize',12, 'DefaultAxesFontWeight', 'normal');

% Plot reference solution
h=loglog(dnsRef,ccdfRef,'ko-');
set(h,'Color',lColorRef,'MarkerSize',markSizeRef,'MarkerEdgeColor','none','MarkerFaceColor',lColorRef)
hold on

% Plot BCS
h=loglog(dnsS1,ccdfS1,'bs-');
set(h,'Color',lColorSim1,'MarkerSize',5,'MarkerEdgeColor','none','MarkerFaceColor',lColorSim1)
hold on

% Plot Literature solution
if LS
    h=loglog(dnsS3,ccdfS3,'rp-');
    set(h,'Color',lColorSim3,'MarkerSize',4.5,'MarkerEdgeColor','none','MarkerFaceColor',lColorSim3)    
end

% Plot best RI
h=loglog(dnsS2,ccdfS2,'gd-');
set(h,'Color',lColorSim2,'MarkerSize',markSizeSim,'MarkerEdgeColor','none','MarkerFaceColor',lColorSim2)    


% Settings
%set(gca,'XMinorTick','Off')
%set(gca,'YMinorTick','Off')
%set(gca,'FontSize',12)
%set(gca,'FontWeight','normal')
xlabel('Power lost / Total power [/]')
ylabel('Exceedance probability [/]')
set(gca,'ylim',[0.4e-4 1e-1]);
set(gca,'xlim',[0.0004 1]);

legend('Reference','BCS','Literature solution','Best RI','Location','Northeast')
legend boxoff 

%h = get(gca,'Children');
%set(gca,'Children',[h(4) h(2) h(1) h(3)])

%grid on

print(figg,'-r900','-dpng',filename);
saveas(figg,filename);