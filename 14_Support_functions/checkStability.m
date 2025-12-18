function [cpfRes] = checkStability(System)
% CHECKINSTABILTY employs a continuation power flow (CPF) to determine steady 
% state stability limits. AC power flow does not converge if the system  
% load exceeds the steady-state loading limit.

% Inputs:
% System            the mpc data structure of the power system of interest


% Outputs:
% max_lam           the scaling factor associated with the maximum loading
%                   the system can handle.

% NOTE: if max_lam is less than 1, it indicates that the load for the case 
% exceeds the  steady-state loading limit, and loads must be scaled down at 
% least by a factor of max_lam to get a convergent power flow solution. 
% Continuation methods are employed in power systems to determine steady 
% state stability limits in what is called a continuation power flow. The 
% limit is determined from a nose curve where the nose represents the 
% maximum power transfer that the system can handle given a power transfer 
% schedule (Source: MATPOWER User Manuel).

%% History of changes/modifications/upgrades
% When              % Who               % What
% 05.08.2019        B. Gjorgiev         Created
    
    %% Flags
    % Run type
    type = 1;
    % 1 run CPF with default options
    % 2 run CPF with nose curve ploting
    
    % Select bus
    busNo = 1;
    
    %% Checks
    if ~ismember(busNo, System.bus(:,1))
        error('The selected bus number is non-existend!')
    end
    
    %% Set options
    
    % Get data indices
    define_constants;
    
    % Select options
    mpopt = mpoption('out.all', 0, 'verbose', 2);
    mpopt = mpoption(mpopt, 'cpf.stop_at', 'FULL', 'cpf.step', 0.2);
    mpopt = mpoption(mpopt, 'cpf.plot.bus', busNo, 'cpf.plot.level', 2);
    
    %% Set system for continuous PF (CPF)

    % Initialize
    SystemBase = System;
    SystemBase.bus(:, PD) = 0;
    SystemBase.bus(:, QD) = 0;
    SystemBase.gen(:, PG) = 0;

    % Set target system
    SystemTarget = System;

    %% Run CPF
    if type == 1
        cpfRes = runcpf(SystemBase, SystemTarget);
    else
        cpfRes = runcpf(SystemBase, SystemTarget, mpopt);
    end
    % results = runcpf(SystemBase, SystemTarget, mpoption('cpf.plot.level', 1, 'cpf.plot.bus', 24)); % plot the bus voltage

    %% Display the steady-state loading limit (scaling factor)
    if cpfRes.cpf.max_lam < 1
        disp(' ')
        disp(['The loading limit of ', num2str(cpfRes.cpf.max_lam), ' indicates that AC power flow will not converge under the current loading conditions!'])
        disp('Decrease the loading conditions in the system to fix the PF convergence!')
    else
        disp(' ')
        disp(['The loading limit of ', num2str(cpfRes.cpf.max_lam), ' indicates that AC power flow will converge under the current loading conditions!'])
    end
end