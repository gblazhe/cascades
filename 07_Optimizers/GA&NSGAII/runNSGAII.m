function [ results ] = runNSGAII( data, cp, fitFun, randPop, proOut )
% RUNNSGAII runs the Non-dominated Sorting GA II (NSGAII) optimization tool.
% It consists of several selection and reproduction strategies and operators.
% It consists of the following operators:
% (1)  Create random population
% (2)  Run the fitness function
% (3)  Run non-dominated sorting
% (4)  Run crowding distance
% (5)  Perform selection: a) Tournament; b) Rank selection
% (6)  Reproduction strategy: a) Create portions; b) Create all
% (7)  Reproduction operators: Crossover and Mutation
% (8)  Crossover: a) BLX-rand; b) Two-point crossover
% (9)  Mutation: a) Random-point; b) Non-uniform; c) New solution at random
% (10) Combine parent and offspring population
% (11) Elitist replacement
% (12) Fuzzy selection method for obtaining the BCS

% NOTE! Before using the NSGAII read the instruction provided below and 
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
% 00.03.2019        B.Gjorgiev          Created / Updated based on previous version, created 2012/2013.
% 22.10.2026        B.Gjorgiev          Respected disabled result display (assisted by Codex, Astra 6.0)
% 27.11.2026        B.Gjorgiev          Supported calibration with only a DNS objective (assisted by Codex, Astra 6.0)

    %% Initialize parameters
    popsize = cp.popsize;    % the size of the population
    niter   = cp.niter;      % number of iterations
    axTitle = cp.axTitle;    % axes titles
    
    %%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
    %   NSGAII
    %%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
    %% Select NSGAII parameters
    tSize = 2;          % tournament size
    cross_point = 0.5;  % crossover points
    cross_rate = 0.9;   % crossover rate
    mutr_max = 0.3;     % begin mutation rate
    mutr_min = 0.1;     % end mutation rate
    mutpop = 0.7;       % percentile of the population to be mutated
    bet = 2;            % non-uniform mutation factor
    
    % Two selection operators are available:
    %   (1) Tournament selection (Recommended!)
    %   (2) Rank selection
    selecType = 1;
    
    % Two reproduction strategies are available:
    %   (1) cmReproCl - performs crossover and mutation such that one 
    %       portion of the population is created by crossover and the 
    %       other by mutation.
    %   (2) cmReproAl - performs crossover and mutation independently.  
    reproType = 2;
    
    % Two crossover operators are available:
    %   (1) BLX-rand
    %   (2) Two-point
    crossType = 1;
    
    % Three mutation operators are available:
    %   (1) Random-point
    %   (2) Non-uniform
    %   (3) New solution at random
    mutatType = 2;
    
    % NOTE! 
    % (1) When you select the cmReproCl reproduction procedure:
    %     * Select cross_point in the range 0.4-0.8
    %     * Select cross_rate in the range 0.7-0.9
    %     * Select mutr_max [0.2-0.1] and mutr_min [0.1-0.05]
    %     * In this case mutpop is automatically set to 1
    % (2) When you select the cmReproAl reproduction procedure:
    %     * Select cross_point in the range 0.4-0.8
    %     * Select cross_rate in the range 0.7-1
    %     * Select mutpop in the range 0.5-1 and for the third 
    %       mutation operator ((3) New solution at random ) select low
    %       mutpop [0.1-0.3]. In case of (3) the mutr_max and mutr_min 
    %       are not used
    
    % Best settings: selecType = 1; reproType = 2; crossType = 1; mutatType = 1;
    % tSize = 2; cross_point = 0.5; cross_rate = 0.7; mutr_max = 0.1; mutr_min = 0.1;
    % mutpop = 1;
    
    % NOTE! 
    % Experimentation is strongly encouraged!

    %% Create population of randomly selected new lines to be built
    [ pop ] = randPop( cp );

    %% Evaluate initial fitness
    [ obj, coFe, cfsResPop ] = fitFun( data, pop, cp );

    %% Run non-dominated sorting
    [ fitness, F ] = ndSort( popsize, obj, coFe );

    %% Run crowding distance
    [ fitness ] = crdDist( fitness, F );

    %% Initiate optimization
    it = 1; %counter
    while it <= niter
        %% Display iterations
        disp(['Iteration Number: ',num2str(it)])

        %% Selection
        switch selecType
            case 1
                % Tournament selection
                [ ma, pa ] = tuSelectionMO( fitness, popsize, tSize );                
            case 2
                 % Rank selection
                [ ma, pa ] = raSelection( fitness, popsize, tSize );
        end
        
        %% Reproduction        
        switch reproType
            case 1
                % Strategy (1)
                [ popNew ] = cmReproCl( pop, popsize, ma, pa, cross_rate, cross_point, ...
                    mutr_max, mutr_min, mutpop, bet, it, crossType, mutatType, randPop, data, cp );
            case 2
                % Strategy (2)                
                [ popNew ] = cmReproAl( pop, popsize, ma, pa, cross_rate, cross_point, ...
                    mutr_max, mutr_min, mutpop, bet, it, crossType, mutatType, randPop, data, cp );
        end
        
        %% Evaluate fitness of new population
        [ objNew, coFeNew, cfsResPopNew ] = fitFun( data, popNew, cp );

        %% Combine parent and offspring population
        popAll       = [pop;  popNew];            %population
        objAll       = [obj;  objNew];            %objective values
        coFeAll      = [coFe; coFeNew];           %constraint and feasibility values [constraint feasibility]
        cfsResPopAll = [cfsResPop; cfsResPopNew]; %cfs results structure

        %% Run non-dominated sorting of the combined population
        [ fitnessAll, FAll ] = ndSort( popsize*2, objAll, coFeAll );

        %% Run crowding distance of the combined population
        [ fitnessAll ] = crdDist( fitnessAll, FAll );

        %% Replacement - Elitist
        [ pop, fitness, obj, coFe, cfsResPop ] = elReplace( popsize, ...
            popAll, fitnessAll, objAll, coFeAll, cfsResPopAll  );

        %% Fuzzy selection method for obtaining the BCS
        [ BCS, objBCS, ~ ] = fuzzyBCS( pop(fitness(fitness(:,size(fitness,2)-1)==1,1),:), ...
            length(fitness(fitness(:,size(fitness,2)-1)==1,1)), obj(fitness(fitness(:,size(fitness,2)-1)==1,1),:) );

        %% Show the progres of the optimization at each iteration
        if cp.dispRe ~= 0 && size(obj,2) > 1
            figure(101)
            plot(obj(:,1), obj(:,2), 'o')
            xlabel(axTitle{1}); ylabel(axTitle{2});
            drawnow
        end

        %% Store the progres
        progres.storeBCS(it,:)    = BCS(1,:);
        progres.storeobjBCS(it,:) = objBCS(1,:);
        progres.storeBestObj1(it) = min(objBCS(:,1));
        if size(objBCS,2) > 1
            progres.storeBestObj2(it) = min(objBCS(:,2));
        end

        %% Increase counter
        it = it + 1;

    end
    
    %% Process the output
    [ results ] = proOut( data, cp, pop, fitness, obj, cfsResPop, progres );          
    
end
