function [ busUnderList, busOverList ] = importanceListBus( busUnderOccur, busOverOccur )
% IMPORTANCELIST creates the importance lists for buses according to their under/overloads.

% Inputs:
% lineDNSOccur      [nLines x nH] a matrix containing the frequency of bus undervoltage
% lineFreOccur      [nLines x nH] a matrix containing the frequency of bus overvoltage     

% Outputs:      
% busUnderList      a matrix containing the bus index (first column) and
%                   bus importance (second column) according to undervoltage
% busOverList       a matrix containing the bus index (first column) and
%                   bus importance (second column) according to overvoltage

%% History of changes/modifications/upgrades
% When              % Who               % What
% 27.06.2023        B.Gjorgiev          Created

    %% Frequency of bus undervoltage list
    busUnderTot = sum(busUnderOccur,2);
    [busShow1, ~, busShowCounts1] = find(busUnderTot);

    busUnderList = [busShow1 busShowCounts1]; % create the list
    busUnderList = sortrows(busUnderList,-2); % sort the list
    
    
    %% Frequency of bus overvoltage list
    busOverTot = sum(busOverOccur,2);
    [busShow2, ~, busShowCounts2] = find(busOverTot);

    busOverList = [busShow2 busShowCounts2]; % create the list
    busOverList = sortrows(busOverList,-2); % sort the list
    
end