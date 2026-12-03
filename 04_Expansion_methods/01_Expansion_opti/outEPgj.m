function [ results ] = outEPgj( data, cp, popTemp, fitness, obj, cfsResPop, progres )
% OUTEPGJ creates the results data structure when GA and Jaya optimizers are
% used for transmission system expansion planning.

% Inputs:
% data          a data structure containing all of the power system data
% cp            a data structure containing all of the control parameters
% pop           [popsize x Nvar] a population of possible solutions for the EP method
% fitness       [popsize x 1] vector containing the fitness value of each solution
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
% 22.10.2026        B.Gjorgiev          Matched saved adjusted ratings to the selected topology (assisted by Codex, Astra 6.0)
% 23.10.2026        B.Gjorgiev          Retained selected branch profile (assisted by Codex, Astra 6.0)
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
    
    %% New branches
    [ newBranches ] = getNewBranch( pop(1,:), data.branch );
    
    %% Update the system
    data.adjustedRating = updateBranch(pop(1,:),data.adjustedRating);
    bestBranch      = updateBranch( pop(1,:), data.branch ); % get the branch data including the new upgrades/builds
    data.branchOrig = data.branch;           % keep copy of the old branch data (this includes the potential/offline branches)
    data.branch     = bestBranch;            % new branch structure including the offline lines
    bestBranch(bestBranch(:,11)==0,:) = [];  % remove offline lines if any
    data.branchWOL  = bestBranch;            % add the new branch data to the mpc data structure (without offline lines)

    %% Cost of the expansion planning
    [ costEP ] = costOfEP( newBranches );

    %% Calculate the difference of the CCDFs for the best solution
    [ disDiff, dnsMetrics ] = diffEstimation( ...
        cfsResPop(1).dnsNo,cfsResPop(1).dnsMw,cfsResPop(1).lineTripped,cp );

    %% Collect the obtained results
    results.dnsMode = dnsMode(cp);
    if isfield(cfsResPop,'dnsCutoffMW')
        results.dnsCutoffMW = cfsResPop(1).dnsCutoffMW;
    end
    results.fitness       = fitness;                        % the fitness of the population
    results.obj1          = obj;                            % the objective value of the population
    results.pop           = pop;                            % the population at last iteration
    results.bestSolution  = pop(1,:);                       % the best solution in the population
    results.data          = data;                           % save the updated data
    results.branch        = data.branch;                    % the new branch topology including the offline lines
    results.branchWOL     = data.branchWOL;                 % the new branch topology excluding the offline lines
    results.showBran      = newBranches;                    % the obtained branches for upgrade/build, for the best solution
    results.costEP        = costEP;                         % the cost of the expansion planning (costs for upgrade/build), for the best solution
    results.dnsNo         = cfsResPop(1).dnsNo;             % the DNS (normalized), for the best solution
    results.dnsMw         = cfsResPop(1).dnsMw;             % the DNS (in MW), for the best solution
    results.lineTripped   = cfsResPop(1).lineTripped;       % the line tipped, for the best solution
    results.Risk          = cfsResPop(1).Risk;              % the cascading failure risk 
    results.riskDiff      = cfsResPop(1).riskDiff;          % the risk difference
    results.lineDNSList   = cfsResPop(1).lineDNSList;       % the line impact to DNS importance list
    results.lineFreList   = cfsResPop(1).lineFreList;       % the overload frequency importance list
    if isfield(cfsResPop,'branchProfile')
        results.branchProfile = cfsResPop(1).branchProfile;
    end
    if cp.symMod == "AC"
    results.busUnderOccur = cfsResPop(1).busUnderOccur;     % the bus under-voltage
    results.busOverOccur  = cfsResPop(1).busOverOccur;      % the bus over-voltage
    results.busUnderList  = cfsResPop(1).busUnderList;      % the buses ranked according to under-voltage occurrences
    results.busOverList   = cfsResPop(1).busOverList;       % the buses ranked according to over-voltage occurrences
    end
    results.stageTotal    = cfsResPop(1).stageTotal;        % cascading stages
    results.wos           = cfsResPop(1).wos;               % the worst cascade: largest number of stages
    results.wds           = cfsResPop(1).wds;               % the worst cascade: highest DNS
    results.disDiff       = disDiff;                        % the difference between the distributions
    results.dnsMetrics    = dnsMetrics;                     % DNS mean, CVaR and distance metrics
    results.progres       = progres;                        % optimization progres

    riskSettings = epRiskSettings(cp);
    if strcmp(riskSettings.policy,'mean-cvar')
        results.epRisk = cfsResPop(1).epRisk;
        if ~results.epRisk.targetMet
            warning('Cascades:NoFeasibleEPRiskPlan', ...
                ['The optimizer did not find a plan meeting both mean-DNS and CVaR targets. ' ...
                 'The returned plan has the smallest sampled feasibility-first score.'])
        end
    end

end
