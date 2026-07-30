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
% 30.07.2026        B.Gjorgiev          Validated local profiles and corrected input loading (assisted by Codex, Sol 5.6)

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
    
    %% Prepare and validate bus voltage limits
    % Standard MATPOWER files may not include bus metadata. When available,
    % it is forwarded so the warning can identify buses by name.
    busInfoTable = [];
    if isfield(data,'busInfoTable')
        busInfoTable = data.busInfoTable;
    end
    data.bus = dataValidation.prepareVoltageLimits( ...
        data.bus,busInfoTable);
    
    %% Update branch data
    % Extend the branch field to the Cascades branch format. If newer
    % optional columns, e.g., OLTC data, are already provided, keep them.
    data = MPTool.ensureBranchColumns(data);

    %% Get load demand and add to the Cascades internal data structure
    [data.hourlyDemandBus,~] = loadLocalInput(data,fPath,'hourlyDemandBus',true,'Cascades:InvalidDemandProfileFile');
    nBus = size(data.bus,1);
    nGen = size(data.gen,1);
    nHours = size(data.hourlyDemandBus,2);
    validateProfileDimensions(data.hourlyDemandBus,'hourlyDemandBus',nBus,[],'Cascades:InvalidDemandProfile')

    % An empty optional reactive-demand field means that setPQD should
    % estimate reactive demand using its configured method.
    if isfield(data,'hourlyDemandBusQ') && isempty(data.hourlyDemandBusQ)
        data = rmfield(data,'hourlyDemandBusQ');
    elseif isfield(data,'hourlyDemandBusQ')
        validateProfileDimensions(data.hourlyDemandBusQ,'hourlyDemandBusQ',nBus,nHours,'Cascades:InvalidReactiveDemandProfile')
    end
    
    %% Check for the existence of dispatch data
    [data.powerOutputDI,~] = loadLocalInput(data,fPath,'powerOutputDI',false,'Cascades:InvalidProfileFile');
    [data.powerOutputND,~] = loadLocalInput(data,fPath,'powerOutputND',false,'Cascades:InvalidProfileFile');
    hasDIProfile = ~isempty(data.powerOutputDI);
    hasNDProfile = ~isempty(data.powerOutputND);

    % The ND profile determines the dispatchable/non-dispatchable split.
    if hasNDProfile
        if size(data.powerOutputND,2) == 2
            data.powerOutputND = repmat(data.powerOutputND(:,1).*data.powerOutputND(:,2),1,nHours);
        end
        nND = size(data.powerOutputND,1);
        if nND > nGen
            error('Cascades:InvalidNonDispatchableProfileRows', ...
                'powerOutputND has %d rows, but data.gen contains only %d generators.',nND,nGen)
        end

        data.gen(1:nGen-nND,DIS) = 1;
        data.genDI = data.gen(data.gen(:,DIS)==1,:);
        data.genND = data.gen(data.gen(:,DIS)==0,:);
    else
        data.gen(:,DIS) = 1;
        data.genDI = data.gen;
        data.genND = [];
    end

    % A dispatch method is relevant only when a DI schedule is provided.
    if hasDIProfile
        validateProfileDimensions(data.powerOutputDI,'powerOutputDI',size(data.genDI,1),nHours,'Cascades:InvalidDispatchableProfile')
        [disMethod,hasDisMethod] = loadLocalInput(data,fPath,'disMethod',false,'Cascades:InvalidProfileFile');
        if iscell(disMethod) && isscalar(disMethod)
            disMethod = disMethod{1}; % Excel/ODS sheets are imported as a one-cell value
        end
        if ~hasDisMethod || isempty(disMethod)
            data.disMethod = 'DC';
            disp('NOTE: The dispatch method is not provided, thus, it is assumed to be DC.')
            disp('      You are encureged to check it and provide the correct one.')
        elseif ~((ischar(disMethod) && isrow(disMethod)) || (isstring(disMethod) && isscalar(disMethod))) || ...
                ~any(strcmp(disMethod,{'AC','DC'}))
            error('Cascades:InvalidDispatchMethod','disMethod must be either ''AC'' or ''DC''.')
        else
            data.disMethod = char(disMethod);
        end
    end
    if hasNDProfile
        validateProfileDimensions(data.powerOutputND,'powerOutputND',size(data.genND,1),nHours,'Cascades:InvalidNonDispatchableProfile')
    end

    %% Add reserves if they exist
    [data.reserves,~] = loadLocalInput(data,fPath,'reserves',false,'Cascades:InvalidReserveFile');
end


% Load an embedded input or its same-named MAT-file from cp.fPath.
function [value,isPresent] = loadLocalInput(data,fPath,fieldName,isRequired,errorID)

    % An embedded field, including an empty one, takes precedence over a file.
    if isfield(data,fieldName)
        value = data.(fieldName);
        isPresent = true;
        return
    end

    inputFile = fullfile(fPath,[fieldName '.mat']);
    if ~isfile(inputFile)
        if isRequired
            error(errorID,'The required input file %s does not exist.',inputFile)
        end
        value = [];
        isPresent = false;
        return
    end

    try
        loadedInput = load(inputFile,fieldName);
    catch fileError
        error(errorID,'The file %s could not be loaded: %s',inputFile,fileError.message)
    end
    if ~isfield(loadedInput,fieldName)
        error(errorID,'The file %s does not contain %s.',inputFile,fieldName)
    end

    value = loadedInput.(fieldName);
    isPresent = true;
end


% Validate the required row count and hourly dimension of an input profile.
function validateProfileDimensions(profile,fieldName,expectedRows,expectedHours,errorStem)

    if size(profile,1) ~= expectedRows
        error([errorStem 'Rows'],'%s has %d rows, but %d are required.',fieldName,size(profile,1),expectedRows)
    end

    if isempty(expectedHours)
        if size(profile,2) == 0
            error([errorStem 'Hours'],'%s must contain at least one hourly column.',fieldName)
        end
    elseif size(profile,2) ~= expectedHours
        error([errorStem 'Hours'],'%s has %d hourly columns, but %d are required.',fieldName,size(profile,2),expectedHours)
    end
end
