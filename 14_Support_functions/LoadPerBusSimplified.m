%% Create load profile of buses
% A script creating the load profile of each bus based on a snapshot (a
% single hour demand per bus) and a cumulative yearly demand curve with
% hourly resolution.

% Inputs:
% mpc               data structure containing the power system data
% hourlyDemand      the yearly load curve

% Outputs:
% hourlyDemandBus   [Nbus x Nhour] a matrix containing the load profile of buses 

%% History of changes/modifications/upgrades
% When              % Who                   % What
% 22.07.2021        B. Gjorgiev             Modified from an older version.

%% Initiate
clear

% The hourly load demand
load('hourlyDemandBus')

% The hourly demand is sum of the demands at each bus
hourlyDemand = sum(hourlyDemandBus,1);

% The power system data, e.g.,a Matpower mpc file
mpc = System;

% Load demand per bus for the snapshot for yearIntr
loadSnap = mpc.bus(:,3);

% Maximum load demand value and the hour at which it occurs for 2016
[max_value, ~] = max(hourlyDemand);

% Calculate the hourly load demand per bus for the year of interest
hourlyDemandBus = zeros(length(mpc.bus(:,3)),length(hourlyDemand));
for i = 1: length(hourlyDemand)
    hourlyDemandBus(:,i) = loadSnap * hourlyDemand(i)/max_value;
end

totalYearIntr = sum(hourlyDemandBus,1);

plot(totalYearIntr)

%% Comments
% The maximum demand is limited by the snapshot sum, assuming that the 
% snapshot is taken at pick-hour. 
% If you want to increase it, just use some multiplayer, e.g. 1.3.