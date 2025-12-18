% CASCADESWEBVIEW creates tables/cvs files of the Cascades results  
% that will be used in the Nexus-e web-viewer. This script should be 
% used after the results are produced.

% Inputs:
% results       the Cascades results, stored in Cascades_2020, Cascades_2030, etc.

% Outputs:
% .csv          the scripts for the web-viewer

%% History of changes/modifications/upgrades
% When              % Who               % What
% 04.05.2020        B. Gjorgiev         Created
% 20.05.2020        X. Yan              Added the 3rd output structure
    
%% Begin
clear all
close all

%% Initialize
% The folder name 
% First try to take from environment variables set in the bash script "postProcess"
rName = getenv('RNAME');
% If the environment variable is not set, i.e. this script is not run from the bash script "postProcess-2, 
% rName can be defined here:
if isempty(rName)
    rName = "nexus_disagg_nuc50_Jun27_T1020_NoResTarg_27-Jun-2020_10-20";
end

% Create the path
fName = strcat('Results/',rName);
if ~exist(fName, 'dir')
    error('Folder "%s" does not exist! Double check the given simulation name.', fName)
end
% Add path
addpath(fName)

% Output structure
cpy = 1;
% 1 for separate csv, with and without expansion separate sheets, for each year
% 2 for combined csv, with and without expansion single sheet, for each year
% 3 for combined csv, with and without expansion single sheet, for all years
% (Careful: Option 3 might generate very large csv)

%% Folders
% Main folder
rootDir = pwd();

% Set the path/folder name for the Cascades output files
casFolder = strcat(rootDir, '/Outputs', '/', rName, '/', 'Cascades');
% Create the results directory (if does not exist)
if ~isfolder(casFolder),  mkdir(casFolder);  end

%% Simulated years
years = {'2020', '2030', '2040', '2050'};

%% Load results
results = cell(1,length(years));
for i = 1 : length(years)
    if isfile(strcat(fName,'/','Cascades_',years{i},'.mat'))
        res = load(strcat('Cascades_',years{i}));
        curRes = res.cascadesResults;
    else, curRes = [];
    end
    results{i} = curRes;
end

%% Naming
% Create column names for tables
columnNames  = {'DNS', 'Probability'};
columnNames1 = {'DNS_1', 'Probability_1'};
columnNames2 = {'DNS_2', 'Probability_2'};
busNames     = {'Node_1','Node_2'};
% Figure axes names
axesNames.horAxis = {'Demand not served (MW)'};
axesNames.verAxis = {'Probability (/)'};

