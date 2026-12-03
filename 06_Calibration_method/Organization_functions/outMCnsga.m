function [ results ] = outMCnsga( data, ip, pop, fitness, obj, cfsResPop, progres )
% OUTMCNSGA creates the results data structure when the NSGAII optimizer is
% used for the CFS model calibration.

% Inputs:
% data          a data structure containing all of the power system data
% ip            a data structure containing all of the input parameters
% pop           [popsize x Nvar] a population of possible solutions for the MC method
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
% 00.05.2019        B.Gjorgiev          Created
% 29.07.2026        B.Gjorgiev          Preserved result cells and DNS metrics
% 22.10.2026        B.Gjorgiev          Saved the selected calibration ratings (assisted by Codex, Astra 6.0)
% 25.10.2026        B.Gjorgiev          Recorded the selected DNS mode (assisted by Codex, Astra 6.0)
% 30.11.2026        B.Gjorgiev          Retained the event DNS reporting cutoff (assisted by Codex, Astra 6.0)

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
    if ip.symMod == "AC"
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
    if ip.symMod == "AC"
    busUnderOccurND = busUnderOccurPop(ndSol);
    busOverOccurND  = busOverOccurPop(ndSol);
    busUnderListND  = busUnderListPop(ndSol);
    busOverListND   = busOverListPop(ndSol);
    end
    stageTotalND    = stageTotalPop(ndSol);
    wosND           = wosPop(ndSol);
    wdsND           = wdsPop(ndSol);
    
    %% Fuzzy selection method for obtaining the BCS
    [ BCS, objBCS, posBCS ] = fuzzyBCS( popND, size(popND,1), objND );

    %% Calculate the difference of the CCDFs for the BCS
    [ disDiff, dnsMetrics ] = diffEstimation( dnsNoND{posBCS(1)}, dnsMwND{posBCS(1)}, lineTrippedND{posBCS(1)}, ip );

    %% Collect the obtained results
    data = applyCalibrationRatings(data,ip,BCS(1,:));
    % General results
    results.fitness       = fitness;                  % the fitness matrix (objectives, constraint values, crowding distance)
    results.obj           = obj;                      % the objective values, first column is the security, second column is the costs
    results.objND         = objND;                    % the objective values, only the non-dominated solutions
    results.pop           = pop;                      % the population at the last iteration
    results.popND         = popND;                    % the population, only the non-dominated solutions
    results.BCS           = BCS;                      % the best compromise solution (BCS)
    results.objBCS        = objBCS;                   % the objective values of the BCS
    results.posBCS        = posBCS;                   % the position of the BCS in the population of non-dominated solutions
    results.data          = data;                     % save the updated data
    % Non-dominated solutions
    results.dnsMode       = dnsMode(ip);
    if isfield(cfsResPop,'dnsCutoffMW')
        results.dnsCutoffMW = cfsResPop(ndSol(posBCS(1))).dnsCutoffMW;
    end
    results.dnsNoND       = dnsNoND;                  % the DNS (normalized), for all non-dominated solutions
    results.dnsMwND       = dnsMwND;                  % the DNS (in MW), for all non-dominated solutions
    results.lineTrippedND = lineTrippedND;            % the line tipped, for all non-dominated solutions
    results.RiskND        = RiskND;                         % the cascading failure risk, for all non-dominated solutions
    results.riskDiffND    = riskDiffND;                     % the risk difference, for the BCS
    results.stageTotalND  = stageTotalND;             % cascading stages, for all non-dominated solutions
    results.wosND         = wosND;                    % the worst cascade: largest number of stages, for all non-dominated solutions
    results.wdsND         = wdsND;                    % the worst cascade: highest DNS, for all non-dominated solutions
    % BCS solutions
    results.dnsNo         = dnsNoND{posBCS(1)};       % the DNS (normalized), for the BCS
    results.dnsMw         = dnsMwND{posBCS(1)};       % the DNS (in MW), for the BCS
    results.lineTripped   = lineTrippedND{posBCS(1)}; % the line tipped, for the BCS
    results.Risk          = RiskND(posBCS(1));              % the cascading failure risk, for the BCS
    results.riskDiff      = riskDiffND{posBCS(1)};          % the risk difference, for the BCS
    results.lineDNSListND = lineDNSListND;            % the line impact on DNS importance list, for all non-dominated solutions
    results.lineFreListND = lineFreListND;            % the overload frequency importance list, all non-dominated solutions
    results.lineDNSList   = lineDNSListND{posBCS(1)}; % the line impact on DNS importance list, for the BCS
    results.lineFreList   = lineFreListND{posBCS(1)}; % the overload frequency importance list, for the BCS
    if ip.symMod == "AC"
    results.busUnderOccur = busUnderOccurND{posBCS(1)};     % the bus under-voltage, for the BCS
    results.busOverOccur  = busOverOccurND{posBCS(1)};      % the bus over-voltage, for the BCS
    results.busUnderList  = busUnderListND{posBCS(1)};      % the buses ranked according to under-voltage occurrences
    results.busOverList   = busOverListND{posBCS(1)};       % the buses ranked according to over-voltage occurrences
    end
    results.stageTotal    = stageTotalND{posBCS(1)};  % cascading stages, for the BCS
    results.wos           = wosND(posBCS(1));         % the worst cascade: largest number of stages, for the BCS
    results.wds           = wdsND(posBCS(1));         % the worst cascade: highest DNS, for the BCS    
    % Progress
    results.disDiff       = disDiff;                  % the difference (distance) between the distributions, for the BCS
    results.dnsMetrics    = dnsMetrics;               % DNS mean, CVaR and distance metrics
    results.progres       = progres;                  % optimization progres
    
end
