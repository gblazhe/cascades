function [ mpc ] = data2mpc( inResults )
%DATA2MPC creates the data structure that is further used in the SSA code.

% Inputs:
% inResults     a data structure containing all data shared by the cGEP module

% Outputs:
% mpc           the data structure according to the SSA requirements

%% History of changes/modifications/upgrades
% When              % Who               % What
% 00.00.2017        B. Gjorgiev         Created

%% Create the mpc structure based on MATPOWER using the data
% MATPOWER Case Format : Version 2
mpc.version = '2';

% System MVA base
mpc.baseMVA = 100;

% Add bus (the input parameters should already be in matpower format)
mpc.bus     = inResults.bus;

% Add branch matrix and preserve optional Cascades branch columns.
nBranchCol = max(MPTool.brch.OLTC_LAST_MOVE, size(inResults.branch,2));
branch = zeros(size(inResults.branch,1), nBranchCol);
mpc.branch = branch;
% Add branch from input data (the input parameters should already be in matpower format)
mpc.branch(:,1:size(inResults.branch,2))  = inResults.branch;

% Create the generation structure
% Take the required data from the input data / interface
% Unit parameters
genDItemp = inResults.genDI; % dispatchable
genNDtemp = inResults.genND; % non-disptchable

% Determine rows and columns
rowGD = size(genDItemp,1);
rowGN = size(genNDtemp,1);
colG  = 32; % 21 columns is the default mpc.gen size, 1 column for the
% dispatchable state, 2 columns for the ramp rates, 4 columns for the reserves

% Create
genDI  = zeros(rowGD,colG); % disptchable units
genND  = zeros(rowGN,colG); % non-disptchable units

% Power factors
pFcosDI = 0.90; % for dispatchable units - this power factor is assumed
pFcosND = 0.95; % for non-dispatchable RES is assigned - this power factor
% is based on the German requirements for non-dispatchable units (S. Dierkes, et. al. 2014)

% Fill the genDI  matrix with the relevant parameters
% 22 - dispatchable/non-dispatchable unit; 23,24 - ramp rates; 25,26,27,28 reserves
genDI(:,1)  = cell2mat(genDItemp(:,4)); %bus
genDI(:,4)  = cell2mat(genDItemp(:,7))*sin(acos(pFcosDI))/pFcosDI;  %Qmax is calculated if not available
genDI(:,5)  = genDI(:,4)*(-1);  % Qmin is calculated if not available
genDI(:,6)  = 1;                % voltage magnitude setpoint (p.u)
genDI(:,7)  = mpc.baseMVA;      % total MVA base
genDI(:,8)  = 1;                % machine status, 1 in service, 0 out of service
genDI(:,9)  = cell2mat(genDItemp(:,7));
genDI(:,10) = cell2mat(genDItemp(:,8));
genDI(:,26) = 1;                % dispatchable units
genDI(:,27) = cell2mat(genDItemp(:,9));     % Ramp-up
genDI(:,28) = cell2mat(genDItemp(:,10));    % Ramp-down
% 4, 5, and 6 are used as above if the parameters are not available

% Fill the genDI  matrix with the relevant parameters
% 22 - dispatchable/non-dispatchable unit; 23,24 - rump rates; 25,26,27,28 reserves
genND(:,1)  = cell2mat(genNDtemp(:,4)); %bus
genND(:,4)  = cell2mat(genNDtemp(:,7))*sin(acos(pFcosND))/pFcosND; %Qmax
genND(:,5)  = genND(:,4)*(-1);          % Qmin
genND(:,6)  = 1;                        % voltage magnitude stepoint (p.u)
genND(:,7)  = mpc.baseMVA;              % total MVA base
genND(:,8)  = 1;                        % machine status, 1 in service, 0 out of service
genND(:,9)  = cell2mat(genNDtemp(:,7)); % Pmax
genND(:,10) = cell2mat(genNDtemp(:,8)); % Pmin
genND(:,26) = 0;                        % non-dispatchable units
genND(:,27) = cell2mat(genNDtemp(:,9)); % Rump-up
genND(:,28) = cell2mat(genNDtemp(:,10));% Rump-down
% 7 is used as above if the parameter is not available

% Add the unit data to the mpc
mpc.genDI = genDI; % dispatchable units
mpc.genND = genND; % non-dispatchable units

% Combine the units
mpc.gen = [mpc.genDI; mpc.genND];

% Add the generator costs
gencostDI = zeros(rowGD,7);
gencostND = zeros(rowGN,7);

gencostDI(:,1) = 2; %2 - polynomial method; 1 - piecewise linear
gencostDI(:,6) = cell2mat(genDItemp(:,14)); % variable costs

gencostND(:,1) = 2; %2 - polynomial method; 1 - piecewise linear
gencostND(:,6) = cell2mat(genNDtemp(:,14)); % variable costs

% Combine cost of disp. and non-disp. units
mpc.gencost = [gencostDI; gencostND];

%% Add inputs
% Add the generation dispatch
mpc.powerOutputDI = inResults.powerOutputDI;
mpc.powerOutputND = inResults.powerOutputND;

% Add the reserves
mpc.reserves = inResults.reservesAll;
end