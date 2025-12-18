function [ fileFolder ] = setFileFolder( obj, ~ )
%PRINTFIGURES creates figures of the DNS and Line failure probability
%distributions.

% Inputs:
% cp            a data structure containing all of the control parameters
% PS            the power system (PS) folder name

% Outputs:
% fileFolder    the file name and full folder path

%% History of changes/modifications/upgrades
% When              % Who               % What
% 19.07.2019        B. Gjorgiev         Created

    %% Initiate
    cp = obj.cp;
    if nargin == 2
        resFolder = 'Results/';
        Name = cp.lfName;
        str = [];
        dtstr = datestr(now,'dd-mmm-yyyy_HH-MM');
    else
        resFolder = cp.wsDb.rootDir;
        Name      = '/Results';
        str       = num2str(cp.scenYear);
        dtstr     = [];
    end

    %% Create a file name
    switch cp.selMethod
        case 0 % CFS model
            if isfield(cp,'assignSR')
                filename = strcat('Cascades_TEST_',cp.symMod,'_',str,dtstr,'.mat');
            else
                filename = strcat('Cascades_CFS_',cp.symMod,'_',str,dtstr,'.mat');
            end
        case 1 % Expansion planning (EP)
            if cp.expMethod == 1
                filename = strcat('Cascades_EP_',cp.symMod,'_',cp.SOA,'_',str,dtstr,'.mat');
            else
                if nargin == 2
                    filename = strcat('Cascades_EP_',cp.symMod,'_IL_',str,dtstr,'.mat');
                else
                    filename = strcat('Cascades_',str,'.mat');
                end
            end
        case 2 % Model calibration (MC)
            filename = strcat('Cascades_MC_',cp.symMod,'_',cp.SOA,'_',str,dtstr,'.mat');
        case 3 % Vulnerability assessment (SV)
            filename = strcat('Cascades_SV_',cp.symMod,'_',cp.SOA,'_Obj',num2str(cp.objTypeSV),'_Set',num2str(cp.searCon),'_',str,dtstr,'.mat');
    end

    %% Set the path to the folder
    if nargin == 2
        foldername = strcat(pwd,'/',resFolder,Name, '/');
    else
        foldername = strcat(resFolder,Name, '/');
    end

    %% Create results folder for the corresponding system if it does not exist
    if ~isfolder(foldername),  mkdir(foldername);  end

    %% Set the full folder path and file name
    fileFolder = strcat(foldername, filename);

end