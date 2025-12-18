%% SYSTEMLOADING creates box plots for the loading of the grid

%% Initialize
% load('Cascades_2015.mat')

% Get eMark inputs
rawData = cascadesResults{1, 1}.fromEMark;

% File name
filename = 'BoxPlot_2050';

% Which year
year = char(regexp(filename,'\d*','Match'));

% Average boxplot display
avrBP = 0;
% 0 Do not plot the average line loading boxplot
% 1 Plot the average line loading boxplot

% Combine the Swiss internal lines and interconnectors in one figure
combPlot = 0;
% 0 do not combine
% 1 do combine (Not recommended!)

% The number of lines that will be plotted 
lineTot1 = 20;
lineTot2 = 20;

% Fontsize, x-y axes
fsa = 10;
% Font weight, x-y axes
fwa = 'normal';

% Fontsize, x-y label
fsl = 10;
% Font weight, x-y label
fwl = 'normal';

% Fontsize, title
fst = 10;
% Font weight, title
fwt = 'normal';

% Axis titles
f1x = year;
f1y = 'Avarge Line/transformer loading (%)';
f2x = year;
f2y = 'Line/transformer loading (%)';
f3x = year;
f3y = 'Line loading (%)';

%% Restructure generator input data for Cascades   
temp = rawData;

% Run AC PF for all hours
branchFlow = zeros(size(temp.mpc.branch,1), size(temp.genPositions,2));
convRec    = zeros(size(temp.genPositions,2),1);
for i = 1 : size(temp.genPositions,2)
    temp.mpc.bus(:,3) = temp.loadRealization(:,i); %fill the active load demand at time step i
    temp.mpc.gen(:,2) = temp.genPositions(:,i); %fill the active power generation at time step i
    temp.mpc.bus(:,8) = 1; % bus voltage 1 (pu)
    acpf = MPTool.runPF(temp.mpc, mpoption('VERBOSE', 0, 'OUT_ALL',0)); %run DC PF at time step i
    branchFlow(:,i) = acpf.branch(:,14); %record the power flow "from bus"
    convRec(i) = acpf.success;
end

% Identify buses (bus number) belonging to zone
bnS = temp.mpc.bus(temp.mpc.bus(:,11) == temp.SwissZoneNum, 1); %buses in Switzerland
bnF = temp.mpc.bus(temp.mpc.bus(:,11) ~= temp.SwissZoneNum, 1); %foreign buses

% Filter 1: Determine the connectivity of the foreign nodes to Switzerland
% Filter 2: Determine the lines connecting the foreign nodes with Swiss nodes
bnK = []; bnR = []; %initialize
brToSwis = {}; %branch index
l = 1; %counter
for i = 1 : length(bnF)
    idxBr = find(bnF(i) == temp.mpc.branch(:,1) | bnF(i) == temp.mpc.branch(:,2));
    if sum(ismember(temp.mpc.branch(idxBr,2),bnS))>0 || sum(ismember(temp.mpc.branch(idxBr,1),bnS))>0
        bnK = [bnK; bnF(i)]; %to keep: nodes outside Switzerland connected to nodes in Switzerland             
        brToSwisI = [];
        for n = 1 : length(idxBr)
            if ismember(temp.mpc.branch(idxBr(n),2),bnS)>0 || ismember(temp.mpc.branch(idxBr(n),1),bnS)>0
                brToSwisI = [brToSwisI; idxBr(n)]; %indices of lines connected between Swiss and foreign nodes
            end
        end
        brToSwis{l} = brToSwisI; 
        l = l + 1;
    else
        bnR = [bnR; bnF(i)]; %to remove: foreign nodes connected to foreign nodes
    end
end

% Determine the net nodal injection to nodes outside of Switzerland
% connected to nodes within Switzerland
busNI = zeros(length(bnK),size(branchFlow,2));
for i = 1 : length(bnK)
    busNI(i,:) = sum(branchFlow(brToSwis{i},:),1);
end

% Replace the loading conditions of the calculated net injections. This
% will replace all the existing generators and loads at each foreign bus
% connected to Switzerland.
temp.loadRealization(ismember(temp.mpc.bus(:,1),bnK),:) = busNI;

% Remove the loading conditions on the buses not connected to Switzerland
temp.loadRealization(ismember(temp.mpc.bus(:,1),bnR),:) = [];

