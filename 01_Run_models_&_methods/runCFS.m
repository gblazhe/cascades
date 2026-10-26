function [ cfsResults ] = runCFS( data, cp, ~ )
% RUNCFS executes the Cascading Failure Simulation (CFS) simulations for 
% all of the selected simulation hours and contingencies. After the CFS are
% performed with the selected CFS model, the obtained results are processed
% and stored into a results data structure.

% Inputs:
% data          a data structure containing all of the power system data
% cp            a data structure containing all of the control parameters
% nargin        a Number of function input arguments

% Outputs:      
% cfsResults    a data structure containing all relevant results from the CFS

%% History of changes/modifications/upgrades
% When              % Who               % What
% 00.00.2018        B.Gjorgiev          Created
% 30.07.2026        B.Gjorgiev          Reserved figure numbers between iterations (assisted by Codex, Sol 5.6)
% 25.10.2026        B.Gjorgiev          Checked reference DNS mode before simulation (assisted by Codex, Astra 6.0)

    %% CFS status/parameter check
    cp = checkDNSReference(cp);
    % Necessity to run the CFS model 
    if isfield(cp,'selMethod') && cp.selMethod == 3; cfsResults = [];  return;  end
    
    % Parallelization in the first usage of the CFS model
    if nargin == 2 && cp.parall == 3,  parall = 2;  else, parall = cp.parall;  end
    
    % Display begin statement
    if nargin == 2,  strMod = tic; disp(' '),  end
    
    % Get figure counter
    if isfield(cp, 'iter'), counter = cp.iter; else, counter = 1; end
    
    % Remove database connector to avoid Matlab warnings
    if isfield(cp, 'conn'),  cp = rmfield(cp, 'conn');  end
    
    %% Initialize parameters
    % Input parameters
    nH             = cp.nH;             % number of simulation hours
    simHours       = cp.simHours;       % the simulation hours
    contBranchList = cp.contBranchList; % the selected line contingencies
    contGenList    = cp.contGenList;    % the selected generator contingencies
    contGenListDer = cp.contGenListDer; % the selected generator derated contingencies
    symMod         = cp.symMod;         % simulation model
    dispRe         = cp.dispRe;         % display results

    %% Select Cascading Failure Simulation (CFS) model
    switch symMod
        case 'AC'
            cfs = @cfsAC;    % AC cascading failure simulation model
        case 'DC'
            cfs = @cfsDC;    % DC cascading failure simulation model
        case 'ACsto'
            cfs = @cfsACsto; % ACsto cascading failure simulation model
        otherwise
            error('ERROR: The selected method, "%s", is nonexistant! Select between AC, DC, and ACsto!',symMod)
    end
    
    %% %%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
    %         RUN CASCADING FAILURE SIMULATIONS
    %%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
    % Set zero / empty cell arrays
    cfsRes = cell(1,nH); % the accumulated results over all simulation hours
    
    if parall == 2 % with parallelization
        % Start parpool if is not already running
        if isempty(gcp('nocreate')),  parpool(feature('numcores'));  end
        % Turn off the warning on all workers
        pctRunOnAll warning('off','MATLAB:nearlySingularMatrix')
        pctRunOnAll warning('off','MATLAB:SingularMatrix')
        parfor i = 1 : nH
            %% Read / Define parameters
            % Hours
            hr = simHours(i); % choose hour from list of pre-selected hours

            % Selected contingencies at hour "hr"
            contBranchListHr = contBranchList{i};
            contGenListHr = contGenList{i};
            contGenListDerHr = contGenListDer{i};

            %% Store the results from each simulation hour
            [ cfsResHr ] = cfs( data, cp, contBranchListHr, contGenListHr, contGenListDerHr, hr );

            %% Store the results from each simulation hour
            cfsRes{i} = cfsResHr;

        end
    else % without parallelization
        for i = 1 : nH
            %% Read / Define parameters
            % Hours
            hr = simHours(i); % choose hour for list of pre-selected hours

            % Selected contingencies at hour "hr"
            contBranchListHr = contBranchList{i};
            contGenListHr = contGenList{i};
            contGenListDerHr = contGenListDer{i};

            %% Cascade Simulation
            [ cfsResHr ] = cfs( data, cp, contBranchListHr, contGenListHr, contGenListDerHr, hr );

            %% Store the results from each simulation hour
            cfsRes{i} = cfsResHr;

        end
    end
    
    %% %%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
    %          PROCESS SIMULATION RESULTS
    %%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
    [ cfsResults ] = processCFSresults( data, cp, cfsRes );

    %% Display results after cascading simulations are performed
    if dispRe, PRINT( cfsResults, data, cp, 0, 5*counter-3 );  end
    
    %% Display end statement
    if nargin == 2,  disp(' '); disp(['The execution of the Cascading Failure Simulation model ended in ', num2str(toc(strMod)),' (s).']),  end
end
