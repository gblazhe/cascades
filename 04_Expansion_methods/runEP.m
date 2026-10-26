function [ epResults ] = runEP( data, cp, cfsResults, fitFun, randPop )
% RUNEP executes the selected expansion planning method.

% Inputs:
% data          a data structure containing all of the power system data
% cp            a data structure containing all of the control parameters
% cfsResPop     a data structure containing the CFS results from the initial run of the CFS model
% fitFun        an object connected to the selected fitness function (optimization based EP)
% randPop       an object connected to the function creating a random
%               population of potential solutions (optimization based EP)

% Outputs:      
% epResPop      a data structure containing all relevant results obtained with the selected EP             

%% History of changes/modifications/upgrades
% When              % Who               % What
% 00.03.2019        B.Gjorgiev          Created
% 30.07.2026        B.Gjorgiev          Reserved figure numbers between iterations (assisted by Codex, Sol 5.6)
% 25.10.2026        B.Gjorgiev          Checked reference and initial-result DNS modes (assisted by Codex, Astra 6.0)

    %% Get figure counter
    cp = checkDNSReference(cp);
    checkDNSResult(cp,cfsResults);
    if isfield(cp, 'iter'), counter = cp.iter; else, counter = 1; end
    
    %% Select Cascading Failure Simulation (CFS) model
    switch cp.expMethod
        case 1
            ep = @runEPopti; % Optimization based expansion planning routine
            
            disp(' ')
            disp('*The optimization based expansion planning method is used.')
                
        case 2
            ep = @runEPlist; % Importance list based expansion planning routine
            
            disp(' ')
            disp('*The importance list based expansion planning method is used.')
    end

    %% Run expansion planning
    [ epResults ] = ep( data, cp, cfsResults, fitFun, randPop );
    epResults.dnsMode = dnsMode(cp);

    %% Print results after expansion planning is performed
    if cp.dispRe,  PRINT( epResults, data, cp, cp.selMethod, 5*counter-1 ),  end
