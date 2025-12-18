%% Determine the voltage levels in a power system
% Two options for getting the required data to run this script exists:
% (1) Upload the power system branch and bus data:
% load('data') or load('branch'); load('bus')
% (2) Run the simulation script until the createDS is executed:

% Inputs:
% data          data structure containing the power system data
% Outputs:
% bvNR          the unique voltage levels in the power system

%% History of changes/modifications/upgrades
% When              % Who               % What
% 00.05.2019        B. Gjorgiev         Created

%% Initiate
branch = data.branch;
bus    = data.bus;
% NOTE! If transformers are involved, only the higher voltage level is considered
bv1 = zeros(size(branch,1),1);
bv2 = zeros(size(branch,1),1);
for i = 1 : size(branch,1)
    bv1(i) = bus(bus(:,1)==branch(i,1),10);
    bv2(i) = bus(bus(:,1)==branch(i,2),10);
end
bv = max([bv1 bv2],[],2);

% Find non-repeating voltages, i.e. the voltage levels of all
% components in the power system and sort them from the lowest to
% the highest.
bvNR = sort(unique(bv))