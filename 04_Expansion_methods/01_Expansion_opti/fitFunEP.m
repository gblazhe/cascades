function [ obj, co, cfsResPop ] = fitFunEP( data, popTemp, cp )
% DIFDISTPOP assess the values for each objective function and constraint
% for the EP method. Two objective functions are defined:
% (1) The distance difference between the DNS of the simulations and DNS of
%     the reference data
% (2) The cost of the expansion
% Furthermore, three constraints are defined:
% (1) The maximum number of lines transformers to be upgraded/built
% (2) Minimum security level (when target security exists)
% (3) Maximum budget for expansion planning
% The defined objectives and constraints are used as function of the type
% of optimization, i.e. single objective (GA and Jaya) and multi-objective
% (NSGA II).

% Inputs:
% data          a data structure containing all of the power system parameters
% pop           [popsize x Nvar] a population of possible solutions for the EP method
%               Nvar is equal to the number of all branches in the branch data, including  
%               the potential new branches
% cp            a data structure containing all of the control parameters

% Outputs:      
% obj           a vector containing the objective function values for each solution from the population
% co            for NSGAII a matrix [popsize x 2], where the first column are the constraint violations 
%               and the second column is the feasibility of each solution in the population. For GA and 
%               Jaya a vector [popsize x 1] containing the constraint violation values of each solution
% cfsResPop     a data structure containing the CFS results for each solution from the population

