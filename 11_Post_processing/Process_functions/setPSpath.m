function [ cp ] = setPSpath( lfName, stA )
% SETPSPATH sets the path to the power system data and stores the path in to
% the cp (control parameter) data structure for future use.

% Inputs:
% PS            a string specific the power system folder

% Outputs:      
% cp            a data structure containing all of the control parameters

%% History of changes/modifications/upgrades
% When              % Who               % What
% 01.06.2019        B.Gjorgiev          Created
% 22.10.2026        B.Gjorgiev          Restored caller warning state (assisted by Codex, Astra 6.0)

%% Initiate
    % Select the entire path to the folder containing the power system data
    if stA == 1
        path = '10_Power_system/';
    else
        path = 'Cascades/10_Power_system/';
    end
    cp.fPath = strcat(path, lfName);
    
    % Close the path of the previously selected data folder
    warningState = warning('off', 'MATLAB:rmpath:DirNotFound');
    restoreWarning = onCleanup(@() warning(warningState)); %#ok<NASGU>
    rmpath(genpath(path)); %path to be closed

    % Add path
    if isfolder(cp.fPath)
        addpath(cp.fPath)
    else
        disp('NOTE: Before runing the Cascades platform in a stand-alone make sure you are in the Cascades folder!')
        error('ERORR: The selected power system data folder is nonexistent! Enter the correct folder name and try again!')
    end
    
    % Add folder name
    cp.lfName = lfName;

end

