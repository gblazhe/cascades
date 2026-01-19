function [ data ] = stda2CascadesLF( rawData, cp )
% STDA2CASCADES formats the raw data is format suitable for the Cascades. 
% The data comes from a local folder. 


% Inputs:
% rawData       the raw form of the power system data
% ip            the algorithm control parameters

% Outputs:
% data          a data structure suitable for the Cascades

%% History of changes/modifications/upgrades
% When              % Who               % What
% 00.02.2019        B. Gjorgiev         Created
% 13.11.2025        B. Gjorgiev         Update with branch length extension
% 10.12.2025        B. Gjorgiev         Updated for unit codification and ramp rates updating

    %% Initialize
    % Get folder path
    fPath = cp.fPath;
    
    % Run variable index descriptions 
    defineConstants; % from Matpower, modified for this algorithm
        
    % Read the data
    data = rawData;
    % NOTE! The data/system data it is expected to be given in the same 
    % format as the standard MATPOWER data structure.
    
    %% Extend the standard data.gen
    
    % Extend the standard data.gen structure with additional columns. In
    % total 35 columns should exist: DIS - dispatchable/non-dispatchable; 
    % RUP - rump-up; RDO - rump-down; R1_POS - reserve type 1 (positive);
    % R1_NEG - reserve type 1 (negative); R2_POS - reserve type 2 (positive); 
    % R2_NEG - reserve type 2 (negative); R3_POS - reserve type 3 (positive);
    % R3_NEG - reserve type 3 (negative); U_TYPE - unit type codification.
    % Currently the cascading model supports only two reserve types.

    % Extend the data.gen from original 21 fields to 35, 4 fields for the 
    % default data.gen results of MATPOWER and 10 fields for the additional data.
    data.gen = [data.gen, zeros(size(data.gen,1),nargout('idxGen')-size(data.gen,2))];
    
    %% Codify unit type
    % If available, add the generation technology in a codified form:
    % 1 - Fossil/Thermal, 2 - Hydro/Storage, 3 - Nuclear, 4 - Solar, 5 - Wind, 6 - Other
    if isfield(data, 'genType')
        code = typicalValues.codifyPowerPlantType(data.genType, size(data.gen, 1));
        data.gen(:,U_TYPE) = code; % Assign codified unit types to the data structure
    else
        data.gen(:,U_TYPE) = 600; % The code for Other/Unknown power plant type technology.
    end

    %% The ramp-up and rump_down rates
    % If available, the ramp-up and rump_down data should be initially 
    % placed in data.gen under RAMP_AGC and RAMP_10, respectively.
    % Check availability and add to the assigned columns:
    data.gen(:,RUP) = data.gen(:,RAMP_AGC); data.gen(:,RAMP_AGC) = 0;
    data.gen(:,RDO) = data.gen(:,RAMP_10);  data.gen(:,RAMP_10) = 0;

    % For all data.gen(:,RUP) == 0, assign values using the typical values
    % given in rampRateTable (find in typicalValues.m). The first row,
    % contains the unit code (placed in data.gen(:,U_TYPE)) and the second
    % row the ramp rate in %/min. The ramp rate in MW/min is computed by
    % multiplying data.gen(:,PMAX) with the ramp rate in %/MW. 
    rampRateTable = typicalValues.rampRateValues; % Load ramp rate table
    for i = 1 : size(data.gen, 1)
        if data.gen(i,RUP) == 0
            unitCode = data.gen(i,U_TYPE);
            % Get the ramp rate from the rampRateTable for unitCode
            rampRatePercent = rampRateTable(rampRateTable(:,1)==unitCode,2); % ram rate %/MW
            % Compute the ramp rate MW/min
            data.gen(i, RUP) = data.gen(i,PMAX) * (rampRatePercent/100); % Convert to MW/min
            data.gen(i, RDO) = data.gen(i,PMAX) * (rampRatePercent/100); % Convert to MW/min
        end
    end
    
    %% Set bus voltage limits
    % Get typical bus voltage limits
    voltLimit = typicalValues.voltLmitValues;
    % Check and correct the Vmin
    % If Vmin = 0 / data does not exist
    data.bus(data.bus(:,VMIN)==0,VMIN)  = voltLimit(1);
    % If Vmin > 0.92 / larger than what is expected
    % data.bus(data.bus(:,VMIN)>0.92,VMIN) = 0.92;
    
    % Check and correct the Vmax
    % If Vmax = 0 / data does not exist
    data.bus(data.bus(:,VMAX)==0,VMAX)  = voltLimit(2);
    % If Vmax < 1.1 / smaller than what is expected
    % data.bus(data.bus(:,VMAX)<1.1,VMAX) = 1.1;

    % NOTE: When no data is given about Vmin and Vmax, the default values
    % typicalValues.voltLmitValues, respectively are selected. 
    % This values are based on the performed literature review. 
    % In case the data exist, you can either use this data or set Vmin and 
    % Vmax to 0.92 and 1.1. For the latter uncomment the the lines above.
    
    %% Update branch data
    % Extend the branch field to 23 columns. If cost data is entered there
    % should be 23 columns, thus the following line will not perform any action.
    data.branch = [data.branch, zeros(size(data.branch,1),nargout('idx_brch')-size(data.branch,2)+2)];

    %% Get load demand and add to the Cascades internal data structure
    if ~isfield(data,'hourlyDemandBus') % check if the data does not exist
        try
            ld = load('hourlyDemandBus'); % load the .mat file
        catch
            error('ERROR: The hourly demand data does not exist in the current folder!')
        end
        data.hourlyDemandBus = ld.hourlyDemandBus; % add the .mat file in the data structure
    end
    
    %% Check for the existence of dispatch data
    % If no dispatchable and no non-dispatchable unit power output exists
    if (~isfield(data,'powerOutputDI') && ~isfield(data,'powerOutputND')) && ...
            (~isfile(strcat(fPath,'/powerOutputDI.mat')) && ~isfile(strcat(fPath,'/powerOutputND.mat')))
        
        % Consider all units as dispatchable
        data.gen(:,DIS) = 1;

        % Create additional data fields for both gen types
        data.genDI = data.gen;
        data.genND = [];

        % Create additional fields for the generation outputs
        data.powerOutputDI = [];
        data.powerOutputND = [];

    % Added the dispatch plan if exists
    elseif (isfield(data,'powerOutputDI') || isfile(strcat(fPath,'/powerOutputDI.mat'))) && ...
            (~isfield(data,'powerOutputND') && ~isfile(strcat(fPath,'/powerOutputND.mat')))
        % Load dispatchable units power outputs
        if ~isfield(data,'powerOutputDI')
            lpdi = load('powerOutputDI.mat');
            data.powerOutputDI = lpdi.powerOutputDI;
        end
        
        % Add additional field for dispatchable units power outputs
        data.powerOutputND = [];

        % Check if the data is adequate
        if size(data.powerOutputDI,1) ~= size(data.gen)
            if size(data.powerOutputDI,1) < size(data.gen)
                error('ERROR: The number of dispatchable units and the number of units in powerOutputDI.mat is not the same! There may be non-dispatchable units for which no data exists.')
            else
                error('ERROR: More units exists in data.powerOutputDI then in the data.gen! Correct the inputs and try again.')
            end
        end

        % All units considered as dispatchable
        data.gen(:,DIS) = 1;

        % Create additional data fields for both gen types
        data.genDI = data.gen; 
        data.genND = [];

        % Add the dispatch method if exists
        if ~isfield(data,'disMethod')
            if exist('disMethod.mat', 'file')
                dm = load('disMethod.mat');
                data.disMethod = dm.disMethod;
            else
                data.disMethod = 'DC';
                disp('NOTE: The dispatch method is not provided, thus, it is assumed to be DC.')
                disp('      You are encureged to check it and provide the correct one.')
            end
        end

    % Added the non-dispatchable unit generation profile if exists
    elseif (isfield(data,'powerOutputND') || isfile(strcat(fPath,'/powerOutputND.mat'))) && ...
            (~isfield(data,'powerOutputDI') && ~isfile(strcat(fPath,'/powerOutputDI.mat')))
        % Add additional field for dispatchable units power outputs
        data.powerOutputDI = [];
        
        % Load non-dispatchable units power outputs
        if ~isfield(data,'powerOutputND')
            lpnd = load('powerOutputND.mat');
        end
        if size(lpnd.powerOutputND,2) == 2
            powerOutputND = repmat(lpnd.powerOutputND(:,1)*lpnd.powerOutputND(:,2),1,size(data.hourlyDemandBus,2));
            data.powerOutputND = powerOutputND;
        else
            data.powerOutputND = lpnd.powerOutputND;
        end

        % Add the index of the dispatchable units
        data.gen(1:size(data.gen,1)-size(data.powerOutputND,1),DIS) = 1;

        % Create additional data fields for both gen types
        data.genDI = data.gen(data.gen(:,DIS)==1,:);
        data.genND = data.gen(data.gen(:,DIS)==0,:);

    else
        % Load dispatchable units power outputs
        if ~isfield(data,'powerOutputDI')
            lpdi = load('powerOutputDI.mat');
            data.powerOutputDI = lpdi.powerOutputDI;
        end
        
        % Load non-dispatchable units power outputs
        if ~isfield(data,'powerOutputND')
            lpnd = load('powerOutputND.mat');
            data.powerOutputND = lpnd.powerOutputND;
        end
        if size(data.powerOutputND,2) == 2
            data.powerOutputND = repmat(data.powerOutputND(:,1)*data.powerOutputND(:,2),1,size(data.hourlyDemandBus,2));
        end            

        % Add the index of the dispatchable units
        data.gen(1:size(data.gen,1)-size(data.powerOutputND,1),DIS) = 1;

        % Create additional data fields for both gen types
        data.genDI = data.gen(data.gen(:,DIS)==1,:);
        data.genND = data.gen(data.gen(:,DIS)==0,:);
        
        % Add the dispatch method if exists
        if ~isfield(data,'disMethod')
            if exist('disMethod.mat', 'file')
                dm = load('disMethod.mat');
                data.disMethod = dm.disMethod;
            else
                data.disMethod = 'DC';
                disp('NOTE: The dispatch method is not provided, thus, it is assumed to be DC.')
                disp('      You are encureged to check it and provide the correct one.')
            end
        end
    end
    
    %% Check for the existence of restoration time data
    if ~isfield(data, 'restorationTime')
        data.restorationTime = [];
    end

    %% Add the reserves if exist
    if exist('reserves.mat', 'file')
        lres = load('reserves.mat');
        data.reserves = lres.reserves;

        % NOTE! 
        % The reserve data for each reserve type must be given in the
        % same order as the data.genDI;
        % Reserves format.naming:
        % reserves.Rone_pos - primary positive
        % reserves.Rone_neg - primary negative
        % reserves.Rtwo_pos - secondary positive
        % reserves.Rtwo_neg - secondary negative
        % reserves.Rthr_pos - tertiary positive
        % reserves.Rthr_neg - tertiary negative
    else
        data.reserves = [];
    end
end