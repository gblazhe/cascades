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
% 00.00.2018        B. Gjorgiev / B.Li      Created

%% Initiate
clear all

% The hourly load demand
load('hourlyDemand')

% Year of data
yearCurr = 2016;

% Year of interest
yearIntr = 2016;

% Load demand increase per year
dI = 1; % around one percent (1%) based on recent historical data

% The power system data
mpc = System;

% Maximum load demand value and the hour at which it occurs for 2016
[max_value, max_hr] = max(hourlyDemand);

% Load demand per bus for the snapshot for yearIntr
loadSnap = mpc.bus(:,3);

% Total load demand for the snapshot yearIntr
loadSnapTotal = sum(loadSnap);

%Calculate the projected hourly load demands
loadProj = hourlyDemand;
if yearIntr ~= yearCurr
    for i = yearCurr : yearIntr
        loadProj = loadProj * (1 + dI/100);
    end
end

% Calculate the hourly load demand per bus for the year of interest
hourlyDemandBus = zeros(length(mpc.bus(:,3)),length(hourlyDemand));
for i = 1: length(hourlyDemand)
    hourlyDemandBus(:,i) = loadSnap * loadProj(i)/loadSnapTotal;
end

totalYearIntr = sum(hourlyDemandBus,1);

plot(totalYearIntr)
hold on
plot(hourlyDemand,'r')
