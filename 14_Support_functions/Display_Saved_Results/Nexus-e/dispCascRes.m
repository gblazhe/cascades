% DISPCASRES is used to dispaly the Cascades results obtained from the
% Nexus-e platform.

% Inputs:
% Cascades_'Year'   a data structure containing all of the obtained results

% Outputs:          displays the results as a function of performed
%                   simulations/analyses and selected inputs

%% History of changes/modifications/upgrades
% When              % Who               % What
% 28.03.2020        B. Gjorgiev         Created
% 30.07.2026        B.Gjorgiev          Updated the saved-result contract (assisted by Codex, Sol 5.6)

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

% Get the control parameters, select detailed results, and disable GIF
% creation because only the topology needed for the result tables is retained.
cp = AllIterRes.cp;
cp.dispRe = 2;
cp.fPath = '';

%% Display results
cfsData = struct();
if isfield(results1,'branch')
    cfsData.branch = results1.branch;
elseif isfield(AllIterRes,'data') && isfield(AllIterRes.data,'branch')
    cfsData.branch = AllIterRes.data.branch;
else
    warning('Cascades:MissingSavedCFSTopology', ...
        ['The selected saved result does not contain the branch topology used by the initial CFS. ' ...
         'Detailed CFS results are skipped because final EP branches cannot safely replace it.'])
end

if isfield(cfsData,'branch'), PRINT(results1,cfsData,cp,0,2); end

if ~isempty(results2)
    epData = struct();
    if isfield(results2,'branch')
        epData.branch = results2.branch;
    elseif isfield(results2,'data') && isfield(results2.data,'branch')
        epData.branch = results2.data.branch;
    elseif isfield(results2,'showBran') && isempty(results2.showBran) && isfield(cfsData,'branch')
        epData.branch = cfsData.branch;
    end
    if isfield(epData,'branch')
        cp.Ref = setRef(cp,results1);
        if ~isfield(cp.Ref,'nlf'), cp.Ref.nlf = []; end
        PRINT(results2,epData,cp,1,4);
    else
        warning('Cascades:MissingSavedEPTopology','Detailed EP results are skipped because their branch topology is unavailable.')
    end
end

%% Display expansion plan for selected results
if isfield(AllIterRes.res,'expPlan'), expPlan = AllIterRes.res.expPlan; else, expPlan = []; end
if ~isempty(expPlan)
    if size(expPlan,2) < MPTool.brch.LENGTH
        legendBranch = {'from_bus','to_bus','r','x','b','rateA','rateB',...
            'rateC','ratio','angle','status','angmin','angmax'};
        colRest = [];
    else
        legendBranch = {'from_bus','to_bus','r','x','b','rateA','rateB',...
            'rateC','ratio','angle','status','angmin','angmax','cost_km','length'};
        colRest = [MPTool.brch.COST MPTool.brch.LENGTH];
    end
    Tline = array2table(expPlan(:,[1:length(legendBranch)-length(colRest),colRest]));
    Tline.Properties.VariableNames = legendBranch;
    disp(' ')
    disp('%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%')
    disp(' ')
    disp('The cumulative expansion plan is:')
    disp(Tline)
else
    disp(' ')
    disp('The cumulative expansion plan contains no lines.')
end
