function [ mcResults ] = runMC( data, cp, ~, fitFun, randPop )
% RUNMC performs calibration of the cascading failure model by minimizing
% the difference between the statistics of the real and simulated cascades.
% Multiple options are available: single objective by selecting GA and Jaya
% and multi-objective by selecting NSGAII. When single objective
% optimization is performed, the method minimizes the difference between 
% the reference and simulations based on DNS distributions. When
% multi-objective optimization is performed, an additional function is
% added, i.e., the difference between the reference and the simulation 
% based line outage occurrences distributions. Two types of optimization 
% variables are possible:
% (1) the line rating: which can be a single line rating for all lines and
% transformers; and multiple line ratings assigned according to the voltage 
% levels of the components (the ratings of the transformers are related to 
% the higher voltage). There will be line ratings as many as voltage levels 
% in the system, except when there are no components connected to the 
% secondary side of all of the transformers in the system.
% (2) the line failure probability. A single probability is assigned for
% all lines and transformers in the system.

% Inputs:
% data          a data structure containing all of the power system data
% cp            a data structure containing all of the input parameters
% fitFun        an object connected to the selected fitness function (optimization based EP)
% randPop       an object connected to the function, creating a random
%               population of potential solutions

% Outputs:      
% mcResults     a data structure containing all relevant results obtained 
%               with the CFS model calibration method

%% History of changes/modifications/upgrades
% When              % Who               % What
% 00.04.2019        B.Gjorgiev          Created
% 29.07.2026        B.Gjorgiev          Honored the result-display setting
% 25.10.2026        B.Gjorgiev          Checked reference DNS mode before calibration (assisted by Codex, Astra 6.0)

    %% Select optimization algorithm (SOA)
    cp = checkDNSReference(cp);
    switch cp.SOA 
        case 'GA' % Select GA

            % The GA optimizer
            optim  = @runGA;
            % Output structure
            proOut = @outMCgj;
            
        case 'Jaya' % Select Jaya

            % Run Jaya
            optim  = @runJaya;
            % Output structure
            proOut = @outMCgj;
            
        case 'NSGAII' % Select NSGAII

            % Run NSGAII
            optim  = @runNSGAII;
            % Output structure
            proOut = @outMCnsga;

    end
    
    %% Run the model calibration
    [ mcResults ] = optim( data, cp, fitFun, randPop, proOut );
    mcResults.dnsMode = dnsMode(cp);
    
    %% Print calibration results when requested
    if cp.dispRe,  PRINT( mcResults, data, cp, cp.selMethod, 4 ),  end
    
end