% Remove the dispatch of the generators not part of Switzerland
temp.genPositions(ismember(temp.mpc.gen(:,1), bnF),:) = [];

% Remove the reserves procurement of the generators not part of Switzerland
temp.FCRprocurement(ismember(temp.mpc.gen(:,1), bnF),:) = [];    %positive primary
temp.posFRRprocurement(ismember(temp.mpc.gen(:,1), bnF),:) = []; %positive secondary
temp.negFRRprocurement(ismember(temp.mpc.gen(:,1), bnF),:) = []; %negative secondary

% Remove generator info for generators not part of Switzerland
temp.mpc.geninfo(ismember(temp.mpc.gen(:,1),bnF),:) = [];
temp.mpc.geninfoTable(ismember(temp.mpc.gen(:,1),bnF),:) = [];

% Remove generators and their costs connected to all foreign buses
temp.mpc.gencost(ismember(temp.mpc.gen(:,1),bnF),:) = []; %generator costs
temp.mpc.gen(ismember(temp.mpc.gen(:,1),bnF),:) = []; %generators

% Save the lines to be removed
mpcRem.branch  = temp.mpc.branch(ismember(temp.mpc.branch(:,1),bnR)|ismember(temp.mpc.branch(:,2),bnR),:);
% Update branch info table
temp.mpc.branchinfoTable(ismember(temp.mpc.branch(:,1),bnR)|ismember(temp.mpc.branch(:,2),bnR),:) = []; %lines & transformers
% Remove lines not connected to Switzerland, between foreign countries
temp.mpc.branch(ismember(temp.mpc.branch(:,1),bnR)|ismember(temp.mpc.branch(:,2),bnR),:) = []; %lines & transformers

% THIS STEP MAY NOT BE NEEDED! It is redundant!
% Save lines and transformers to be removed: were one bus is connected to
% Switzerland and the other is not
mpcRem.branch  = [mpcRem.branch; temp.mpc.branch(ismember(temp.mpc.branch(:,1),bnK)&ismember(temp.mpc.branch(:,2),bnK),:)];
% Update branch info table
temp.mpc.branchinfoTable(ismember(temp.mpc.branch(:,1),bnK)&ismember(temp.mpc.branch(:,2),bnK),:) = [];
% Remove lines and transformers to be removed: were one bus is connected to
% Switzerland and the other is not
temp.mpc.branch(ismember(temp.mpc.branch(:,1),bnK)&ismember(temp.mpc.branch(:,2),bnK),:) = [];

% Interconnectors
interConIdx = ismember(temp.mpc.branch(:,1),bnK)|ismember(temp.mpc.branch(:,2),bnK);

%% Assign data (branch)
data = temp.mpc;

%% Identify overloaded branches
remIn = ismember(rawData.mpc.branch(:,1:2),mpcRem.branch(:,1:2),'rows'); %index of the removed lines and transformers
branchFlow(remIn,:) = [];
overLoad    = zeros(size(branchFlow)); %overloaded lines
lineLoading = zeros(size(branchFlow)); %line loading in (%)
for i = 1 : size(branchFlow,2)
   overLoad(:,i)    = branchFlow(:,i) > data.branch(:,6);
   lineLoading(:,i) = 100*abs(branchFlow(:,i)./data.branch(:,6)); %in %
end
nOverLoad = sum(overLoad,1);      %number of overloaded lines at each time step
lineLoadedR = lineLoading > 80;   %lines with loading larger than 80%
nlineLoaded = sum(lineLoadedR,1); %number of lines with loading larger than 80%

% The average line loading over the year
averageLL = mean(lineLoading,2);

%% Loading in % for all lines in CH
lineSwiss      = lineLoading(~interConIdx,:);
brinfoSwiss    = data.branchinfoTable(~interConIdx,:);
[maxLS, idxLS] = sort(max(lineSwiss,[],2),'descend');
lineSwissTop   = lineSwiss(idxLS(1:lineTot1),:);
lNameSwiss     = table2cell(brinfoSwiss(idxLS(1:lineTot1),2));

%% Loading in % for all interconnectors
interCon       = lineLoading(interConIdx,:);
brinfoInter    = data.branchinfoTable(interConIdx,:);
[maxLI, idxLI] = sort(max(interCon,[],2),'descend');
interConTop    = interCon(idxLI(1:lineTot2),:);
lNameInter     = table2cell(brinfoInter(idxLI(1:lineTot2),2));

