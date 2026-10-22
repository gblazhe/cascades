function printEP( obj, count, interData )
% PRINT formats and displays the obtained EP results.

% Inputs:
% obj           the Cascade module object

% Outputs:      displays the results as a function of performed
%               simulations/analyses and selected inputs

%% History of changes/modifications/upgrades
% When              % Who               % What
% 26.08.2018        B. Gjorgiev         Created / Based on the PRINT.m
% 30.07.2026        B.Gjorgiev          Used branch constants in saved plan tables (assisted by Codex, Sol 5.6)
% 21.10.2026        B.Gjorgiev          Matched first-call interface export reporting (assisted by Codex, Astra 6.0)
% 21.10.2026        B.Gjorgiev          Respected quiet output and iteration figure slots (assisted by Codex, Astra 6.0)

    %%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
    %%
    %         FORMATING
    %
    %%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
    %% Flags
    print = 2;
    % 1 for the full info on the expansion list
    % 2 for simplified info (line number, node numbers, and line name)
    
    %% Initialize parameters
    if nargin == 3
        expPlan    = obj.res.expPlan;
        cfsResults = obj.res.cfsResults;
    else
        expPlan    = obj.intfa.newBranches;
    end
    cp             = obj.cp;
    dispRe         = obj.cp.dispRe;
    
    % Get expansion plan with reduced info
    expPlanTable = obj.intfa.expPlanTable;
    % Priority lis
    priorityList = obj.intfa.priorityList;
    
    %% Define branch legend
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
    end
            
    %% %%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
    %
    %             DISPLAY EXPANSION PLANNING RESULTS
    %
    %%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
    if nargin > 2
        if ~isempty(obj.res.expPlan)
            disp(' ')
            disp('%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%')
            disp(' ')
            if ~isempty(interData.eMark) && ~isempty(interData.CentIv)
                if isempty(obj.res.meResults.showBran) || obj.cp.iter == obj.cp.maxCount
                    disp('The Cascades final expansion plan is:')
                    if print == 1
                        disp(Tline)
                    else
                        disp(expPlanTable)
                    end
                end
            else
                if ~isempty(obj.res.meResults.showBran)
                    disp('The Cascades expansion plan is:')
                    disp(expPlanTable(1:size(obj.res.meResults.showBran,1),:))
                    if isfield(obj.data, 'branchFromCentIv') && ~isempty(obj.data.branchFromCentIv)
                        disp('The CentIv expansion plan is:')
                        centivTEPtable = expPlanTable(size(obj.res.meResults.showBran,1)+1:end,:);
                        disp(centivTEPtable(centivTEPtable.NewInvestment>=0.5,:))
                    end
                elseif ~isfield(obj.data,'branchFromCentIv') || isempty(obj.data.branchFromCentIv)
                    disp('The Cascades expansion plan is:')
                    disp(expPlanTable)
                    disp('CentIv did not propose expansion plan.')
                elseif isempty(obj.res.meResults.showBran)
                    disp('The CentIv expansion plan is:')
                    disp(expPlanTable(expPlanTable.NewInvestment>=0.5,:))
                    disp('Cascades did not propose expansion plan.')
                end
                    
                disp('The branch priority list is:')
                disp(priorityList)
            end
            disp('-----------------------------------------------------------------------')
            disp(['*The cascading failure simulations are performed with the ', cp.symMod, ' CFS model.'])
            if cp.expMethod == 1
                disp(['*The TS expansion plan is obtained with the ', cp.SOA, ' optimizer.'])
            else
                disp('*The TS expansion plan is obtained with the Importance List based method.')
            end
            disp(' ')
            disp('%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%')
            if dispRe == 1
                printFigures(cfsResults, cp, 5*count-3);
            end
        else
            disp(' ')
            disp('%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%')
            disp(' ')
            disp('No Transmission Expansion was performed by Cascades!')
            disp(' ')
            disp('%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%')
        end
    else
        % Display interface data
        disp(' ')
        if count == 1
            disp('    >>>>>>>>>>> Cascades -> eMark Interface Data <<<<<<<<<<');
            disp(Tline)
        elseif count == 2
            disp('    >>>>>>>>>>> Cascades -> CentIv Interface Data <<<<<<<<<<');
            if obj.cp.centCasIter == 1 && obj.cp.iter == 1
                disp('The priority list is: ')
                disp(priorityList)
            else
                disp('The acumulated TEP is: ')
                disp(expPlanTable(expPlanTable.NewInvestment>=0.5,:))
            end
        end
        disp('    >>-----Completed interface processing-----<<');
        disp('    >>>>>>>>>>>>>>>>>>>>>>>---------<<<<<<<<<<<<<<<<<<<<<<<') 
    end
end
