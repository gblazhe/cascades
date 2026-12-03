function [ results ] = outEPnsga( data, cp, popTemp, fitness, obj, cfsResPop, progres )
%OUTEPGJ creates the results data structure when NSGAII optimizer is used
% for transmission system expansion planning.

% Inputs:
% data          a data structure containing all of the power system data
% cp            a data structure containing all of the control parameters
% pop           [popsize x Nvar] a population of possible solutions for the EP method
% fitness       [popsize x 7] matrix containing the info of each solution: (1) solution index,
%               (2) objective function 1 values, (3) objective function 2 values, (4) constraint 
%               violation values, (5) feasibility values, (6) non-dominance rank, (7) crowding distance
% obj           [popsize x 1] vector containing the objective value of each solution
% cfsResPop     a data structure containing the CFS results for each solution from the population
% progres       a data structure containing the info about the progress of the solutions through the iterations

% Outputs:      
% results       a data structure containing all relevant results obtained 
%               with the Importance List based expansion planning  

%% History of changes/modifications/upgrades
% When              % Who               % What
% 00.04.2019        B.Gjorgiev          Created
% 29.07.2026        B.Gjorgiev          Stored expansion-risk metrics
% 29.07.2026        B.Gjorgiev          Preserved cells for a single ND solution
% 30.07.2026        B.Gjorgiev          Stored AC bus rankings for each ND solution (assisted by Codex, Sol 5.6)
% 22.10.2026        B.Gjorgiev          Matched saved adjusted ratings to the selected topology (assisted by Codex, Astra 6.0)
% 23.10.2026        B.Gjorgiev          Retained branch profiles for ND plans (assisted by Codex, Astra 6.0)
% 25.10.2026        B.Gjorgiev          Recorded the selected DNS mode (assisted by Codex, Astra 6.0)
% 30.11.2026        B.Gjorgiev          Retained the event DNS reporting cutoff (assisted by Codex, Astra 6.0)
    
    %% Update the population based on the expansion type (expType) 
    if cp.expType == 2
        popEL = zeros(cp.popsize, size(data.branch,1)-size(data.branchCand,1)); % the size of the existing lines
        pop   = [popEL popTemp]; % add the population of existing branches and potential branches together
        pop   = pop(:,cp.idxCand);   % sort according the initial index of sort
    else
        pop   = popTemp;
    end
    
    %% Select only the non-dominated solutions
    % Non-dominated solutions
    ndSol          = fitness(fitness(:,size(fitness,2)-1)==1,1);
    
    % Extract the needed data cells from the data structure
    dnsNoPop         = getStructField(cfsResPop,'dnsNo',true);
    dnsMwPop         = getStructField(cfsResPop,'dnsMw',true);
    lineTrippedPop   = getStructField(cfsResPop,'lineTripped',true);
    RiskPop          = getStructField(cfsResPop,'Risk');
    riskDiffPop      = getStructField(cfsResPop,'riskDiff',true);
    lineDNSListPop   = getStructField(cfsResPop,'lineDNSList',true);
    lineFreListPop   = getStructField(cfsResPop,'lineFreList',true);
    if cp.symMod == "AC"
    busUnderOccurPop = getStructField(cfsResPop,'busUnderOccur',true);
    busOverOccurPop  = getStructField(cfsResPop,'busOverOccur',true);
    busUnderListPop  = getStructField(cfsResPop,'busUnderList',true);
    busOverListPop   = getStructField(cfsResPop,'busOverList',true);
    end
    stageTotalPop    = getStructField(cfsResPop,'stageTotal',true);
    wosPop           = getStructField(cfsResPop,'wos');
    wdsPop           = getStructField(cfsResPop,'wds');
    
    % Get only the non-dominated solutions
    objND           = obj(ndSol,:);
    popND           = pop(ndSol,:);
    dnsNoND         = dnsNoPop(ndSol);
    dnsMwND         = dnsMwPop(ndSol);
    lineTrippedND   = lineTrippedPop(ndSol);
    RiskND          = RiskPop(ndSol);
    riskDiffND      = riskDiffPop(ndSol);
    lineDNSListND   = lineDNSListPop(ndSol);
    lineFreListND   = lineFreListPop(ndSol);
    if cp.symMod == "AC"
    busUnderOccurND = busUnderOccurPop(ndSol);
    busOverOccurND  = busOverOccurPop(ndSol);
    busUnderListND  = busUnderListPop(ndSol);
    busOverListND   = busOverListPop(ndSol);
    end
    stageTotalND    = stageTotalPop(ndSol);
    wosND           = wosPop(ndSol);
    wdsND           = wdsPop(ndSol);
    
    %% New branches for each non-dominated solution
    newBranchesPop = cell(1,length(ndSol));
    for i = 1 : length(ndSol)
        newBranchesPop{i} = getNewBranch( popND(i,:), data.branch );
    end

    %% Fuzzy selection method for obtaining the BCS
    [ BCS, objBCS, posBCS ] = fuzzyBCS( popND, size(popND,1), objND );

    %% Update the system with the BCS
    data.adjustedRating = updateBranch(popND(posBCS(1),:),data.adjustedRating);
    bestBranch      = updateBranch( popND(posBCS(1),:), data.branch ); %get the branch data including the new upgrades/builds
    data.branchOrig = data.branch;           %keep copy of the old branch data (this includes the potential/offline branches)
    data.branch     = bestBranch;            %new branch structure including the offline lines
    bestBranch(bestBranch(:,11)==0,:) = [];  %remove offline lines if any
    data.branchWOL  = bestBranch;            %add the new branch data to the mpc data structure (without offline lines)

    %% The new branches for the BCS are
    newBranches = newBranchesPop{posBCS(1)}; %1 if in cease more than one BCS exists

    %% Cost of the expansion planning
    [ costEP ] = objBCS(1,2);

    %% Calculate the difference of the CCDFs for the BCS
    [ disDiff, dnsMetrics ] = diffEstimation( ...
        dnsNoND{posBCS(1)},dnsMwND{posBCS(1)},lineTrippedND{posBCS(1)},cp );

    %% Collect the obtained results
    % General results
    results.fitness       = fitness;                        % the fitness matrix (objectives, constraint values, crowding distance)
    results.obj           = obj;                            % the objective values, first column is the security, second column is the costs
    results.objND         = objND;                          % the objective values, only the non-dominated solutions
    results.pop           = pop;                            % the population at the last iteration
    results.popND         = popND;                          % the population, only the non-dominated solutions
    results.BCS           = BCS;                            % the best compromise solution (BCS)
    results.objBCS        = objBCS;                         % the objective values of the BCS
    results.posBCS        = posBCS;                         % the position of the BCS in the population of non-dominated solutions
    results.data          = data;                           % save the updated data
    results.branch        = data.branch;                    % the new branch topology including the offline lines
    results.branchWOL     = data.branchWOL;                 % the new branch topology excluding the offline lines
    results.costEP        = costEP;                         % the cost of expansion planning (costs for upgrade/build), for the BCS
    results.showBranPop   = newBranchesPop;                 % the new branches for each non-dominated solution
    results.showBran      = newBranches;                    % the obtained branches for upgrade/build, for the BCS 
    % Non-dominated solutions
    results.dnsMode       = dnsMode(cp);
    if isfield(cfsResPop,'dnsCutoffMW')
        results.dnsCutoffMW = cfsResPop(ndSol(posBCS(1))).dnsCutoffMW;
    end
    results.dnsNoND       = dnsNoND;                        % the DNS (normalized), for all non-dominated solutions
    results.dnsMwND       = dnsMwND;                        % the DNS (in MW), for all non-dominated solutions
    results.lineTrippedND = lineTrippedND;                  % the line tipped, for all non-dominated solutions
    results.RiskND        = RiskND;                         % the cascading failure risk, for all non-dominated solutions
    results.riskDiffND    = riskDiffND;                     % the risk difference, for the BCS
    results.stageTotalND  = stageTotalND;                   % cascading stages, for all non-dominated solutions
    results.wosND         = wosND;                          % the worst cascade: largest number of stages, for all non-dominated solutions
    results.wdsND         = wdsND;                          % the worst cascade: highest DNS, for all non-dominated solutions
    % BCS solutions
    results.dnsNo         = dnsNoND{posBCS(1)};             % the DNS (normalized), for the BCS
    results.dnsMw         = dnsMwND{posBCS(1)};             % the DNS (in MW), for the BCS
    results.lineTripped   = lineTrippedND{posBCS(1)};       % the line tipped, for the BCS
    results.Risk          = RiskND(posBCS(1));              % the cascading failure risk, for the BCS
    results.riskDiff      = riskDiffND{posBCS(1)};          % the risk difference, for the BCS
    results.lineDNSListND = lineDNSListND;                  % the line impact to DNS importance list, for all non-dominated solutions
    results.lineFreListND = lineFreListND;                  % the overload frequency importance list, all non-dominated solutions
    if cp.symMod == "AC"
        results.busUnderListND = busUnderListND;            % the undervoltage importance lists, for all non-dominated solutions
        results.busOverListND  = busOverListND;             % the overvoltage importance lists, for all non-dominated solutions
    end
    results.lineDNSList   = lineDNSListND{posBCS(1)};       % the line impact to DNS importance list, for the BCS
    results.lineFreList   = lineFreListND{posBCS(1)};       % the overload frequency importance list, for the BCS
    if isfield(cfsResPop,'branchProfile')
        results.branchProfileND = {cfsResPop(ndSol).branchProfile}';
        results.branchProfile = results.branchProfileND{posBCS(1)};
    end
    if cp.symMod == "AC"
    results.busUnderOccur = busUnderOccurND{posBCS(1)};     % the bus under-voltage, for the BCS
    results.busOverOccur  = busOverOccurND{posBCS(1)};      % the bus over-voltage, for the BCS
    results.busUnderList  = busUnderListND{posBCS(1)};      % the buses ranked according to under-voltage occurrences
    results.busOverList   = busOverListND{posBCS(1)};       % the buses ranked according to over-voltage occurrences
    end
    results.stageTotal    = stageTotalND{posBCS(1)};        % cascading stages, for the BCS
    results.wos           = wosND(posBCS(1));               % the worst cascade: largest number of stages, for the BCS
    results.wds           = wdsND(posBCS(1));               % the worst cascade: highest DNS, for the BCS
    % Progress
    results.disDiff       = disDiff;                        % the difference (distance) between the distributions, for the BCS
    results.dnsMetrics    = dnsMetrics;                     % DNS mean, CVaR and distance metrics
    results.progres       = progres;                        % optimization progres

    riskSettings = epRiskSettings(cp);
    if strcmp(riskSettings.policy,'mean-cvar')
        selectedIndex = ndSol(posBCS(1));
        results.epRisk = cfsResPop(selectedIndex).epRisk;
        if ~results.epRisk.targetMet
            warning('Cascades:NoFeasibleEPRiskPlan', ...
                ['The optimizer did not find a plan meeting both mean-DNS and CVaR targets. ' ...
                 'The returned best-compromise solution does not meet the risk target.'])
        end
    end

end
