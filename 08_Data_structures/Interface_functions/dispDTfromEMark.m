function dispDTfromEMark( rawData )
% DISPDTFROMEMARK displays information about the data based from eMark to Cascades

% Inputs:
% rawData       the data received from eMark

% Outputs:      displays information about the data based from eMark to Cascades

%% History of changes/modifications/upgrades
% When              % Who               % What
% 17.04.2020        B. Gjorgiev         Created

    %% Initiate
    disp(' ')
    disp('    >>>>> eMark to Cascades data transfer initiated! <<<<<    ')
    interfaceDF = {'mpc','loadRealization','genPositions','FCRprocurement','posFRRprocurement','negFRRprocurement','FlowType','SwissZoneNum'};
    presentDF   = isfield(rawData, interfaceDF); % present data fields
    if all(presentDF==1)
        disp('    ***** All expected data from eMark is received! *****    ')
        disp('    >>>>> Data transfer completed! <<<<<    ')
    else
        disp(' ')
        disp('    ***** The following data fileds from eMark are missing: ')
        disp(interfaceDF(~presentDF))
        disp('    >>>>> Data transfer incomplete! <<<<<    ')
    end
end