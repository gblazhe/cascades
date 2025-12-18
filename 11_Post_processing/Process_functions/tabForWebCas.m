function [ results ] = tabForWebCas( results )
% TABFORWEB creates tables of the Cascades results that will be used in 
% web-plotting tool.

% Inputs:
% results       a ceil array that comprises the Cascades results, each
%               cell contains the results from an iteration between 
%               Cascades and eMark


% Outputs:
% results       the updated Cascades results

%% History of changes/modifications/upgrades
% When              % Who               % What
% 30.03.2020        B. Gjorgiev         Created

    %% Initialize 
    % Get the results from the first iteration
    resI1 = results{1};
    % Get the results from the last iteration
    resI2 = results{length(results)};
    
    % Create variable names for tables
    columnNames = {'DNS', 'Probability'};
    % Figure axes names
    axesNames.horAxis = {'Demand not served (MW)'};
    axesNames.verAxis = {'Probability (/)'};

    % Create legend for plots
    legend1 = 'Reference system';
    legend2 = 'Future system without grid expansion';
    legend3 = 'Future system with grid expansion';
    
    %% Create a table for the reference risk curve: Table 1
    % Reference risk curve
    DNSR  = resI1.cp.Ref.dnsMw;   % DNS
    refN  = length(DNSR);
    ccdfR = 1-(0:(refN-1))'/refN; % CCDF
    % Create Table 1
    Table1 = array2table([DNSR ccdfR]);
    Table1.Properties.VariableNames = columnNames;
    
    %% Create table for the initial security (without expansion planning): Table 2
    % Risk curve without expansion 
    DNSNE  = sort(resI1.res.cfsResults.dnsMw); % DNS
    ccdfNE = 1-(0:(length(sort(DNSNE))-1))'/length(sort(DNSNE)); % CCDF
    % Create Table 2
    Table2 = array2table([DNSNE ccdfNE]);
    Table2.Properties.VariableNames = columnNames;
    
    %% Create table for the final security (with expansion planning): Table 3
    % Check which results
    if isempty(resI2.res.meResults.showBran)
        DNSWE = resI2.res.cfsResults.dnsMw;
    else
        DNSWE = resI2.res.meResults.dnsMw;
    end
    % Risk curve with expansion 
    DNSWE  = sort(DNSWE); % DNS
    ccdfWE = 1-(0:(length(sort(DNSWE))-1))'/length(sort(DNSWE)); % CCDF
    % Create Table 2
    Table3 = array2table([DNSWE ccdfWE]);
    Table3.Properties.VariableNames = columnNames;
        
    %% Web plot 1: compare reference and the risk curves without EP
    % Add tables
    webPlot1.Table1 = Table1; % Reference risk curve
    webPlot1.Table2 = Table2; % Without EP risk curve
    
    % Added tables to web plot structure
    webPlots.webPlot1 = webPlot1;
    % Add legends
    webPlots.webPlot1.legendT1  = legend1;
    webPlots.webPlot1.legendT2  = legend2;
    webPlots.webPlot1.axesNames = axesNames;
    
    %% Web plot 2: compare reference and the risk curves with EP
    % Add tables
    webPlot2.Table1 = Table1; % Reference risk curve
    webPlot2.Table3 = Table3; % With EP risk curve
    
    % Added tables to results
    webPlots.webPlot2 = webPlot2;
    % Add legends
    webPlots.webPlot2.legendT1  = legend1;
    webPlots.webPlot2.legendT3  = legend3;
    webPlots.webPlot2.axesNames = axesNames;
    
    %% Web plot 3: compare reference and the risk curves with EP
    % Add tables
    webPlot3.Table1 = Table1; % Reference risk curve
    webPlot3.Table2 = Table2; % Without EP risk curve
    webPlot3.Table3 = Table3; % With EP risk curve
    
    % Added tables to results
    webPlots.webPlot3 = webPlot3;
    % Add legends
    webPlots.webPlot3.legendT1  = legend1;
    webPlots.webPlot3.legendT2  = legend2;
    webPlots.webPlot3.legendT3  = legend3;
    webPlots.webPlot3.axesNames = axesNames;
    
    %% Add wep plots to results
    results{length(results)+1} = webPlots;
    
end