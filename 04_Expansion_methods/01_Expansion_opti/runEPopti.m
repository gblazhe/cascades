function [ results ] = runEPopti(  data, cp, cfsResults, fitFun, randPop )
%EXPANDOPTI is the main function from where the optimization-based expansion 
%planning is lunched. Three optimization tehniques exists: GA and Jaya for 
%single objective optimization and NSGAII for multi-objective optimization.

% The goal of the optimization based expansion planning is to maximize the
% security by maximizing the difference between the CCDF of a reference
% security and the system current security max{CCDFreference-CCDFcurrent}.
% However if reference (target) security does not exist (or not of interest), 
% i.e. the algorithm will maximize the security within a given budget or
% maximum number of upgrades and new lines/transformer.  

% If the costs of brunch build/upgrade are available the problem can be
% solved as multi-objective problem consisting of the objectives (security 
% and expansion costs). For that purpose we use the NSGAII algorithm, which 
% creates a Pareto front solutions between competitive objectives and is 
% capable to determine the best compromise solution (BCS).
% If budget is assigned one can use GA or Jaya and solve the problem as a
% single objective, where the goal of the optimizer is to find the best
% security within the given budget and/or maximum number of builds/upgrades.

% CREATESYSTEM is the main function from which the Importance List based
% expansion planning is lunched. The selection of new branches dependents on
% the rank of the lines according to two criteria: (1) line impact on DNS
% and frequency of line overload.

% Inputs:
% data          a data structure containing all of the power system data
% cp            a data structure containing all of the control parameters
% cfsResPop     a data structure containing the CFS results from the initial run of the CFS model
% fitFun        an object connected to the selected fitness function (optimization based EP)
% randPop       an object connected to the function creating a random
%               population of potential solutions (optimization based EP)

% Outputs:      
% results       a data structure containing all relevant results obtained 
%               with the Importance List based expansion planning  

%% History of changes/modifications/upgrades
% When              % Who               % What
% 00.03.2019        B.Gjorgiev          Created
% 29.07.2026        B.Gjorgiev          Added optional mean-CVaR policy

    %% Check if reference DNS data is not available
    % In case is not available, the algorithm will take the latest results
    % and create it. Thus, the optimization will try to maximize the security
    % objective with the maximum number of branches to be built/upgraded
    % or/and the allowed budget. The multi-objective optimization (NSGAII)
    % will obtain a Pareto of the security vs costs as usual.
    [ cp.Ref ] = setRef( cp, cfsResults );

    riskSettings = epRiskSettings(cp);
    if strcmp(riskSettings.policy,'mean-cvar')
        initialRisk = evaluateEPRisk(cp,cfsResults,riskSettings);
        if ~initialRisk.tailAdequate
            warning('Cascades:InsufficientEPTailSamples', ...
                ['CVaR%.4g has %.4g effective reference-tail and %.4g simulation-tail observations; ' ...
                 'cp.epRisk.minTailSamples is %d. Increase the number of simulated events before ' ...
                 'interpreting small tail-risk differences.'],100*riskSettings.cvarLevel, ...
                initialRisk.tailMassReference,initialRisk.tailMassSimulation, ...
                riskSettings.minTailSamples)
        end
    end
    
    %% Select optimization algorithm (SOA)
    switch cp.SOA 
        case 'GA' % Select GA

            % The GA optimizer
            optim  = @runGA;
            % Output structure
            proOut = @outEPgj;
            
        case 'Jaya' % Select Jaya

            % Run Jaya
            optim  = @runJaya;
            % Output structure
            proOut = @outEPgj;
            
        case 'NSGAII' % Select NSGAII

            % Run NSGAII
            optim  = @runNSGAII;
            % Output structure
            proOut = @outEPnsga;
    end
    
    %% Run the optimization
    [ results ] = optim( data, cp, fitFun, randPop, proOut );
    
end
