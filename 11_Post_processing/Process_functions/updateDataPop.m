function [ data, cp ] = updateDataPop( data, cp, pop, i )
% updateDataPop updates the data set and the input parameters for each
% solution from the population.

% Inputs:
% data          a data structure containing all of the power system data
% cp            a data structure containing all of the control parameters
% pop           [popsize x Nvar] a population of possible solutions for the selected method
% i             iteration counter i = 1 : popsize

% Outputs:      
% data          updated data structure containing all of the power system data
% cp            updated data structure containing all of the control parameters

%% History of changes/modifications/upgrades
% When              % Who               % What
% 08.05.2019        B.Gjorgiev          Created
% 29.07.2026        B.Gjorgiev          Added vulnerability chromosome validation
% 22.10.2026        B.Gjorgiev          Applied full calibration rows and shared rating updates (assisted by Codex, Astra 6.0)

    %% Initialize parameters
    bus             = data.bus;             % bus data    
    branch          = data.branch;          % branch data
    adjustedRating = data.adjustedRating; % branch data with adjusted line ratings
    selMethod       = cp.selMethod;         % selected method
    nC              = cp.nC;                % number of contingencies
    nH              = cp.nH;                % number of load points (hours)
    calPar          = cp.calPar;            % calibration parameter
    btrb            = cp.btrb;              % branch threshold boundaries
    bfp             = cp.bfp;               % branch failure probability
    contType        = cp.contType;          % type of contingencies for expansion
    
    %% Update the data/input structures
    switch selMethod
        % Expansion planning
        case 1
            % Generate the population of transmission system configurations
            [data.branch, idxNew] = updateBranch( pop(i,:), branch );
            data.adjustedRating   = updateBranch( pop(i,:), adjustedRating );
            % Update / Select contingencies
            if contType == 1
                % Correct the indexing of the initial contingencies based on
                % the branch data update (for solution "i")
                for n = 1 : nH
                    contBranchList = cp.contBranchList{n};
                    for j = 1 : nC
                        % Branch contingency list
                        bcSet = contBranchList{j}; % single contingency set
                        for k = 1 : length(bcSet)
                            bcSet(k) = idxNew(bcSet(k)); % update the indexing of the set
                        end
                        contBranchList{j} = bcSet; % update the set in the list
                    end
                    cp.contBranchList{n} = contBranchList; % update the list for each hour
                end
                % Correct the indexing of the the list of branch probabilities (for solution "i")
                bfpList        = cp.bfpList;
                [ cp.bfpList ] = updateProbabList( pop(i,:), bfpList );
            else
                % Create new list of contingencies for the solution "i"
                [ cp.contBranchList, cp.contGenList, cp.contGenListDer, cp.bfpList, cp.gfpList, cp.gdpList ] = ...
                    selectContingencies( cp, bus, data.branch, data.gen, bfp );
            end
            
        % Calibration
        case 2
            data = applyCalibrationRatings(data,cp,pop(i,:));
            if calPar ~= 1
                if calPar == 2
                    probabilities = pop(i,:);
                else
                    probabilities = pop(i,size(btrb,1)+1:end);
                end
                [ cp.contBranchList, cp.contGenList, cp.contGenListDer, cp.bfpList, cp.gfpList, cp.gdpList ] = ...
                    selectContingencies( cp, bus, branch, data.gen, probabilities );
            end

        % Max DNS search
        case 3
            % Get the set of contingencies for solution "i" from the population
            setMD = pop(i,:)';
            if ~isnumeric(setMD) || ~isreal(setMD) || any(~isfinite(setMD)) || ...
                    any(setMD < 1) || any(setMD ~= round(setMD)) || any(setMD > numel(cp.idxBrMD))
                error('Cascades:InvalidVulnerabilityPopulation', ...
                    'Vulnerability chromosomes must contain integer positions within cp.idxBrMD.')
            end
            if numel(unique(setMD)) ~= numel(setMD)
                error('Cascades:DuplicateVulnerabilityContingency', ...
                    'A vulnerability chromosome cannot select the same branch more than once.')
            end
            % Update the with the correct line indexing
            setMDcor = cp.idxBrMD(setMD);
            % Duplicate the same set nH times
            cont = repmat(setMDcor,1,cp.nH);
            % Create a cell array in the same format as cp.contBranchList 
            % and replace it with the contingencies from the population
            cp.contBranchList = num2cell(num2cell(cont,1));
            % Set the number of contingencies equal to 1
            cp.nC = 1; % only a single set of contingencies is tested every hour
            % Temporarily change the Method type to run the CFS simulations
            cp.selMethod = 0;
            % Record the change to method
            cp.selMethodchange = 1;
            
    end
end
