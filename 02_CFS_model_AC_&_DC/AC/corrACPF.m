function [  mpcIsland, AC_results ] = corrACPF( mpcIsland, AC_results, corrMethod, ...
    failAC, pfSolver, opfSolver, hr, contBranchListSn, dispCN, PD, QD, PG, QG, PMAX, PMIN )
% CORRACPF checks and corrects AC PF convergence issues. Three mechanisms exists:
% (1) Decrease system loading, including load shedding
% (2) Run AC OPF - power redispatch
% (3) Accept the non-converged solution or consider system blackout
% (4) Run AC OPF with fixed power generation - reactive power redispatch

% Two orders of execution exist:
% Order 1: (1) - (2) - (3)
% Order 2: (2) - (1) - (3)
% Order 3: (1) - (3)
% Order 4: (4) - (1) - (2) - (3)

% Inputs:
% mpcIsland         the mpc data structure of the current island
% AC_results        AC PF results of the mpcIsland
% corrMethod        the order of execution of the convergence corrections
% failAC            the acceptance of the non-converged solution
% pfSolver          AC PF solver options
% opfSolver         AC OPF solver options
% hr                simulation hour
% contBranchListSn  the contingency set at the current simulation
% dispCN            display convergence notifications
% the rest          mpc structure column identifiers

% Outputs:
% mpcIsland         updated mpc data structure of the current island
% AC_results        updated AC PF results of the mpcIsland

% NOTE: Performing AC-OPF, during cascade development, as the first measure
% to achieve convergence may not be justified!
%
% NOTE: Order 4, slows down the simulation significantly, however the
% results are very similar to Order 1. The mechanism (4) does not seem to
% improve convergence; however it improves the voltage and phase angle values.

%% History of changes/modifications/upgrades
% When              % Who               % What
% 02.08.2019        B. Gjorgiev         Created

