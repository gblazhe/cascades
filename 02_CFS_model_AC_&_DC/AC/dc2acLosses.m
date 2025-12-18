function [ mpcInitial ] = dc2acLosses( mpcInitial, ~, ~, ~, PG, QG, PMAX, PMIN, R1_POS, R2_POS, GEN_STATUS )
% DC2ACLOSSES calculates the losses difference - In case the dispatch is DC based
% It consists of two procedures:
% procedure = 1 for the procedure where the reserves stay unchanged (RECOMMENDED)
% procedure = 2 for the procedure where all dispatchable generators can participate
%               in compensating for the losses, such that if the total generation
%               (dispatch + reserves) is larger than the maximum, the reserves are
%               reduced accordingly.
% Procedure 1 is used in regular cases, while procedure 2 is used when
% there is not enough capacity from the dispatchable units

% Inputs:
% mpcIsland         the mpc data structure of the current island
% the rest          mpc structure column identifiers

% Outputs:
% mpcIsland         the mpc data structure of the current island after the procedures

%% History of changes/modifications/upgrades
% When              % Who               % What
% 00.00.2018        B. Gjorgiev         Created

    %% Initialize
    mpc_initial_temp = mpcInitial;
    
    % Turn-off warnings
    warning('off','MATLAB:nearlySingularMatrix')
    warning('off','MATLAB:SingularMatrix')
        
    %% Procedure 1
    delLos = 0.015; % likely share of losses
    if sum(mpcInitial.gen(:,PG)) + delLos*sum(mpcInitial.gen(:,PG)) ...
            < sum(mpcInitial.genDI(mpcInitial.genDI(:,GEN_STATUS)==1,PMAX)) + ...
            sum(mpcInitial.genND(mpcInitial.genND(:,GEN_STATUS)==1,PG)) - ...
            sum(mpcInitial.gen(:,R1_POS)) - sum(mpcInitial.gen(:,R2_POS)) % if there is enough capacity to cover for the redispatch
        % Assign the required variables to a temporary data structure
        
        mpc_initial_temp.genDI(:,PMIN) = mpcInitial.genDI(:,PG); % dispatchable min output equal to current dispatch
        mpc_initial_temp.genDI(:,PMAX) = mpc_initial_temp.genDI(:,PMAX) - ...
        mpc_initial_temp.genDI(:,R1_POS) - mpc_initial_temp.genDI(:,R2_POS); % Reduce the maximum based on the reserves procurement
        mpc_initial_temp.genND(:,PMIN) = mpcInitial.genND(:,PG); % non-dispatchable min output equal to current dispatch
        mpc_initial_temp.genND(:,PMAX) = mpcInitial.genND(:,PG); % non-dispatchable max output equal to current dispatch
        mpc_initial_temp.gen           = [mpc_initial_temp.genDI; mpc_initial_temp.genND]; % combine dispatchable and non-dispatchable units

        % Run OPF to calculate the re-dispatch
        % [ results_initial ] = runSolvACOPF( mpc_initial_temp, opfS, pfS, opfSolver );
        opfopt = mpoption('opf.ac.solver', 'DEFAULT');
        results_initial = MPTool.runOPF(mpc_initial_temp, mpoption(opfopt, 'VERBOSE', 0, 'OUT_ALL',0));
            
    %% Procedure 2
    else % if there is not enough capacity to cover for the re-dispatch, use the reserves
        % Assign the required variables to a temporary data structure
        mpc_initial_temp.genDI(:,PMIN) = mpcInitial.genDI(:,PG); % dispatchable min output equal to current dispatch
        mpc_initial_temp.genND(:,PMIN) = mpcInitial.genND(:,PG); % non-dispatchable min output equal to current dispatch
        mpc_initial_temp.genND(:,PMAX) = mpcInitial.genND(:,PG); % non-dispatchable max output equal to current dispatch
        mpc_initial_temp.gen              = [mpc_initial_temp.genDI; mpc_initial_temp.genND]; % combine dispatchable and non-dispatchable units

        % Run OPF to calculate the re-dispatch
        % [ results_initial ] = runSolvACOPF( mpc_initial_temp, opfS, pfS, opfSolver );
        opfopt = mpoption('opf.ac.solver', 'DEFAULT');
        results_initial = MPTool.runOPF(mpc_initial_temp, mpoption(opfopt, 'VERBOSE', 0, 'OUT_ALL',0));
        
        % Return obtained results to mpc_initial
        % Update reserves
        for i = 1 : size(mpcInitial.gen,1)
            if sum(results_initial.gen(i,[PG,R1_POS,R2_POS])) > mpcInitial.gen(i,PMAX)
                if mpcInitial.gen(i,R2_POS) > 0
                    mpcInitial.gen(i,R2_POS) = mpcInitial.gen(i,R2_POS) - (sum(results_initial.gen(i,[PG,R1_POS,R2_POS])) - mpcInitial.gen(i,PMAX));
                    if mpcInitial.gen(i,R2_POS) < 0
                        difTE = abs(mpcInitial.gen(i,R2_POS));
                        mpcInitial.gen(i,R2_POS) = 0;
                        if mpcInitial.gen(i,R1_POS) > 0
                            mpcInitial.gen(i,R1_POS) = mpcInitial.gen(i,R1_POS) - difTE;
                            if mpcInitial.gen(i,R1_POS) < 0
                                mpcInitial.gen(i,R1_POS) = 0;
                            end
                        end
                    end
                elseif mpcInitial.gen(i,R1_POS) > 0
                    mpcInitial.gen(i,R1_POS) = mpcInitial.gen(i,R1_POS) - (sum(results_initial.gen(i,[PG,R1_POS,R2_POS])) - mpcInitial.gen(i,PMAX));
                    if mpcInitial.gen(i,R1_POS) < 0
                        mpcInitial.gen(i,R1_POS) = 0;
                    end
                end            
            end
        end
    end        
    % Update generation
    mpcInitial.gen(:,PG) = results_initial.gen(:,PG);
    mpcInitial.gen(:,QG) = results_initial.gen(:,QG);
    mpcInitial.genDI(:,PG) = results_initial.gen(1:size(mpcInitial.genDI,1),PG);
    mpcInitial.genDI(:,QG) = results_initial.gen(1:size(mpcInitial.genDI,1),QG);
    mpcInitial.genND(:,PG) = results_initial.gen(size(mpcInitial.genDI,1)+1:end,PG);
    mpcInitial.genND(:,QG) = results_initial.gen(size(mpcInitial.genDI,1)+1:end,QG);
    % Update branch flows
    mpcInitial.branch    = results_initial.branch;
    % Change power flow type to AC
    mpcInitial.disMethod = 'AC';
    
end