%% Extract data relevant for plotting
% Go to the Cascades directory
cd(casFolder)
% Create the cvs files
refResCheck = 0;
for i = 1 : length(results)
    if ~isempty(results{i}) %in case some of the years are not simulated, i.e. the results does not exist
        %__________________________________________________________________
        % Get the results of the current year
        curRes = results{i};
        % Get the results from the first iteration
        resI1 = curRes{1};
        % Get the results from the last iteration
        nfil = length(curRes);
        if nfil >= 3 && abs(curRes{2}.res.meResults.disDiff(1)-curRes{2}.res.cfsResults.disDiff(1)) < 1
            resI2 = curRes{2};
            resI3 = curRes{1};
            flag  = 1;
        else
            resI2 = curRes{nfil};
            resI3 = curRes{nfil};
            flag  = 2;
        end
        %__________________________________________________________________
        % The risk curve for the year "i" - WITHOUT expansion planning
        DNSNE  = sort(resI1.res.cfsResults.dnsMw); % DNS
        lengthOfDNSNE = length(DNSNE); % Precalculate to save computing time.
        ccdfNE = 1-(0:(lengthOfDNSNE-1))'/lengthOfDNSNE; % CCDF
        % Create Table 2
        Table2 = array2table([DNSNE ccdfNE]);
        Table2.Properties.VariableNames = columnNames1;
        if cpy == 1
            Table2.Properties.VariableNames = columnNames;
            writetable(Table2,strcat('Cascades_No_Expansion',years{i},'.csv')); 
        else
            Table2.Properties.VariableNames = columnNames1;
        end

        %__________________________________________________________________
        % The risk curve for the year "i" - WITH expansion planning            
        % Check which results
        if flag == 1
            DNSWE = sort(resI2.res.cfsResults.dnsMw);
        elseif flag == 2 
            if isempty(resI2.res.meResults.showBran)
                DNSWE = sort(resI2.res.cfsResults.dnsMw);
            else
                DNSWE = sort(resI2.res.meResults.dnsMw);
            end
        end
        
        lengthOfDNSWE = length(DNSWE); % Precalculate to save computing time.
        ccdfWE = 1-(0:(lengthOfDNSWE-1))'/lengthOfDNSWE; % CCDF
        % Create Table 3
        Table3 = array2table([DNSWE ccdfWE]);       
        if cpy == 1
            Table3.Properties.VariableNames = columnNames;
            writetable(Table3,strcat('Cascades_With_Expansion',years{i},'.csv'));  
        else
            Table3.Properties.VariableNames = columnNames2;
        end

        %__________________________________________________________________
        % Write the combined table into a .csv
        if cpy == 2
            TableC = [Table2 Table3]; 
            writetable(TableC,strcat('Cascades_',years{i},'.csv'));
        end
        
        %__________________________________________________________________
        % Create the reference Risk curve
        if refResCheck == 0 && cpy ~= 3
            % The reference risk curve
            DNSR  = resI1.cp.Ref.dnsMw;   % DNS
            refN  = length(DNSR);
            ccdfR = 1-(0:(refN-1))'/refN; % CCDF
            % Create Table 1
            Table1 = array2table([DNSR ccdfR]);
            Table1.Properties.VariableNames = columnNames;
            % Create the Table for the reference data
            writetable(Table1,'Cascades_2015.csv');
            % Change the check to 1 to avoid getting in this part of the code
            refResCheck = 1;
        end
        
        %__________________________________________________________________
        % Create a combined table with extra columns for year and scenario
        % information (cpy = 3)
        if cpy == 3
            % Initialize the table
            if ~exist('TableCpy3', 'var')
                TableCpy3 = table();
            end
            
            % Create the reference curve
            if refResCheck == 0
                TableCpy3R = table();
                TableCpy3R.Year = 2015 * ones(lengthOfDNSWE, 1); % TODO: removed hard coded "2015"
                TableCpy3R.DNS = resI1.cp.Ref.dnsMw;
                refN3R = length(TableCpy3R.DNS);
                ccdfD = 1-(0:(refN3R-1))'/refN3R; % CCDF
                TableCpy3R.Probability = ccdfD;
                TableCpy3R.Scenario(:) = "Reference";
                TableCpy3 = [TableCpy3; TableCpy3R];
                refResCheck = 1;
            end
            
            % Create curves for other years
            % WITHOUT network expansion
            TableCpy3DNSNE = table();
            TableCpy3DNSNE.Year = str2double(years{i}) * ones(lengthOfDNSWE, 1);
            TableCpy3DNSNE.DNS = DNSNE;
            TableCpy3DNSNE.Probability = ccdfNE;
            TableCpy3DNSNE.Scenario(:) = "Without expansion planning";
            TableCpy3 = [TableCpy3; TableCpy3DNSNE];
            % WITH network expansion
            TableCpy3DNSWE = table();
            TableCpy3DNSWE.Year = str2double(years{i}) * ones(lengthOfDNSWE, 1);
            TableCpy3DNSWE.DNS = DNSWE;
            TableCpy3DNSWE.Probability = ccdfWE;
            TableCpy3DNSWE.Scenario(:) = "With expansion planning";
            TableCpy3 = [TableCpy3; TableCpy3DNSWE];
        end
        
        %__________________________________________________________________
        % Create the branch tables
        bit     = resI1.fromEMark.mpc.branchinfoTable; % the detailed info on branches
        nodes   = [bit.FromNodeNum bit.ToNodeNum];
        expPlan = resI3.res.expPlan;                   % the expansion plan
        if ~isempty(expPlan)
            % Get bus names
            expNodes = expPlan(:,1:2);
            idxExp = zeros(size(expNodes,1),1);
            for j = 1 : size(expNodes,1)
                A = find(nodes(:,1) == expNodes(j,1) & nodes(:,2) == expNodes(j,2));
                if ~A,  A = find(nodes(:,1) == expNodes(j,2) & nodes(:,2) == expNodes(j,1));  end
                idxExp(j) = A(1);
                % NOTE: Do not use ismember because some lines are double, 
                % and some lines build more the ones!
            end
            expNames = [bit.FromNodeID(idxExp) bit.ToNodeID(idxExp)];
                       
            % Create the table
            TableExp = cell2table(expNames);
            TableExp.Properties.VariableNames = busNames;
            
            % Create the .csv file
            writetable(TableExp,strcat('Cascades_expansion_',years{i},'.csv'));

        end
    end
end

if cpy == 3
    writetable(TableCpy3,'Cascades_DNS.csv');
end
% Get back to the root directory 
cd(rootDir)

%% Close the path to the selected results folder
warning('off', 'MATLAB:rmpath:DirNotFound'); %warnings
rmpath(genpath(fName)); %path to be closed