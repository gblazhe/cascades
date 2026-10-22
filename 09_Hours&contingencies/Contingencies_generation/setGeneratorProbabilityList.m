function [ gfpList, gdpList ] = setGeneratorProbabilityList( gen, gfp, gdp, ...
        gfpSize, gdpSize, gfpSizeType, gdpSizeType, genSizes, contGenSel, genTypes )
% setGeneratorProbabilityList set a list of probabilities of all generators 
% based on generator contingency setting, size, and type

% Inputs:
% gen            [Nbranch x Nproperties] generator data
% gfp            generator failure probability
% gdp            generator derated probability

% Outputs:
% 

%% History of changes/modifications/upgrades
% When              % Who               % What
% 17.08.2023        B. Gjorgiev         Created
% 07.12.2025        B. Gjorgiev         Updated for a wide range of gen technologies.
% 22.10.2026        B. Gjorgiev         Corrected size/type fallback selection (assisted by Codex, Astra 6.0)

    %% Execute
    PMAX       = 9;
    U_TYPE     = 35;
    % 1 for using constant generator failure probability (the single values provided above)
    % 2 for using varying generator failure probability (by size)
    % 3 for using varying generator failure probability (by size and type)

    % Set a list of probabilities of all generators based on branch contingency setting, data, and type
    % Initialize
    nGenerator = size(gen,1); % Number of generators
    gfpList    = zeros(nGenerator,1);
    gdpList    = zeros(nGenerator,1);
    % Constant generator failure probability
    if contGenSel == 1
        % Set the gen failure probability list
        gfpList    = gfpList + gfp;
        % Set the gen derated probability list
        gdpList    = gdpList + gdp;
    
    % Failure probability by size
    elseif contGenSel == 2
        % Populate the lists for failure and derated probabilities
        for i = 1 : size(gen,1)
            % Find to which power range the generator belongs
            idsize = find(gen(i,PMAX) <= genSizes,1);
            if isempty(idsize), continue, end
            % Add the corresponding failure probability
            gfpList(i) = gfpSize(idsize);
            % Add the corresponding derated probability
            gdpList(i) = gdpSize(idsize);
        end

        % Replace the zero values with the averaged (single steady state values)
        % i.e., the existing size data does not cover a generator size 
        gfpList(gfpList==0) = gfp;
        gdpList(gdpList==0) = gdp;
    
    % Failure probability by size and type
    elseif contGenSel == 3
        % Populate the lists for failure and derated probabilities
        for i = 1 : size(gen,1)
            % Find to which power range the generator belongs
            idsize = find(gen(i,PMAX) <= genSizes,1);
            if isempty(idsize), continue, end
            % Get the gen type
            gtyp = gen(i,U_TYPE);
            % Get the corresponding values in genTypes 
            gtypeTab = find(gtyp == genTypes);
            % If the generator type does not exist in the genTable, use
            % only the first digits (e.g., all Coal/Thermal gens are together(Type 1))
            genTypesTemp = floor(genTypes./ 10.^floor(log10(genTypes))); % get first digits in genTypes
            if isempty(gtypeTab)
                gtyp = floor(gtyp / 10^(floor(log10(gtyp)))); % get first digit of the type of plant "i"
                gtypeTab = find(gtyp == genTypes);
                if isempty(gtypeTab)
                    gtypeTab = find(gtyp == genTypesTemp);
                end
            end
            if numel(gtypeTab) ~= 1, continue, end
            % Add the corresponding failure probability
            gfpList(i) = gfpSizeType(gtypeTab,idsize);
            % Add the corresponding derated probability
            gdpList(i) = gdpSizeType(gtypeTab,idsize);
        end

        % Replace the zero values with the averaged (single steady state values)
        % i.e., the existing size data does not cover a generator size/type 
        gfpList(gfpList==0) = gfp;
        gdpList(gdpList==0) = gdp;
    end
end

