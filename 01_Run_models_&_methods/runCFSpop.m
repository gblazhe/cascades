function [ cfsResPop ] = runCFSpop( data, pop, cp )
% RUNCFSPOP runs the selected CFS model for a population of possible 
% solutions. It is used for the Expansion planning, CFS Model Calibration 
% and Max DNS Search. The only difference between the methods is the
% updating of the data, i.e. each method has its own procedure, which is
% implemented in updateDataPop.m.
% Two calculation methods are available: parallel and regular

% Inputs:
% data          a data structure containing all of the power system data
% cp            a data structure containing all of the control parameters
% pop           [popsize x Nvar] a population of possible solutions for the selected method

% Outputs:      
% cfsResPop     a data structure containing the CFS results for each solution from the population

%% History of changes/modifications/upgrades
% When              % Who               % What
% 00.04.2019        B.Gjorgiev          Created

    %% Initialize parameters
    popsize       = cp.popsize;   % the population size
    parall        = cp.parall;    % parallelization selection
    % Correct parameters
    cp.dispRe     = 0;            % do not display results during the evaluation of each solution
    cp.saveRef.DL = 0;            % do not save reference data during the evaluation of each solution

    %% Calculate the objective function for all solutions
    cfsResPop = cell(1,popsize);
    
    if parall == 3 % with parallelization
        % Start parpool if is not already running
        if isempty(gcp('nocreate')),  parpool(feature('numcores'));  end
        % Turn off the warning on all workers
        pctRunOnAll warning('off','MATLAB:nearlySingularMatrix')
        pctRunOnAll warning('off','MATLAB:SingularMatrix')
        parfor i = 1 : popsize

            %% Generate the system adaptation for the the solution "i" from the population
            [ dataAd, cpAd ] = updateDataPop( data, cp, pop, i );
            
            %% Initiate simulations
            [ cfsResults ] = runCFS( dataAd, cpAd, [] );

            %% Save cascading parameters
            cfsResPop{i} = cfsResults;

        end
    else % with no parallelization
        for i = 1 : popsize

            disp(['At solution ',num2str(i)])

            %% Generate the system adaptation for the the solution "i" from the population
            [ dataAd, cpAd ] = updateDataPop( data, cp, pop, i );
            
            %% Initiate simulations
            [ cfsResults ] = runCFS( dataAd, cpAd, [] );

            %% Save cascading parameters
            cfsResPop{i} = cfsResults;

        end
    end
    
    %% Post-processing of the cascading simulation results
    % Create a data structure form the array of cells
    cfsResPop = cat(1,cfsResPop{:});
   
end