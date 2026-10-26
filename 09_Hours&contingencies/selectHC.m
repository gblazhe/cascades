function [ cp ] = selectHC( data, cp )
%The function is loading the reference data and is selecting the list of 
%hours and contingencies

% If no reference data for the DNS/Line failure occurrence exists, the
% algorithm will continue performing the cascading failure simulations and
% the expansion planning. As of the latter the algorithm will use the 
% results from the last run of the cascading failure model and use the CCDF
% as a reference to perform the expansions, with the goal of maximizing the
% security of supply.

% If no reference Hours and Contingency list exists and you select to load
% them, i.e. simHType = 7 and contSel = 3, the algorithm will give warning
% and continue by automatically setting simHType = 5 and conSel = 2. However, 
% if you think you have set the correct link, double check the correctness of
% the link name.

% By default the algorithm will select refHC as the reference data for
% hours and contingencies. Also, based on the selected CFS model the
% algorithm will search for the corresponding refDL, i.e. if symMod is 'AC',
% the algorithm will search for the refDL_AC in the corresponding power
% system folder. If the data does not exist, all parameters of refDL will
% be empty fields.

% The cp.comRef option allows the user to choose different reference data 
% by providing the corresponding mat file name (See config files).

% Inputs:
% data          data structure containing all of the power system data
% cp            data structure containing all of the control parameters

% Outputs:      
% cp            updated data structure containing all of the control parameters