%% Initiate
    branchFlowCols = MPTool.brch.PF:MPTool.brch.QT;

    switch corrMethod
        case 1 % Order 1: (1) - (2) - (3)           
            %% (1) Apply corrective load flow - Reduce Load/Generation
            PDidx = find(mpcIsland.bus(:,PD)>0); QDidx = PDidx; % find positive loads, no imports
            mpcIslandTemp = mpcIsland; % assign temporary structure
            pDrop = 0.05; % 5% of power is shed at each iteration
            for i = 1 : 1/pDrop
                % Demand
                mpcIslandTemp.bus(PDidx,PD) = mpcIsland.bus(PDidx,PD) * (1-i*pDrop); % shed active power
                mpcIslandTemp.bus(QDidx,QD) = mpcIsland.bus(QDidx,QD) * (1-i*pDrop); % shed reactive power
                % Generation
                mpcIslandTemp.gen(:,PG) = mpcIsland.gen(:,PG) * (1-i*pDrop); % shed active generation
                mpcIslandTemp.gen(:,QG) = mpcIsland.gen(:,QG) * (1-i*pDrop); % shed reactive generation

                % Run AC PF after load/generation corrections
                AC_results = MPTool.runPF(mpcIslandTemp, mpoption(pfSolver, 'VERBOSE', 0, 'OUT_ALL',0)); % run power flow

                % If success, break the loop
                if AC_results.success               
                    mpcIsland = AC_results;
                    if dispCN,  disp(['Emergency load shedding successful after ',num2str(i),' iterations, at hour: ',num2str(hr),' and initial outages: ', num2str(contBranchListSn')]);  end
                    break;
                end
            end
            %% (2) Apply corrective AC OPF
            if ~AC_results.success
                AC_results = MPTool.runOPF(mpcIsland, mpoption(opfSolver, 'VERBOSE', 0, 'OUT_ALL',0));
                if AC_results.success
                    mpcIsland = AC_results;
                    if dispCN,  disp(['Corrective AC-OPF successful at hour: ',num2str(hr), ', and inital outages: ', num2str(contBranchListSn')]);  end
                end
            end

            %% (3) Unsuccessful convergence
            if ~AC_results.success
                switch failAC
                    % Accept the non-converged solution!
                    case 1
                        mpcIsland = AC_results;
                    % Assume system blackout!
                    case 2
                        mpcIsland.bus(:,PD:QD) = 0;     % no load in the island
                        mpcIsland.branch(:,branchFlowCols) = 0; % the power flow in the island lines is zero
                end
                
                % Display notification
                disp(['CORRECTIVE MEASURES UNSUCCESSFUL at hour: ',num2str(hr), ', and initial outages: ', num2str(contBranchListSn')])
            end

        case 2 % Order 2: (2) - (1) - (3)
            
            %% (2) Applay corrective AC OPF
            AC_results = MPTool.runOPF(mpcIsland, mpoption(opfSolver, 'VERBOSE', 0, 'OUT_ALL',0));
            if AC_results.success
                mpcIsland = AC_results;
                if dispCN,  disp(['Corrective AC-OPF successful at hour: ',num2str(hr), ', and initial outages: ', num2str(contBranchListSn')]);  end
            end
                        
            %% (1) Apply corrective load flow - Reduce Load/Generation
            if ~AC_results.success
                PDidx = find(mpcIsland.bus(:,PD)>0); QDidx = PDidx; % find positive loads, no imports
                mpcIslandTemp = mpcIsland; % assign temporary structure
                pDrop = 0.05; % 5% of power is shed at each iteration
                for i = 1 : 1/pDrop
                    % Demand
                    mpcIslandTemp.bus(PDidx,PD) = mpcIsland.bus(PDidx,PD) * (1-i*pDrop); % shed active power
                    mpcIslandTemp.bus(QDidx,QD) = mpcIsland.bus(QDidx,QD) * (1-i*pDrop); % shed reactive power
                    % Generation
                    mpcIslandTemp.gen(:,PG) = mpcIsland.gen(:,PG) * (1-i*pDrop); % shed active generation
                    mpcIslandTemp.gen(:,QG) = mpcIsland.gen(:,QG) * (1-i*pDrop); % shed reactive generation

                    % Run AC PF after load/generation corrections
                    AC_results = MPTool.runPF(mpcIslandTemp, mpoption(pfSolver, 'VERBOSE', 0, 'OUT_ALL',0)); % run power flow

                    % If success break the loop
                    if AC_results.success               
                        mpcIsland = AC_results;
                        if dispCN,  disp(['Emergency load shedding successful after ',num2str(i),' iterations, at hour: ',num2str(hr),' and initial outages: ', num2str(contBranchListSn')]);  end
                        break;
                    end
                end
            end

            %% (3) Unsuccessful convergence
            if ~AC_results.success
                switch failAC
                    % Accept the non-converged solution!
                    case 1
                        mpcIsland = AC_results;
                    % Assume system blackout!
                    case 2
                        mpcIsland.bus(:,PD:QD) = 0;     % no load in the island
                        mpcIsland.branch(:,branchFlowCols) = 0; % the power flow in the island lines is zero
                end
                
                % Display notification
                disp(['CORRECTIVE MEASURES UNSUCCESSFUL at hour: ',num2str(hr), ', and initial outages: ', num2str(contBranchListSn')])
            end
            
        case 3 % Order 3: (1) - (3)
            %% (1) Apply corrective load flow - Reduce Load/Generation
            PDidx = find(mpcIsland.bus(:,PD)>0); QDidx = PDidx; % find positive loads, no imports
            mpcIslandTemp = mpcIsland; % assign temporary structure
            pDrop = 0.05; % 5% of power is shed at each iteration
            for i = 1 : 1/pDrop
                % Demand
                mpcIslandTemp.bus(PDidx,PD) = mpcIsland.bus(PDidx,PD) * (1-i*pDrop); % shed active power
                mpcIslandTemp.bus(QDidx,QD) = mpcIsland.bus(QDidx,QD) * (1-i*pDrop); % shed reactive power
                % Generation
                mpcIslandTemp.gen(:,PG) = mpcIsland.gen(:,PG) * (1-i*pDrop); % shed active generation
                mpcIslandTemp.gen(:,QG) = mpcIsland.gen(:,QG) * (1-i*pDrop); % shed reactive generation

                % Run AC PF after load/generation corrections
                AC_results = MPTool.runPF(mpcIslandTemp, mpoption(pfSolver, 'VERBOSE', 0, 'OUT_ALL',0)); % run power flow

                % If success, break the loop
                if AC_results.success               
                    mpcIsland = AC_results;
                    if dispCN,  disp(['Emergency load shedding successful after ',num2str(i),' iterations, at hour: ',num2str(hr),' and initial outages: ', num2str(contBranchListSn')]);  end
                    break;
                end
            end

            %% (3) Unsuccessful convergence
            if ~AC_results.success
                switch failAC
                    % Accept the non-converged solution!
                    case 1
                        mpcIsland = AC_results;
                    % Assume system blackout!
                    case 2
                        mpcIsland.bus(:,PD:QD) = 0;     % no load in the island
                        mpcIsland.branch(:,branchFlowCols) = 0; % the power flow in the island lines is zero
                end
                
                % Display notification
                disp(['CORRECTIVE MEASURES UNSUCCESSFUL at hour: ',num2str(hr), ', and initial outages: ', num2str(contBranchListSn')])
            end
            
        case 4 % Order 4: (4) - (1) - (2) - (3)
            %% (4) Perform OPF with Pg fixed - reactive power redispatch
            mpcIslandTemp = mpcIsland;
            mpcIslandTemp.gen(:,PMAX) = mpcIsland.gen(:,PG);
            mpcIslandTemp.gen(:,PMIN) = mpcIsland.gen(:,PG);
            AC_results = MPTool.runOPF(mpcIslandTemp, mpoption(opfSolver, 'VERBOSE', 0, 'OUT_ALL',0));
            AC_results.gen(:,PMAX) = mpcIsland.gen(:,PMAX);
            AC_results.gen(:,PMIN) = mpcIsland.gen(:,PMIN);
            mpcIsland = AC_results;
            if AC_results.success && dispCN
                disp(['Active power fixed OPF successful, at hour: ',num2str(hr),' and initial outages: ', num2str(contBranchListSn')])
            end
            
            %% (1) Apply corrective load flow - Reduce Load/Generation
            if ~AC_results.success
                PDidx = find(mpcIsland.bus(:,PD)>0); QDidx = PDidx; % find positive loads, no imports
                mpcIslandTemp = mpcIsland; % assign temporary structure
                pDrop = 0.05; % 5% of power is shed at each iteration
                for i = 1 : 1/pDrop
                    % Demand
                    mpcIslandTemp.bus(PDidx,PD) = mpcIsland.bus(PDidx,PD) * (1-i*pDrop); % shed active power
                    mpcIslandTemp.bus(QDidx,QD) = mpcIsland.bus(QDidx,QD) * (1-i*pDrop); % shed reactive power
                    % Generation
                    mpcIslandTemp.gen(:,PG) = mpcIsland.gen(:,PG) * (1-i*pDrop); % shed active generation
                    mpcIslandTemp.gen(:,QG) = mpcIsland.gen(:,QG) * (1-i*pDrop); % shed reactive generation

                    % Run AC PF after load/generation corrections
                    AC_results = MPTool.runPF(mpcIslandTemp, mpoption(pfSolver, 'VERBOSE', 0, 'OUT_ALL',0)); % run power flow

                    % If success, break the loop
                    if AC_results.success               
                        mpcIsland = AC_results;
                        if dispCN,  disp(['Emergency load shedding successful after ',num2str(i),' iterations, at hour: ',num2str(hr),' and initial outages: ', num2str(contBranchListSn')]);  end
                        break;
                    end
                end
            end
            %% (2) Apply corrective AC OPF
            if ~AC_results.success
                AC_results = MPTool.runOPF(mpcIsland, mpoption(opfSolver, 'VERBOSE', 0, 'OUT_ALL',0));
                if AC_results.success
                    mpcIsland = AC_results;
                    if dispCN,  disp(['Corrective AC-OPF successful at hour: ',num2str(hr), ', and inital outages: ', num2str(contBranchListSn')]);  end
                end
            end

            %% (3) Unsuccessful convergence
            if ~AC_results.success
                switch failAC
                    % Accept the non-converged solution!
                    case 1
                        mpcIsland = AC_results;
                    % Assume system blackout!
                    case 2
                        mpcIsland.bus(:,PD:QD) = 0;     % no load in the island
                        mpcIsland.branch(:,branchFlowCols) = 0; % the power flow in the island lines is zero
                end
                
                % Display notification
                disp(['CORRECTIVE MEASURES UNSUCCESSFUL at hour: ',num2str(hr), ', and initial outages: ', num2str(contBranchListSn')])
            end
            
        otherwise
            error('ERROR, the selected AC convergance correction method does not exist')

    end
end
