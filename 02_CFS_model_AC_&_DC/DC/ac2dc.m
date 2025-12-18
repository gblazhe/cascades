function [ mpcInitial ] = ac2dc( mpcInitial, PD, PG, QG, PMAX, PMIN, R1_POS, R2_POS )
% AC2DC performs a conversion of an AC-based dispatch into a DC-based one.
% This can be useful as certain systems and load profiles are less
% accurately presented with a normal DC dispatch.
%
% The procedure is as follows: The minimum values of the dispatchable generators
% are fixed based on an AC OPF, adjusted with the factor delLos which corrects
% for the dismissal of the losses in the system. The maximum values of the
% generators are fixed so they do not use the available reserves in the system.
% Non-dispatchable units are fixed to their current values.

% Inputs:
% mpcIsland         the mpc data structure of the current island
% the rest          mpc structure column identifiers

% Outputs:
% mpcIsland         the mpc data structure of the current island after the procedures

%% History of changes/modifications/upgrades
% When              % Who               % What
% 31.08.2021        A. Stankovski       Created

    %% Initialize
    mpc_initial_temp = mpcInitial;
    
    % Turn-off warnings
    warning('off','MATLAB:nearlySingularMatrix')
    warning('off','MATLAB:SingularMatrix')
  
    delLos = 0.03; % adjusting for the losses which are ignored (approx. 3%)
    % Assign the required variables to a temporary data structure    
    mpc_initial_temp.genDI(:,PMIN) = mpcInitial.genDI(:,PG) - delLos * mpcInitial.genDI(:,PG); % dispatchable min output equal to current dispatch
    mpc_initial_temp.genDI(mpc_initial_temp.genDI(:,PMIN)<mpcInitial.genDI(:,PMIN),PMIN)...
        = mpcInitial.genDI(mpc_initial_temp.genDI(:,PMIN)<mpcInitial.genDI(:,PMIN),PMIN); % If Pmin is lower than allowed, restrict it
    mpc_initial_temp.genDI(:,PMAX) = mpc_initial_temp.genDI(:,PMAX) - ...
    mpc_initial_temp.genDI(:,R1_POS) - mpc_initial_temp.genDI(:,R2_POS); % Reduce the maximum based on the reserves procurement
    mpc_initial_temp.genND(:,PMIN) = mpcInitial.genND(:,PG); % non-dispatchable min output equal to current dispatch
    mpc_initial_temp.genND(:,PMAX) = mpcInitial.genND(:,PG); % non-dispatchable max output equal to current dispatch
    mpc_initial_temp.gen           = [mpc_initial_temp.genDI; mpc_initial_temp.genND]; % combine dispatchable and non-dispatchable units
    mpc_initial_temp.gen (:,QG) = 0;

    % Run DC OPF to calculate the re-dispatch
    opfopt = mpoption('opf.dc.solver', 'DEFAULT');
    results_initial = MPTool.runDcOPF(mpc_initial_temp, mpoption(opfopt, 'VERBOSE', 0, 'OUT_ALL',0));  
   
    %% Update demand
    mpcInitial.bus(:,PD) = results_initial.bus(:,PD);
    % Update generation
    mpcInitial.gen(:,PG) = results_initial.gen(:,PG);
    mpcInitial.gen(:,QG) = results_initial.gen(:,QG);
    mpcInitial.genDI(:,PG) = results_initial.gen(1:size(mpcInitial.genDI,1),PG);
    mpcInitial.genDI(:,QG) = results_initial.gen(1:size(mpcInitial.genDI,1),QG);
    mpcInitial.genND(:,PG) = results_initial.gen(size(mpcInitial.genDI,1)+1:end,PG);
    mpcInitial.genND(:,QG) = results_initial.gen(size(mpcInitial.genDI,1)+1:end,QG);
    % Update branch flows
    mpcInitial.branch    = results_initial.branch;
    % Change power flow type to DC
    mpcInitial.disMethod = 'DC';
    
end