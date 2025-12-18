function [ lineDNSList, lineFreList] = importanceListLine( lineDNSOccur, lineFreOccur )
% IMPORTANCELIST creates the importance lists for line impact to DNS and
% frequency of line overload.

% Inputs:
% lineDNSOccur      [nLines x nH] a matrix containing the aggregated DNS
%                   that resulted after the corresponding line has been used as an contingencies
% lineFreOccur      [nLines x nH] a matrix containing the aggregated number of overloads for each line      

% Outputs:      
% lineDNSList       a matrix containing the line index (first column) and line importance (second column)
% lineFreList       a matrix containing the line index (first column) and line importance (second column)

%% History of changes/modifications/upgrades
% When              % Who               % What
% 00.00.2018        B.Gjorgiev          Created

    %% Line impact to DNS list
    lineShedding = sum(lineDNSOccur,2);
    [linesShow1, ~, linesShowCounts1] = find(lineShedding);

    lineDNSList = [linesShow1 linesShowCounts1];
    lineDNSList = sortrows(lineDNSList,-2); %the line impact to DNS importance list

    %% Frequency of line overload occurrence list
    lineFrequency = sum(lineFreOccur,2);
    [linesShow2, ~, linesShowCounts2] = find(lineFrequency);

    lineFreList = [linesShow2 linesShowCounts2];
    lineFreList = sortrows(lineFreList,-2); %the frequency of line overload importance list
    
end