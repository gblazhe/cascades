function [ results ] = runGA( data, cp, fitFun, randPop, proOut )
% RUNGA runs the Genetic Algorithm (GA) optimization tool. It is an
% elitist type og GA with several options for selection and reproduction
% operators. It consists of the following operators:
% (1) Create random population
% (2) Run the fitness function
% (3) Sort the population
% (4) Perform selection: a) Tournament; b) Rank selection
% (5) Reproduction strategy: a) Create portions; b) Create all
% (6) Reproduction operators: Crossover and Mutation
% (7) Crossover: a) BLX-rand; b) Two-point crossover
% (8) Mutation: a) Random-point; b) Non-uniform; c) New solution at random
% (9) Elitist replacement

% NOTE! Before using the GA read the instruction provided below and  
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
% 00.03.2019        B.Gjorgiev          Created / Updated based on previous version, created 2009.
% 29.07.2026        B.Gjorgiev          Added vulnerability population repair

    %% Initialize parameters
    popsize    = cp.popsize;    % the size of the population
    niter      = cp.niter;      % number of iterations
    
    %%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
    %   GA
    %%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
    %% Select GA parameters
    tSize = 2;          % tournament size
    cross_point = 0.5;  % crossover points
    cross_rate = 0.7;   % crossover rate
    mutr_max = 0.3;     % begin mutation rate
    mutr_min = 0.1;     % end mutation rate
    mutpop = 0.7;       % percentile of the population to be mutated
    bet = 2;            % non-uniform coefficient
    
    % Two selection operators are available:
    %   (1) Tournament selection (Recommended!)
    %   (2) Rank selection
    selecType = 1;
    
    % Two reproduction strategies are available:
    %   (1) cmReproCl - performs crossover and mutation such that one 
    %       portion of the population is created by crossover and the 
    %       other by mutation.
    %   (2) cmReproAl - performs crossover and mutation independently.  
    reproType = 1;
    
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
    %     * Select mutpop in the range 0.5-1 and 0.2-0.3. For the third 
    %       mutation operator ((3) New solution at random ) select low
    %       mutpop [0.1-0.3]. In case of (3) the mutr_max and mutr_min 
    %       are not used
           
    % Best settings: selecType = 2; reproType = 2; crossType = 1; mutatType = 1;
    % cross_point = 0.5; cross_rate = 1; mutr_max = 0.05; mutr_min = 0.005;
    % mutpop = 0.8;
    
    % NOTE! 
    % Experimentation is strongly encouraged!
    
    %% Create population of randomly selected new lines to be built
    [ pop ] = randPop( cp );
    if cp.selMethod == 3
        pop = repairSVPopulation(pop,numel(cp.idxBrMD));
    end

    %% Calculate the objective function value (difference between CCDFs) and constraints
    [ obj, coFe, cfsResPop ] = fitFun( data, pop, cp );

    %% Fitness function evaluation
    fitness = obj + coFe;

    %% Sort the population
    [fitness,ind] = sort(fitness); % sort by fitness
    pop           = pop(ind,:);
    obj           = obj(ind);
    cfsResPop     = cfsResPop(ind);

    %% Initiate optimization
    it = 1; %counter
    while it <= niter
        %% Display iterations
        disp(['Iteration Number: ',num2str(it)])

        %% Selection
        switch selecType
            case 1
                % Tournament selection
                [ par1, par2 ] = tuSelectionSO( fitness, popsize, tSize );                
            case 2
                 % Rank selection
                [ par1, par2 ] = raSelection( fitness, popsize, tSize );
        end

        %% Reproduction        
        switch reproType
            case 1
                % Strategy (1)
                [ popNew ] = cmReproCl( pop, popsize, par1, par2, cross_rate, cross_point, ...
                    mutr_max, mutr_min, mutpop, bet, it, crossType, mutatType, randPop, data, cp );
            case 2
                % Strategy (2)                
                [ popNew ] = cmReproAl( pop, popsize, par1, par2, cross_rate, cross_point, ...
                    mutr_max, mutr_min, mutpop, bet, it, crossType, mutatType, randPop, data, cp );
        end
        if cp.selMethod == 3
            popNew = repairSVPopulation(popNew,numel(cp.idxBrMD));
        end
       
        %% Calculate the objective function value (difference between CCDFs) and constraints
        [ objNew, coFeNew, cfsResPopNew ] = fitFun( data, popNew, cp );

        %% Fitness function evaluation
        fitnessNew = objNew + coFeNew;

        %% Replacement-elitistic
        [ pop, fitness, obj, cfsResPop ] = elReplaceRe( popsize, pop, fitness, obj, ...
            cfsResPop, popNew, fitnessNew, objNew, cfsResPopNew );

        %% Progress of objective value
        progres.minc(it)    = min(fitness);
        progres.meanc(it)   = mean(fitness);
        progres.FitIter(it) = fitness(1);

        %% Display the progress of the best solution
%         figure(101)
%         plot(1:it, progres.minc(1:it), '*')
%         xlabel('Iterations'); ylabel('Fitness');
%         drawnow

        %% Increase counter
        it = it + 1;

    end

    %% Process the output
    [ results ] = proOut( data, cp, pop, fitness, obj, cfsResPop, progres );
    
end