%% History of changes/modifications/upgrades
% When              % Who               % What
% 00.03.2019        B.Gjorgiev          Created
% 29.07.2026        B.Gjorgiev          Added optional mean-CVaR policy

    %% Initialize parameters
    maxConnect = cp.maxConnect;  % maximum new connections
    maxLines   = cp.maxLines;    % maximum new lines per connection
    penFactor1 = cp.penFactor1;  % penalty factor 1
    penFactor2 = cp.penFactor2;  % penalty factor 2
    budget     = cp.budget;      % budget for expansion
    branch     = data.branch;    % branch data
    method     = cp.SOA;         % optimization algorithm
    popsize    = cp.popsize;     % population size
    expType    = cp.expType;     % the expansion type
    
    %% Addapt the popultation according to the selected method
    if expType == 2
        popEL = zeros(popsize, size(branch,1)-size(data.branchCand,1)); % the size of the existing lines
        pop   = [popEL popTemp]; % add the population of existing branches and potential branches together
        pop   = pop(:,cp.idxCand);   % sort according the initial index of sort
    else
        pop   = popTemp;
    end
    
    %% Run the CFS for entire of the population
    [ cfsResPop ] = runCFSpop( data, pop, cp );

    % Keep the established distance objective unchanged. The mean-CVaR
    % policy has a separate objective and feasibility definition.
    riskSettings = epRiskSettings(cp);
    if strcmp(riskSettings.policy,'mean-cvar')
        [obj,co,cfsResPop] = fitMeanCVaREP(data,pop,cp,cfsResPop,riskSettings);
        return
    end
    
    % Get the objective function values for the population of solutions
    obj = cat(2,cfsResPop.disDiff)';
    
    %% Calculate the objective function values
    switch method
        case 'NSGAII'
            %% Objective function 1: the difference between DNS distributions
            % For minimization set the values of obj1 to be negative (get
            % the first column only)
            obj1 = -obj(:,1);

            %% Objective function 2: Expansion costs
            obj2 = objFunCost( branch, pop );
                        
            %% Constraint 1: Maximum number of lines/transformers
            % Calculate constraint value
            numLinesPop = sum(pop,2);
            constr1     = (numLinesPop>maxConnect*maxLines) .* (numLinesPop-maxConnect*maxLines); %number of new lines/transformers more than the limit
            % Assess the fusibility of the solutions for constraint 1
            feas1       = double(constr1>0 == 1);

            %% Constraint 2: Minimum security level
            constr2 = double(obj1>0 == 1);
            feas2   = constr2;

            %% Summarize objectives and constraints
            % Objectives
            obj = [obj1 obj2];
            % Constraints
            co1 = constr1 + constr2;
            % Feasibility
            co2 = feas1 + feas2;
            co2 = double(co2>0 == 1);
            % Set both in a matrix
            co = [co1 co2];
            
            % if feas = 1, there is a constraint violation, i.e. the solution is infeasible
            % if feas = 0, there is no constraints violation, i.e. the solution is feasible
            
        case {'GA','Jaya'}
            %% Calculate the objective function: the difference between DNS distributions           
            % For minimization set the values of obj1 to be negative (get
            % the first column only)
            obj = -obj(:,1);
            
            %% Calculate constraint value 1: Max number of lines/transformers
            numLinesPop = sum(pop,2);
            numBranch = (numLinesPop>maxConnect*maxLines) .* (numLinesPop-maxConnect*maxLines); %number of new lines/transformers more than the limit
            numBranchPen = numBranch * penFactor1; %penalty value for the max line/transformers constraint violation

            %% Calculate constraint value 2: Cost of transmission system expansion
            COST = MPTool.brch.COST;
            if size(branch,2)>=COST && ~any(branch(:,COST)<0) && ~any(branch(:,COST)==0) %if cost data is available
                costBra = pop .* repmat((branch(:,COST).*branch(:,MPTool.brch.LENGTH))',size(pop,1),1); %cost of every single branch upgrade
                costPop = sum(costBra,2); %total cost per solution
                costPopDif = (costPop>budget) .* (costPop-budget); %total cost considering the budget
                costPopPen = costPopDif * penFactor2; %penalty value
            else
                costPopPen = 0;
            end
            %% Summarize constraints
            co = numBranchPen + costPopPen;

    end
end


% Mean DNS is the primary objective. Both the mean and CVaR must meet their
% reference targets for a solution to be risk-feasible.
function [obj,co,cfsResPop] = fitMeanCVaREP(data,pop,cp,cfsResPop,settings)

    popsize = size(pop,1);
    meanDNS = zeros(popsize,1);
    riskViolation = zeros(popsize,1);
    for i = 1:popsize
        risk = evaluateEPRisk(cp,cfsResPop(i),settings);
        cfsResPop(i).epRisk = risk;
        meanDNS(i) = risk.mean.simulation;
        riskViolation(i) = risk.normalizedViolation;
    end

    maxConnections = cp.maxConnect*cp.maxLines;
    numLinesPop = sum(pop,2);
    numBranch = (numLinesPop>maxConnections).*(numLinesPop-maxConnections);

    switch cp.SOA
        case 'NSGAII'
            obj = [meanDNS objFunCost(data.branch,pop)];
            co1 = numBranch+riskViolation;
            co = [co1 double(co1>0)];

        case {'GA','Jaya'}
            % A bounded feasibility-first score avoids an arbitrary CVaR
            % penalty. Feasible candidates are in [0,1); infeasible
            % candidates are in (1,2) and are ordered by target violation.
            meanScale = zeros(popsize,1);
            for i = 1:popsize
                risk = cfsResPop(i).epRisk;
                meanScale(i) = max(abs([risk.mean.reference risk.meanTarget 1]));
            end
            obj = meanDNS./(meanScale+meanDNS);
            infeasible = riskViolation>0;
            obj(infeasible) = 1+riskViolation(infeasible)./(1+riskViolation(infeasible));

            numBranchPen = numBranch*cp.penFactor1;
            COST = MPTool.brch.COST;
            branch = data.branch;
            if size(branch,2)>=COST && ~any(branch(:,COST)<0) && ~any(branch(:,COST)==0)
                costBra = pop.*repmat((branch(:,COST).*branch(:,MPTool.brch.LENGTH))',popsize,1);
                costPop = sum(costBra,2);
                costPopDif = (costPop>cp.budget).*(costPop-cp.budget);
                costPopPen = costPopDif*cp.penFactor2;
            else
                costPopPen = 0;
            end
            co = numBranchPen+costPopPen;
    end
end
