function [ results ] = outMCgj( data, ip, pop, fitness, obj, cfsResPop, progres )
%OUTEPGJ creates the results data structure when GA and Jaya optimizers are
% used for the CFS model calibration.

% Inputs:
% data          a data structure containing all of the power system data
% ip            a data structure containing all of the input parameters
% pop           [popsize x Nvar] a population of possible solutions for the MC method
% fitness       [popsize x 1] vector containing the fitness value of each solution
% obj           [popsize x 1] vector containing the objective value of each solution
% cfsResPop     a data structure containing the CFS results for each solution from the population
% progres       a data structure containing the info about the progress of the solutions through the iterations

% Outputs:      
% results       a data structure containing all relevant results obtained 
%               with the Importance List based expansion planning  

%% History of changes/modifications/upgrades
% When              % Who               % What
% 00.05.2019        B.Gjorgiev          Created
% 29.07.2026        B.Gjorgiev          Stored DNS distribution metrics and supported DC output
% 22.10.2026        B.Gjorgiev          Saved the selected calibration ratings (assisted by Codex, Astra 6.0)
% 25.10.2026        B.Gjorgiev          Recorded the selected DNS mode (assisted by Codex, Astra 6.0)
% 30.11.2026        B.Gjorgiev          Retained the event DNS reporting cutoff (assisted by Codex, Astra 6.0)

    %% Calculate the difference of the CCDFs for the best solution
    [ disDiff, dnsMetrics ] = diffEstimation( cfsResPop(1).dnsNo, cfsResPop(1).dnsMw, cfsResPop(1).lineTripped, ip );

    %% Collect the obtained results
    data = applyCalibrationRatings(data,ip,pop(1,:));
    results.fitness       = fitness;                        % the fitness of the population
    results.obj           = obj;                            % the objective value of the population
    results.pop           = pop;                            % the population at last iteration
    results.bestSolution  = pop(1,:);                       % the best solution in the population
    results.data          = data;                           % save the updated data
    results.dnsMode       = dnsMode(ip);
    if isfield(cfsResPop,'dnsCutoffMW')
        results.dnsCutoffMW = cfsResPop(1).dnsCutoffMW;
    end
    results.dnsNo         = cfsResPop(1).dnsNo;             % the DNS, for the best solution
    results.dnsMw         = cfsResPop(1).dnsMw;             % the DNS, for the best solution
    results.lineTripped   = cfsResPop(1).lineTripped;       % the line tipped, for the best solution
    results.Risk          = cfsResPop(1).Risk;              % the cascading failure risk 
    results.riskDiff      = cfsResPop(1).riskDiff;          % the risk difference  
    results.lineDNSList   = cfsResPop(1).lineDNSList;       % the line impact on DNS importance list
    results.lineFreList   = cfsResPop(1).lineFreList;       % the overload frequency importance list
    if ip.symMod == "AC"
    results.busUnderOccur = cfsResPop(1).busUnderOccur;     % the bus under-voltage
    results.busOverOccur  = cfsResPop(1).busOverOccur;      % the bus over-voltage
    results.busUnderList  = cfsResPop(1).busUnderList;      % the buses ranked according to under-voltage occurrences
    results.busOverList   = cfsResPop(1).busOverList;       % the buses ranked according to over-voltage occurrences
    end
    results.stageTotal    = cfsResPop(1).stageTotal;        % the cascading stages
    results.wos           = cfsResPop(1).wos;               % the worst cascade: largest number of stages
    results.wds           = cfsResPop(1).wds;               % the worst cascade: highest DNS
    results.disDiff       = disDiff;                        % the difference (distance) between the distributions
    results.dnsMetrics    = dnsMetrics;                     % DNS mean, CVaR and distance metrics
    results.progres       = progres;                        % optimization progres

end
