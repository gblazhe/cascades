function dispDTfromCentIv( rawData )
% DISPDTFROMEMARK displays information about the data based from eMark to Cascades

% Inputs:
% rawData       the data received from eMark

% Outputs:      displays information about the data based from eMark to Cascades

%% History of changes/modifications/upgrades
% When              % Who               % What
% 03.06.2022        B. Gjorgiev         Created/Modified based on dispDTfromEMark

    %% Initiate
    disp(' ')
    disp('    >>>>> CentIv to Cascades data transfer initiated! <<<<<    ')
    interfaceDF = {'NewGenInvest','NewLineInvest','Demand','Generation','FlowType'};
    presentDF   = isfield(rawData, interfaceDF); % present data fields
    if all(presentDF==1)
        disp('    ***** All expected data from CentIv is received! *****    ')
        disp('    >>>>> Data transfer completed! <<<<<    ')
    else
        disp(' ')
        disp('    ***** The following data fileds from CentIv are missing: ')
        disp(interfaceDF(~presentDF))
        disp('    >>>>> Data transfer incomplete! <<<<<    ')
    end
end