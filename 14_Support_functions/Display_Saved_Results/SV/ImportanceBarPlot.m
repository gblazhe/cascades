% IMPORTANCEBARPLOT plots the bar plot for line criticality

% Inputs:       no inputs

% Outputs:      
% ip            a data structure containing all of the input parameters

%% History of changes/modifications/upgrades
% When              % Who               % What
% 06.03.2020        B.Gjorgiev          Created

%% Initiate
% clear all
% close all

%% Common flags

% Plotting format
plBL = 1;
% 1 for buses
% 2 for lines

% Normalization
nor = 1;
% 0 for no normalization
% 1 for normalization

axc = 1;
% 0 for no common axis
% 1 for common axis

%% Font size and wight

% Fontsize, x-y axes
fsa = 11;

% Font weight, x-y axes
fwa = 'normal';

% Fontsize, x-y label
fsl = 12;

% Font weight, x-y label
fwl = 'normal';

% Fontsize, title
fst = 11;

% Font weight, title
fwt = 'normal';

%% Plot the bar plot based on the line impact to DNS

% Number of bars
nst  = 10;

% Get importance list with buses
listBusDNS = [cascadesResults.cfsResults.data.branch( cascadesResults.cfsResults.lineDNSList(:,1),1:2), ...
    cascadesResults.cfsResults.lineDNSList(:,2)];

% Get importance list with branch number
listBraDNS = cascadesResults.cfsResults.lineDNSList;

% Flip the importance lists
listBusDNS = flip(listBusDNS(1:nst,:));
listBraDNS = flip(listBraDNS(1:nst,:));

% Set strings
busesDNS = num2str(listBusDNS(:,1:2)); %buses
linesDNS = num2str(listBraDNS(:,1));   %lines

%% Plot the bar plot based on the frequency of line overload

% Number of bars
nst  = 7;

% Get importance list with buses
listBusFre = [cascadesResults.cfsResults.data.branch( cascadesResults.cfsResults.lineFreList(:,1),1:2), ...
    cascadesResults.cfsResults.lineFreList(:,2)];

% Get importance list with branch number
listBraFre = cascadesResults.cfsResults.lineFreList;

% Flip the importance lists
listBusFre = flip(listBusFre(1:nst,:));
listBraFre = flip(listBraFre(1:nst,:));

% Set strings
busesFre = num2str(listBusFre(:,1:2)); %buses
linesFre = num2str(listBraFre(:,1));   %lines

%% Set ploting inputs
if plBL == 1
    if ~nor
        listDNS = listBusDNS(:,3);
        listFre = listBusFre(:,3);
        X1 = 'DNS (MW)';
        X2 = 'Frequency of overload';
    else
        listDNS = listBusDNS(:,3)/max(listBusDNS(:,3));
        listFre = listBusFre(:,3)/max(listBusFre(:,3));
        XX = 'Criticality (normalized)';
    end
    bb = busesDNS;
    b  = busesFre;
    YY = 'Branch (from bus - to bus)';
else
    if ~nor
        listDNS = listBraDNS(:,2);
        listFre = listBraFre(:,2);
        X1 = 'DNS (MW)';
        X2 = 'Frequency of overload';
    else
        listDNS = listBusDNS(:,3)/max(listBusDNS(:,3));
        listFre = listBusFre(:,3)/max(listBusFre(:,3));
        XX = 'Criticality (normalized)';
    end
    bb = linesDNS;
    b  = linesFre;
    YY = 'Branch index';
end

%% Plot figure

% Set axes font
figure('DefaultAxesFontSize',fsa, 'DefaultAxesFontWeight', fwa)

% Set subplot 1: line impact to DNS
h1 = subplot(1,2,1);
barh(listDNS, 0.3,'FaceColor',[0 0 0],'EdgeColor',[0 0 0],'LineWidth',0.01)   % horizontal bar plot 
% yLbl = get(gca,'yticklabel');     % get the y tick label
yticklabels(arrayfun(@num2str, bb)) % convert to string the y-axis labels
% yticks(1.17 : nst+0.17)           % tick position
set(gca,'TickLength',[0 0])         % remove the ticks
title('Branch impact on DNS', 'FontSize', fst, 'FontWeight', fwt)
if ~nor
    xlabel(X1, 'FontSize', fsl, 'FontWeight', fwl)
    if ~axc,  ylabel(YY, 'FontSize', fsl, 'FontWeight', fwl);  end
end
if ~axc && nor
    xlabel(XX, 'FontSize', fsl, 'FontWeight', fwl)
    ylabel(YY, 'FontSize', fsl, 'FontWeight', fwl)
end

% Set subplot 2: frequency of line overload 
h2 = subplot(1,2,2);
barh(listFre, 0.3,'FaceColor',[0 0 0],'EdgeColor',[0 0 0],'LineWidth',0.01)   % horizontal bar plot 
% yLbl = get(gca,'yticklabel');     % get the y tick lable
yticklabels(arrayfun(@num2str, b))  % convert to string the y-axis labels
% yticks(1.17 : nst+0.17)           % tick position
set(gca,'TickLength',[0 0])         % remove the ticks
title('Frequency of overload', 'FontSize', fst, 'FontWeight', fwt)
if ~nor
    xlabel(X2, 'FontSize', fsl, 'FontWeight', fwl)
    if ~axc,  ylabel(YY, 'FontSize', fsl, 'FontWeight', fwl);  end
end
if ~axc && nor
    xlabel(XX, 'FontSize', fsl, 'FontWeight', fwl)
    ylabel(YY, 'FontSize', fsl, 'FontWeight', fwl)
end

%linkaxes([h1, h2], 'y');
if axc == 1
    p1 = get(h1,'position');
    p2 = get(h2,'position');
    height1 = p1(2)+p1(4)-p2(2);
    h3 = axes('position',[p1(1)-0.05 p1(2) p1(3) height1],'visible','off');
    ylabel(YY,'FontSize', fsl, 'FontWeight', fwl, 'visible','on');
    
    height2 = p1(2)+p1(4)-p2(2);
    h4 = axes('position',[p1(1)+0.2 p1(2) p1(3) height2],'visible','off');
    if nor == 1,  xlabel(XX, 'FontSize', fsl, 'FontWeight', fwl, 'visible','on');  end
    
end

%% Set font stile
set(gca, 'FontName', 'Calibri')