%% Create the box plots
%% Boxplot: Average line/transformer loading
if avrBP == 1
    % Create figure
    figg1 = figure('DefaultAxesFontSize',fsa, 'DefaultAxesFontWeight', fwa);
    boxplot(averageLL);
    xlabel('2050')
    ylabel('Average line/transformer loading (%)')
    
    % Save figure
    print(figg,'-r700','-dpng',filename);
    saveas(figg,filename);
end

%% Boxplots: Line/transformer loading
if combPlot == 1
    figg = figure('DefaultAxesFontSize',fsa, 'DefaultAxesFontWeight', fwa);
    t = tiledlayout(2,1,'TileSpacing','Compact','Padding','Compact');
    xlabel(t,f2x, 'FontSize', fsl, 'FontWeight', fwl)
    ylabel(t,f2y, 'FontSize', fsl, 'FontWeight', fwl)
    set(t,'DefaultAxesFontSize',fsa, 'DefaultAxesFontWeight', fwa)

    % Subplot 1: The distribution of the loading of Swiss line/transformer (no interconnectors)
    h(1)=nexttile; box on
    boxplot(lineSwissTop');
    set(gca, 'XTickLabel',lNameSwiss);
    ax = gca; ax.XAxis.FontSize = 8;
    xtickangle(78)
    %xlabel(f2x, 'FontSize', fsl, 'FontWeight', fwl); 
    %ylabel(f2y, 'FontSize', fsl, 'FontWeight', fwl);
    title('Swiss internal lines/transformers', 'FontSize', fst, 'FontWeight', fwt);
    
    % Subplot 2: The distribution of the interconnectors
    h(2)=nexttile; box on
    boxplot(interConTop');
    set(gca, 'XTickLabel',lNameInter);
    ax = gca; ax.XAxis.FontSize = 8;
    xtickangle(78)
    %xlabel(f3x, 'FontSize', fsl, 'FontWeight', fwl); 
    %ylabel(f3y, 'FontSize', fsl, 'FontWeight', fwl);
    title('Interconnectors', 'FontSize', fst, 'FontWeight', fwt);
    
    % Save figure
    print(figg,'-r700','-dpng',strcat(filename,'_InterCon'));
    saveas(figg,strcat(filename,'_Combined'));
    
else
    % The distribution of the loading of Swiss line/transformer (no interconnectors)
    figg2 = figure('DefaultAxesFontSize',fsa, 'DefaultAxesFontWeight', fwa);
    boxplot(lineSwissTop');
    set(gca, 'XTickLabel',lNameSwiss);
    ax = gca; ax.XAxis.FontSize = 8;
    xtickangle(78)
    xlabel(f2x, 'FontSize', fsl, 'FontWeight', fwl); 
    ylabel(f2y, 'FontSize', fsl, 'FontWeight', fwl);
    % Save figure
    print(figg2,'-r700','-dpng',strcat(filename,'_Swiss'));
    saveas(figg2,strcat(filename,'_Swiss'));

    % The distribution of the interconnectors
    figg3 = figure('DefaultAxesFontSize',fsa, 'DefaultAxesFontWeight', fwa);
    boxplot(interConTop');
    set(gca, 'XTickLabel',lNameInter);
    ax = gca; ax.XAxis.FontSize = 8;
    xtickangle(78)
    xlabel(f3x, 'FontSize', fsl, 'FontWeight', fwl); 
    ylabel(f3y, 'FontSize', fsl, 'FontWeight', fwl);
    % Save figure
    print(figg3,'-r700','-dpng',strcat(filename,'_InterCon'));
    saveas(figg3,strcat(filename,'_InterCon'));
end
%% Display loading information
% Print the status of the TS after the dispatch
% disp(' ')
if any(nOverLoad)
    disp('Warning! Overloaded lines found with the current generation dispatch!')
    disp(['The maximum number of overloaded lines in one time step is: ', num2str(max(nOverLoad))])
    disp(['The minimum number of overloaded lines in one time step is: ', num2str(min(nOverLoad))])
else
    disp('No overloaded lines found with the current generation dispatch!')
end
disp(['The maximum number of lines with capacity over 80% in one time step is: ', num2str(max(nlineLoaded))])
disp(['The minimum number of lines with capacity over 80% in one time step is: ', num2str(min(nlineLoaded))])
disp(' ')