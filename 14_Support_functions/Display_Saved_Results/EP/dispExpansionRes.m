% DISPEXPANSIONRES displays saved expansion-planning results.
% It uses the regular PRINT function so saved and current results follow the
% same formatting and expansion-risk reporting.

% Workspace inputs:
% meResults     saved expansion-planning results
% cfsResults    initial CFS results, used when selecting another NSGA solution
% cp            saved control parameters

% Outputs:      displays the selected expansion-planning result

%% History of changes/modifications/upgrades
% When              % Who               % What
% 00.00.2018        B. Gjorgiev         Created
% 30.07.2026        B.Gjorgiev          Reused the current EP display path (assisted by Codex, Sol 5.6)
% 22.10.2026        B.Gjorgiev          Aligned all selected-plan data and summaries (assisted by Codex, Astra 6.0)
% 23.10.2026        B.Gjorgiev          Selected the matching branch profile (assisted by Codex, Astra 6.0)

%% Load data
res = meResults;
iter = 4;
posBCS = [];
% [] for the stored best-compromise solution
% 1,2.. for another non-dominated solution

% Recreate the implicit reference only when detailed output will use it.
Ref = [];
hasDetailedResult = isfield(res,'fitness') || (isfield(res,'showBran') && ~isempty(res.showBran));
if hasDetailedResult
    Ref = setRef(cp,cfsResults);
    if ~isfield(Ref,'nlf'), Ref.nlf = []; end
    cp.Ref = Ref;
end

%% Select another non-dominated solution when requested
if ~isempty(posBCS)
    if ~isnumeric(posBCS) || ~isreal(posBCS) || ~isscalar(posBCS) || ~isfinite(posBCS)
        error('Cascades:InvalidSavedEPSolution','posBCS does not identify a saved non-dominated solution.')
    end
    posBCS = double(posBCS(1));
    if posBCS ~= fix(posBCS) || posBCS < 1 || ~isfield(res,'showBranPop') || posBCS > numel(res.showBranPop)
        error('Cascades:InvalidSavedEPSolution','posBCS does not identify a saved non-dominated solution.')
    end

    res.showBran = res.showBranPop{posBCS};
    res.costEP = costOfEP(res.showBran);
    res.dnsNo = res.dnsNoND{posBCS};
    res.dnsMw = res.dnsMwND{posBCS};
    res.lineTripped = res.lineTrippedND{posBCS};
    res.Risk = res.RiskND(posBCS);
    res.riskDiff = res.riskDiffND{posBCS};
    res.lineDNSList = res.lineDNSListND{posBCS};
    res.lineFreList = res.lineFreListND{posBCS};
    if isfield(res,'branchProfileND')
        res.branchProfile = res.branchProfileND{posBCS};
    end
    res.stageTotal = res.stageTotalND{posBCS};
    res.wos = res.wosND(posBCS);
    res.wds = res.wdsND(posBCS);
    if cp.symMod == "AC"
        if all(isfield(res,{'busUnderListND','busOverListND'}))
            res.busUnderList = res.busUnderListND{posBCS};
            res.busOverList = res.busOverListND{posBCS};
        elseif ~isfield(res,'posBCS') || posBCS ~= res.posBCS(1)
            res.busUnderList = zeros(0,2);
            res.busOverList = zeros(0,2);
            warning('Cascades:MissingSavedBusImportance', ...
                'AC bus-voltage importance lists are unavailable for the selected saved NSGA solution.')
        end
    end

    % Recent files store expanded ratings; older files kept original rows.
    % Recover the original rows before applying the newly selected plan.
    ratings = res.data.adjustedRating;
    if size(ratings,1) ~= size(res.data.branchOrig,1)
        [~,originalRows] = updateBranch(res.popND(res.posBCS(1),:),res.data.branchOrig);
        ratings = ratings(originalRows,:);
    end
    res.data.adjustedRating = updateBranch(res.popND(posBCS,:),ratings);
    res.branch = updateBranch(res.popND(posBCS,:),res.data.branchOrig);
    res.data.branch = res.branch;
    res.branchWOL = res.branch(res.branch(:,11)==1,:);
    res.data.branchWOL = res.branchWOL;
    res.BCS = res.popND(posBCS,:);
    res.objBCS = res.objND(posBCS,:);
    res.posBCS = posBCS;

    [res.disDiff,res.dnsMetrics] = diffEstimation(res.dnsNo,res.dnsMw,res.lineTripped,cp);

    riskSettings = epRiskSettings(cp);
    if strcmp(riskSettings.policy,'mean-cvar')
        res.epRisk = evaluateEPRisk(cp,res,riskSettings);
    elseif isfield(res,'epRisk')
        res = rmfield(res,'epRisk');
    end
end

%% Display the selected result
if isfield(res,'data')
    data = res.data;
elseif isfield(res,'branch')
    data = struct('branch',res.branch);
else
    error('Cascades:MissingSavedEPTopology','The saved expansion result does not contain its branch topology.')
end
if isfield(res,'branch'), data.branch = res.branch; end
if isfield(data,'coordinates'), data = rmfield(data,'coordinates'); end
cp.dispRe = 2;
cp.fPath = '';
PRINT(res,data,cp,1,iter)
