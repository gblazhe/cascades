% DISPCASRES is used to dispaly the Cascades results obtained from the
% Nexus-e platform.

% Inputs:
% Cascades_'Year'   a data structure containing all of the obtained results

% Outputs:          displays the results as a function of performed
%                   simulations/analyses and selected inputs

%% History of changes/modifications/upgrades
% When              % Who               % What
% 28.03.2020        B. Gjorgiev         Created

%% Initialize
% Load the results
% (1) Using the load function. Make sure the correct path to the folder exists
% load('Cascades_2030')
% (2) Double klick on the results. Recommended!

% Select iteration of stored results
iterStor = 2;

%% Set the data structures
% Get all results from the selected iteration in one structure
try 
    AllIterRes = cascadesResults{iterStor};
catch
    disp(' ')
    disp('  --> The selected iterStor value is not adequate!')
    return
end
% Get results structure
results1 = AllIterRes.res.cfsResults;
results2 = AllIterRes.res.meResults;

% Get the input structure
ip = AllIterRes.ip;

%% Display results
PRINT( results1, ip, 0, 2 ) % The CFS results for the selected iteration
PRINT( results2, ip, 1, 4 ) % The EP  results for the selected iteration

%% Display expansion plan for selected results
expPlan = cascadesResults{iterStor}.res.expPlan;
if size(expPlan,2) < 22
    legendBranch = {'from_bus','to_bus','r','x','b','rateA','rateB',...
        'rateC','ratio','angle','status','angmin','angmax'};
    colRest = [];
else
    legendBranch = {'from_bus','to_bus','r','x','b','rateA','rateB',...
        'rateC','ratio','angle','status','angmin','angmax','cost_km','length'};
    colRest = [22 23];
end
Tline = array2table(expPlan(:,[1:length(legendBranch)-length(colRest),colRest]));
Tline.Properties.VariableNames = legendBranch;
disp(' ')
disp('%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%')
disp(' ')
disp('The best expansion plan is:')
disp(Tline)
disp(' ')
disp('-----------------------------------------------------------------------')
disp(['The DNS distributions difference is: ', num2str(cascadesResults{length(cascadesResults)}.res.meResults.disDiff(1))])
