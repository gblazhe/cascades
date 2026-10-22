function [ results ] = runJaya( data, cp, fitFun, randPop, proOut )
% RUNJAYA runs the Jaya optimizers. The script contains all of the
% operators used in the algorithm:
% (1) Cretae random population
% (2) Run the fitenss function
% (3) Update population
% (4) Trim the population
% (5) Replacement: a) regular Jaya replacement; b) advanced replacement

% NOTE! Before using the Jaya read the instruction provided below and 
% carefully select the algorithm parameters. 

% Inputs:
% data          a data structure containing all of the power system data
% cp            a data structure containing all of the control parameters
% fitFun        function handle connected to the selected fitness function 
% randPop       function handle connected to the function creating a random
%               population of potential solutions for the selected method
% proOut        function handle connected to the function creating the
%               output/results data structure for the selected method

% Outputs:      
% results       a data structure containing all relevant results obtained 
%               after Jaya is used for any of the methods

%% History of changes/modifications/upgrades
% When              % Who               % What
% 00.03.2019        B.Gjorgiev          Created
% 29.07.2026        B.Gjorgiev          Added vulnerability population repair
% 22.10.2026        B.Gjorgiev          Respected disabled result display (assisted by Codex, Astra 6.0)

    %% Initilize parameters   
    popsize    = cp.popsize;    % the size of the population
    niter      = cp.niter;      % number of iterations
    
    %%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
    %   Jaya
    %%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
    %% Select replacement procedure
    % (1) Clasical - the default Jaya replacement operator
    % (2) Elitistic with a replacement tehnique for repeating chromosomes
    %     in the final populationv(Recommended!)
    replaType = 2;
    
    %% Create population of randomly selected new lines to be built
    [ pop ] = randPop( cp );
    if cp.selMethod == 3
        pop = repairSVPopulation(pop,numel(cp.idxBrMD));
    end

    %% Calculate the objective function value (difference between CCDFs) and constraints
    [ obj, co, cfsResPop ] = fitFun( data, pop, cp );

    %% Fitness function evaluation
    fitness = obj + co;

    %% Initiate optimization
    it = 1; %counter
    while it <= niter

        disp(['Iteration Number: ',num2str(it)])

        %% Update the population
        [ popNew ] = updatepopulation( pop, fitness );

        %% Check for decision variables boundry violation
        [ popNew ] = trimr( popNew, cp );

        %% Calculate the objective function value (difference between CCDFs) and constraints
        [ objNew, coNew, cfsResPopNew ] = fitFun( data, popNew, cp );

        %% Fitness function evaluation
        fitnessNew = objNew + coNew;
        
        %% Replacement (Survival)
        switch replaType
            case 1
                % Default Jaya replacement operator
                [ pop, fitness, obj, cfsResPop ] = clReplaceJa( popsize, pop, fitness, obj, ...
                    cfsResPop, popNew, fitnessNew, objNew, cfsResPopNew );
            case 2
                % Elitistic with a replacement tehnique for repeating solutions
                [ pop, fitness, obj, cfsResPop ] = elReplaceRe( popsize, pop, fitness, obj, ...
                    cfsResPop, popNew, fitnessNew, objNew, cfsResPopNew );
        end

        %% Progres of objective value   
        progres.minc(it)    = min(fitness);
        progres.meanc(it)   = mean(fitness);
        progres.FitIter(it) = fitness(1);

        %% Display the progress of the best solution
        if cp.dispRe ~= 0
            figure(101)
            plot(1:it, progres.minc(1:it), '*')
            xlabel('Iterations'); ylabel('Fitness');
            drawnow
        end

        %% Increase counter
        it = it + 1;

    end
    
    %% Sort the population when clReplaceJa.m is used
    % This step is performed becouse after the survival step the population is
    % not ordered and thus the first solution may not be the best solution!
    if replaType == 1      
        [fitness, ind] = sort(fitness); 
        pop            = pop(ind,:);
        obj            = obj(ind);
        cfsResPop      = cfsResPop(ind);
    end
    
    %% Process the output
    [ results ] = proOut( data, cp, pop, fitness, obj, cfsResPop, progres );
    
end