%% History of changes/modifications/upgrades
% When              % Who               % What
% 00.00.2017        B. Gjorgiev         Created
% 00.07.2022        J. Wengler          Updated to include generator contingencies
% 05.07.2023        B. Gjorgiev          Small updates/changes regarding contingency settings
% 29.07.2026        B.Gjorgiev          Initialized optional loaded-reference metadata
% 22.10.2026        B.Gjorgiev          Propagated selected hour counts before contingency generation (assisted by Codex, Astra 6.0)
% 22.10.2026        B.Gjorgiev          Isolated reference files and saved retained inputs (assisted by Codex, Astra 6.0)
% 25.10.2026        B.Gjorgiev          Checked loaded reference DNS mode (assisted by Codex, Astra 6.0)

    %% Input data check
    if isfield(cp, 'assignSR'), return; end % when the Simple CFS is executed the simHours are already provided
    
    %% Initialize
    nH                  = cp.nH;                    % number of simulation hours
    nC                  = cp.nC;                    % number of contingencies per hour
    hourSel             = cp.hourSel;               % the type of hours selection
    bfp                 = cp.bfp;                   % line failure probability
    saveRef             = cp.saveRef;               % save reference inputs (hours and contingencies; DNS and Line failure occurrence) 
    fPath               = cp.fPath;                 % folder path where reference hours and contingencies are saved
    symMod              = cp.symMod;                % the selected CFS model
    comRef              = cp.comRef;                % comparisons of obtained results with reference data
    bus                 = data.bus;                 % bus data
    branch              = data.branch;              % AC and DC branch data
    gen                 = data.gen;                 % gen data
    ZONE                = 11;                       % the column number pointing to the zones in which a bus belongs
    U_TYPE              = 35;                       % the column number pointing to the generator type
    hrco                = [];                       % reference hours/contingencies metadata, when loaded
    
    %% Failure data files
    contBranchFileName = 'branchFailureParameters.xlsx';
    contGenFilename    = 'generatorFailureParameters.xlsx';

    %% Check the settings of the contingencies
    % Create new contingencies in case we use different list of 
    % contingencies for each solution of the population
    if cp.selMethod == 1 && cp.contType == 2 && cp.contSel == 3
        disp('NOTE: The contingennies selection mode, cp.contSel, is changed to 2, ')
        disp('      beacuse the contingency type, cp.conType, is set to 2, ')
        disp('      which denotes that we intend to use random contingencies during the expansion optimization.')
        cp.contSel = 2; 
    end
    contSel = cp.contSel; % the type of contingencies selection   

    % If branch and generator contingencies are switched off, a warning is displayed
    % If branch contingencies are switched off, a warning is displayed
    if cp.contGenSel == 0 && cp.contBranchSel == 0
        disp('NOTE: Both Branch and Generator contingencies are switched off. ')
        disp('      Overriding Branch choice: Running cascades with only Branch contingencies!')
        cp.contBranchSel = 1;
    end

    % If the selection of hours and contingencies is out of the expected options, error is displayed
    if hourSel<1 || hourSel>7 || contSel<1 || contSel>3
        error('ERROR: hourSel or contSel are out of expected bounds: (1<=hourSel<=7; 1<=contSel<=3)!')
    end

    %% Check selected zones
    if ~isempty(cp.zones)
        allZones = unique(data.bus(:,ZONE));
        if ~all(ismember(cp.zones,allZones))
            cp.zones = allZones;
            disp('NOTE: Some or all of the provided zone numbers are incorrect! ')
            disp('      The zones are changed to all zones!')
        end
    else
        cp.zones = unique(bus(:,ZONE));
    end
    
    %% Set the selected reference data
    if ~isempty(comRef) && cp.selMethod ~= 3
        if ~isempty(comRef{1}) && ~isempty(comRef{2})
            % Set here the link to the reference Risk curves (DNS & Line failure occurrence)
            refDL  = char(strcat(comRef(1),'.mat'));
            if ~isfile(strcat(fPath,'/',refDL))
                disp(['NOTE: The selected ', comRef{1}, '.mat file does not exist! '])
                disp('      A default file will be selected!')
                refDL = '.mat';
            end
            
            % Set here the link to the reference Hours and Contingency list
            refHC  = char(strcat(comRef(2),'.mat'));     
            if ~isfile(strcat(fPath,'/',refHC))
                disp(['NOTE: The selected ', comRef{2}, '.mat file does not exist! '])
                disp('      A default file will be selected!')
                refHC = '.mat';
            end
        elseif ~isempty(comRef{1}) && isempty(comRef{2})
            % Set here the link to the reference Risk curves (DNS & Line failure occurrence)
            refDL  = char(strcat(comRef(1),'.mat'));
            if ~isfile(strcat(fPath,'/',refDL))
                disp(['NOTE: The selected ', comRef{1}, '.mat file does not exist! '])
                disp('      A default file will be selected!')
                refDL = '.mat';
            end
            
            % Set here the link to the reference Hours and Contingency list as empty
            refHC = '.mat';
        elseif isempty(comRef{1}) && ~isempty(comRef{2})
            % Set the reference DNS/Line failure occurrence probability as empty
            refDL = '.mat';

            % Set here the link to the reference Hours and Contingency list
            refHC  = char(strcat(comRef(2),'.mat'));
            if ~isfile(strcat(fPath,'/',refHC))
                disp(['NOTE: The selected ', comRef{2}, '.mat file does not exist! '])
                disp('      A default file will be selected!')
                refHC = '.mat';
            end
        end
    else
        refDL = '.mat';
        refHC = '.mat';
    end
    % NOTE: This allows the user to select reference data that is different
    % then the default, i.e. refDL_AC, refDL_DC. The user must provide
    % the correct link to the reference data of interest!
    %
    % This can be also useful if one wants to compare the results 
    % of different CFS models.
    
    %% Load the data for the reference risk curve (historical data or configuration of interest)
    if ~isfield(cp,'Ref')
        if isfile(strcat(fPath,'/',refDL))
            ref = load(fullfile(fPath,refDL));
            Ref = ref.Ref;
            disp(['NOTE: The results are compared against the ', refDL, ' reference data set.'])
        elseif isfile(strcat(fPath,'/refDL_',symMod,'.mat'))
            ref = load(fullfile(fPath,strcat('refDL_',symMod,'.mat')));
            Ref = ref.Ref;
        else
            Ref.dnsNo = [];
            Ref.dnsMw = [];
            Ref.nlf   = [];

            if isfield(cp,'selMethod') && cp.selMethod == 1
                disp('NOTE: No target security data exists (i.e. reference DNS/Line failure occurrence)!')
                disp('NOTE: The first cascading failure simulation results are set as the reference security!')
            elseif cp.selMethod ~= 3
                disp('NOTE: No reference DNS/Line failure occurrence data exists.')
                disp('      Therefore, no comparison with the simulation results is performed.')    
            end
        end
    end
    
    if ~isfield(cp,'Ref'), cp.Ref = Ref; end
    cp = checkDNSReference(cp);

    %% Load reference representative hours/loads and contingencies
    if ~isfield(cp, 'simHours') && ~isfield(cp, 'contBranchList')
        %% Load branch failure probabilities from a file if any
        if isfile(fullfile(fPath,contBranchFileName)) && cp.contBranchSel > 1
            failBranchParams = readmatrix(fullfile(fPath,contBranchFileName));
        else
            failBranchParams = [];
            if cp.contBranchSel > 1 && cp.contSel ~= 3
                disp('NOTE: Branch failure probabilities file is not found! ')
                disp('      We will use the averaged branch failure probability (cp.bfp).')
                cp.contBranchSel = 1;
            end
        end
        % Store in cp the branch parameters
        cp.failBranchParams = failBranchParams;
        
        %% Load hours and contingencies from .mat file
        if hourSel==7 || contSel==3
            % Initialize flag
            fileLoaded = false;
            % If HC are saved with the preferred file name
            if isfile(fullfile(fPath, refHC))
                fileToLoad = fullfile(fPath, refHC);
                fileLoaded = true;
            % If HC are saved with the default file name
            elseif isfile(fullfile(fPath, 'refHC.mat'))
                fileToLoad = fullfile(fPath, 'refHC.mat');
                fileLoaded = true;
            % If none of the above exist
            else
                % Update flags
                hourSel = 5;  cp.hourSel = hourSel;
                contSel = 2;  cp.contSel = contSel;
                
                % Assign hours and contingencies
                hrco           = [];
                simHours       = [];
                contBranchList = [];
                contGenList    = [];
                contGenListDer = [];
                bfpList        = [];
                gfpList        = [];
                gdpList        = [];
                disp('NOTE: Reference Hours and Contingency list is not available!')
                disp('      The cp.simHType is changed to 5 and cp.contSel is changed to 2.')
            end

            if fileLoaded
                % Load file
                hrco           = load(fileToLoad);

                % Assign hours and contingencies
                simHours       = hrco.simHours;
                contBranchList = hrco.contBranchList;
                contGenList    = hrco.contGenList;
                contGenListDer = hrco.contGenListDer;
                bfpList        = hrco.bfpList;
                gfpList        = hrco.gfpList;
                gdpList        = hrco.gdpList;
        
                % If the uploaded list of contingencies is created without the 
                % DC branches and you want to use the same contingencies 
                % with the list of DC branches use the following procedure.  
                [ contBranchList, bfpList ] = updateExistContCand( cp, data, contBranchList, bfpList, ZONE, 'DC' );
                % If the uploaded list of contingencies is created without the 
                % candidate branches and you want to use the same contingencies 
                % with the list of candidate branches use the following procedure.  
                [ contBranchList, bfpList ] = updateExistContCand( cp, data, contBranchList, bfpList, ZONE, 'Cand' );
            end
        else
            hrco           = [];
            simHours       = [];
            contBranchList = [];
            contGenList    = [];
            contGenListDer = [];
            bfpList        = [];
            gfpList        = [];
            gdpList        = [];
        end   

        %% Print a note regarding generator type column
        if cp.contSel == 2 && cp.contGenSel == 3 && ~all(data.gen(:,U_TYPE))
            disp('NOTE: Generator contingency based on generator size and type is selected. ')
            disp('      However, generator type does not exist or is incomplete. ')
            disp('      Overriding setting to only use generator size for contingency generation!')
            cp.contGenSel = 2;
        end
        
        %% Load generator contingency parameters
        % If size (& type) varying generator contingencies are to be used, but
        % the file could not be found, display warning and continue with single
        % steady-state probabilities
        contGenFile = fullfile(fPath,contGenFilename);
        if isfile(contGenFile) && cp.contGenSel > 1
            % Read data for file     
            % Varying generator failure probability by generator size
            failGenParams.failProbBySize     = readmatrix(contGenFile, 'Sheet', 'failure_prob_size', 'Range','B2:B7');
            % Varying generator failure probability by generator size and type
            % Order: Fossil, Hydro, Nuclear, Solar, Wind, Other
            failGenParams.failProbBySizeType = readmatrix(contGenFile, 'Sheet', 'failure_prob_size_type', 'Range','B2:G7');
            % Varying generator transition probability by generator size (operational to derated)
            failGenParams.derProbBySize      = readmatrix(contGenFile, 'Sheet', 'derated_prob_size', 'Range','B2:B7');
            % Varying generator transition probability by generator size and type (operational to derated)
            % Order: Fossil, Hydro, Nuclear, Solar, Wind, Other
            failGenParams.derProbBySizeType  = readmatrix(contGenFile, 'Sheet', 'derated_prob_size_type', 'Range','B2:G7');
            % Generator size categories (between 0 and 50, between 51 and 100, etc.)
            failGenParams.genSizes = readmatrix(contGenFile, 'Sheet', 'gen_size_type_descrpt', 'Range','B2:B7');
            % Generator categories used in the contingency part
            % Order: 1 - Fossil, 2 - Hydro, 3 - Nuclear, 4 - Solar, 5 - Wind, 6 - Other
            failGenParams.genTypes = readmatrix(contGenFile, 'Sheet', 'gen_size_type_descrpt', 'Range','C2:C7');
            % Cumulative distribution function for derated states
            failGenParams.derPDF       = readmatrix(contGenFile, 'Sheet', 'derated_cdf', 'Range','A2:A11' );
            % Derated states
            failGenParams.derStates    = readmatrix(contGenFile, 'Sheet', 'derated_cdf', 'Range','B2:B11');
        else
            failGenParams = [];
            if cp.contGenSel > 1 && cp.contSel ~= 3
                disp('NOTE: Generator failure probabilities file is not found! ')
                disp('      We will use the averaged generator failure probability (cp.gfp).')
                cp.contGenSel = 1;
            end
            if ~isfield(cp, 'gfp') || ~isfield(cp, 'gfpDer')
                error('Generator failure/derated probability data is lacking!')
            end
        end
        % Store in cp the generator parameters
        cp.failGenParams = failGenParams;

        %% Select hours and contingencies
        if hourSel == 7 && contSel == 3
            nH = length(simHours);  
            if iscell(contBranchList{1}) == 0
                clTemp         = cell(1,nH);
                clTemp(:)      = {contBranchList};
                contBranchList = clTemp;
            end
            nC = length(contBranchList{1});
            disp('NOTE: The Hours and Contingencies are loaded from file!')
        elseif hourSel == 7 && contSel ~= 3
            nH = length(simHours);
            cp.nH = nH;
            [ contBranchList, contGenList, contGenListDer, bfpList, gfpList, gdpList ] = ...
                selectContingencies( cp, bus, branch, gen, bfp );
            disp('NOTE: The Hours are loaded from file, and the Contingencies are generated!')
        elseif hourSel ~= 7 && contSel == 3
            nH = length(contBranchList);
            nC = length(contBranchList{1});
            [ simHours, ~ ] = simulHours( data, cp, hourSel, nH );
            disp('NOTE: The Contingencies are loaded from file, and the Hours are generated!')
        else
            [ simHours, nH ] = simulHours( data, cp, hourSel, nH );
            cp.nH = nH;
            [ contBranchList, contGenList, contGenListDer, bfpList, gfpList, gdpList ] = ...
                selectContingencies( cp, bus, branch, gen, bfp );
        end

        %% Check if the loaded contingencies do not exceed the number of components
        % Branches
        if ~isempty(contBranchList)
            [ maxCI ] = maxInCC( contBranchList );
            if maxCI > size(branch,1)
                disp(' ')
                error('ERROR: The uploaded contingencies contain branch indices that are higher than the number of branches! Load the correct data, or change cp.contSel to 1 or 2.')
            end
        end

        % Generators
        if ~isempty(contGenList)
            [ maxGI ] = maxInCC( contGenList );
            if maxGI > size(data.gen,1)
                disp(' ')
                error('ERROR: The uploaded contingencies contain generator indices that are higher than the number of generators! Load the correct data, or change cp.contSel to 1 or 2.')
            end
        end
    end

    %% Write obtained results in the control parameter data structure (cp)
    if ~isfield(cp, 'Ref'),   cp.Ref  = Ref;   end
    if ~isfield(cp, 'hrco'),  cp.hrco = hrco;  end
    if ~isfield(cp, 'simHours') && ~isfield(cp, 'contBranchList')
        cp.nH             = nH;             % the number of simulation hours (loading conditions)
        cp.simHours       = simHours;       % the simulation hours
        cp.nC             = nC;             % the number of contingencies per simulation hour
        cp.contBranchList = contBranchList; % the branch contingency list
        cp.contGenList    = contGenList;    % the generator contingency list
        cp.contGenListDer = contGenListDer; % the generator derated contingency list
        cp.bfpList        = bfpList;        % the branch failure probability list
        cp.gfpList        = gfpList;        % the generator failure probability list
        cp.gdpList        = gdpList;        % the generator derated probability list
    end
    
    %% Save copies, i.e. data input for reference hours and contingencies
    if saveRef.HC == 1
        referenceHC = struct;
        for field = {'simHours','contBranchList','contGenList','contGenListDer', ...
                'bfpList','gfpList','gdpList'}
            referenceHC.(field{1}) = cp.(field{1});
        end
        save(fullfile(fPath,'refHC.mat'),'-struct','referenceHC');
    end
    
    %% Check if the loaded contingencies do not exceed the number of branches in the gird
    function [ maxCI ] = maxInCC( contBranchList )
        maxCI = 0;
        for i = 1 : length(contBranchList)
            c1 = contBranchList{i}; % get the array of cells
            for j = 1 : length(c1)
                c2 = c1{j}; % get the nested cell in the array
                if max(c2) > maxCI
                    maxCI = max(c2); % store the maximum
                end
            end
        end
    end
end

function [ contBranchList, bfpList ] = updateExistContCand( cp, data, contBranchList, bfpList, ZONE, type )
    if isfield(cp,strcat('idx',type)) && ~isempty(cp.(['idx',type]))
        for n = 1 : length(contBranchList)
            contBranchListN = contBranchList{n};
            for i = 1 : length(contBranchListN)
                bcSet = contBranchListN{i}; % single contingency set
                for j = 1 : length(bcSet)
                    bcSet(j) = find(bcSet(j)==cp.(['idx',type])); % update the indexing of the set
                end
                contBranchListN{i} = bcSet; % update the list for each hour
            end
            contBranchList{n} = contBranchListN;
        end
        % Redo the branch failure probability list
        [ bfpList ] = setBranchProbabilityList( data.bus, data.branch, cp.bfp, cp.failBranchParams, cp.contBranchSel, ZONE );
    end

    % NOTE: This function is not the same as updateExistCont in runEPlist.m, 
    % which is a modification of this one. This function updates the list 
    % considering new branches (including non-existent corridors).
end
