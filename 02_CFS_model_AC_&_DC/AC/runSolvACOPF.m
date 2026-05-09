function [ resultsInitial ] = runSolvACOPF( mpcInitial, opfS, pfS, opfSolver )
% RUNSOLVACOPF checks among a lost of possible solvers if they are
% available. From the available list runs all of them if there is
% non-convergence. It begins with the solver selected in the cfsAC.

% Inputs:
% mpcIsland         the mpc data structure of the current island
% opfS              the selected OPF solver
% pfS               the selected PF solver
% opfSolver         the OPF solver settings

% Outputs:          
% resultsInitial    the results from the AC OPF

%% History of changes/modifications/upgrades
% When              % Who               % What
% 07.01.2020        B. Gjorgiev         Created

    %% Potential list of solvers
    solverPos = {'mips', 'fmincon', 'ipopt', 'knitro', 'minopf', 'tralmopf'};
    % Check if the selected solver is not on the list, if not add it
    if ~any(strcmp(solverPos,opfS))
        solverPos = [solverPos, opfS];
    end

    % Check which of the solvers on the potential list is available on the
    % current computing machine / computer / cluster
    solverSet    = cell(1,length(solverPos));
    solverSet{1} = solverPos{1};
    for i = 2 : length(solverPos)
        if have_fcn(solverPos{i})
            solverSet{i} = solverPos{i};
        end
    end

    % Clear the un-available solver form the list
    solverSet(cellfun('isempty',solverSet)) = [];

    % Check if the selected solver is available
    if ~any(strcmp(solverSet,opfS))
        disp('NOTE: The selected AC OPF solver is not available! Another will be selected.')
    end

    %% Run AC OPF
    if any(strcmp(solverSet,opfS))
        resultsInitial = MPTool.runOPF(mpcInitial, mpoption(opfSolver,'VERBOSE', 0, 'OUT_ALL',0));
        if ~resultsInitial.success
            solverSet(strcmp(solverSet,opfS)) = [];
            for i = 1 : length(solverSet)
                opfSolver = mpoption(opfSolver, 'opf.ac.solver', solverSet{i}, 'pf.alg', pfS);
                resultsInitial = MPTool.runOPF(mpcInitial, mpoption(opfSolver,'VERBOSE', 0, 'OUT_ALL',0));
                if resultsInitial.success,  break;  end
            end
        end
    else
        for i = 1 : length(solverSet)
            opfSolver = mpoption(opfSolver, 'opf.ac.solver', solverSet{i}, 'pf.alg', pfS);
            resultsInitial = MPTool.runOPF(mpcInitial, mpoption(opfSolver,'VERBOSE', 0, 'OUT_ALL',0));
            if resultsInitial.success,  break;  end
        end
    end
end