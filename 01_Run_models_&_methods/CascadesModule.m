%% ====================================================================== %
%                              CASCADES                                   %
%    A PLATFORM FOR POWER SYSTEM SECURITY ANALYSYS AND GRID EXPANSION     %
%_________________________________________________________________________%
% @RRE Lab, ETH Zurich
% Developed by:       Blazhe Gjorgiev
% Major contributors: Andrej Stankovski 
% Other contributors: Behnam Akbari, Bing Li, Joe Wengler, Alexander David, 
%                     Giovanni Sansavini. Other contributors are acknowledged 
%                     within the individual functions/scripts, where their  
%                     specific contributions are indicated.
% Contact:            Blazhe Gjorgiev,    gblazhe@ethz.ch
%                     Andrej Stankovski,  andrejst@ethz.ch
%                     Giovanni Sansavini, sansavig@ethz.ch


%% Platform introduction
% The Cascades platform consists of:
% (1) Cascading failure simulation (CFS) model
% (2) Transmission system expansion planning (EP) method
% (3) Power system vulnerability method (SV)
% (4) Method for calibration of the CFS model (MC)

% The CFS model is the core of the platform. All the methods use the CFS to 
% evaluate their objective. 

%% Cascades platform class
% The Cascades class is wrapper of the Cascades platform. It contains of:
% (1) Object construct
% (2) Run method
% (3) Interface data

% Inputs:
% data          a data structure containing all of the power system data
% cp            a data structure containing all of the control parameters
% nargin        a Number of function input arguments

% Outputs:      
% cfsResults    a data structure containing all relevant results from the CFS

%% History of changes/modifications/upgrades
% When              % Who               % What
% 12.12.2019        B.Gjorgiev          Created / Modified from a previous version
% 00.08.2020        B.Gjorgiev          Upgraded with CentIv-Cascade interface
% 14.01.2025        B.Gjorgiev          The CentIv-Cascades interface updated

% =========================================================================

%% The Cascades class
classdef CascadesModule < handle
    
    properties
        
        cp;    % input parameter structure
        data;  % system data structure
        inpt;  % input from interface
        res;   % results
        stor;  % store results and inputs
        intfa; % store interface outputs
    end
    
    methods
        
        %% %%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
        %%################################################################%
        %                                                                 %
        %         CREATE AN SSA MODULE OBJECT                             %
        %                                                                 %
        %#################################################################%
        %%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
        
        function obj = CascadesModule( wspace, conn, runType, datSour )                        
            %% %%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
            %                                                             %
            %           READ INPUT PARAMETERS                             %
            %_____________________________________________________________% 
            %%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
            addpath(genpath('Cascades'))
            
            %% Stand-alone run of the Cascades module
            if nargin == 4
                switch runType
                    case 1
                        % Store the input parameters
                        obj.cp = configStandAlone(1);
                    case 2
                        % Get the input parameters
                        cp1 = configStandAlone(1);
                        % Get the test contingencies
                        cp2 = configSampleRun();
                        % Store the input parameters
                        obj.cp = catstruct(cp1, cp2);
                        % Store the flag: code is in test mode
                        obj.cp.assignSR = 1;
                end
                % Store the data source type
                obj.cp.datSour = datSour;
                
            end
            
            %% Interfaced run of Cascades
            if nargin == 2 || nargin == 3
                if nargin == 2,  runType = 1;  end % the default run type
                switch runType
                    case 1
                        % Store the control parameters
                        obj.cp = configNexuse(2);
                    case 2
                        error('Cascades:UnsupportedInterfacedSampleRun', ...
                            ['Interfaced sample runs (runType = 2) are not currently supported. ' ...
                             'Use runType = 1 for interfaced execution or runType = 2 in standalone mode.'])
                end
                
                % Initialize the expansion plan
                obj.res.expPlan = [];
                
                % Set CentIv-Cascades interface execution type
                if isfield(wspace, 'centCasIter')
                    obj.cp.centCasIter = wspace.centCasIter;
                else
                    obj.cp.centCasIter = 0; % without iterations (default use)
                end

                % Set EP priority list preferences for the Cascades-CentIv interface
                % Keep/Remove interconnectors
                if isfield(wspace, 'candinterRem')
                    obj.cp.candinterRem = wspace.candinterRem;
                else
                    obj.cp.candinterRem = 0; % do not remove interconnectors from the candidate list
                end
                % Set list size
                if isfield(wspace, 'candListSize')
                    obj.cp.candListSize = wspace.candListSize;
                else
                    obj.cp.candListSize = 40; % default size of 40 lines
                end
                % Set the list type
                if isfield(wspace, 'candListType')
                    obj.cp.candListType = wspace.candListType;
                else
                    obj.cp.candListType = 3; % default type 3 (hybrid list)
                end
                % NOTE: the candidate list is a set of lines provided from
                % Cascades to CentIv. It is a priority list.

                % Initialize iterations
                obj.cp.iter = 0;
            end
            
            %% Store additional information
            % Store the database connector
            obj.cp.conn = conn;
            % Store the scenario ID
            obj.cp.scenId = wspace.scenId;
            % Store the scenario year
            obj.cp.scenYear = wspace.scenYear;
            % Save workspace and DB data struct
            obj.cp.wsDb = wspace;
            % Store the database name / rewrite the folder name
            if ~isempty(conn), obj.cp.dbName = conn.DataSource; end
            % Store run type
            if exist('runType', 'var'),  obj.cp.runType = runType;  else, obj.cp.runType = [];  end
            
        end
        
        %% %%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%  
        %#################################################################%
        %                                                                 %
        %          RUN THE CASCADES PLATFORM                              %
        %                                                                 %
        %#################################################################%
        %%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
        
        function run( obj, eMarkToCascades, CentIvToCascades )
            % Updated iterations (Interfaced execution)
            if nargin >= 3
                % Store counter: used in the iterative execution of CentIv-Cascades
                obj.cp.iter = obj.cp.iter + 1;         
                
                % Check for connection expiration
                try
                    select(obj.cp.conn,['SELECT * FROM ',conn.DataSource,'.scenarioconfiguration']);
                catch
                    % Get the DB vendor name
                    vendorName  = obj.cp.conn.DatabaseProductName;
                    % Re-establish the connection
                    obj.cp.conn = database(obj.cp.wsDb.dbName,obj.cp.wsDb.user,obj.cp.wsDb.pw,'Vendor',vendorName,'Server',obj.cp.wsDb.host);
                end

                % Get data from interface
                interData.eMark  = eMarkToCascades;   % get the interface data from eMark
                interData.CentIv = CentIvToCascades;  % get the interface data from CentIv
                
                % Check if eMark data is given
                if ~isempty(eMarkToCascades)
                    dispDTfromEMark( interData.eMark );        % display info on data transfer from eMark
                else
                    disp('    >>>> eMark interface data is not supplied! <<<<')
                end
                
                % Check if CentIv data is given
                if ~isempty(CentIvToCascades)
                    dispDTfromCentIv( interData.CentIv );     % display info on data transfer from CentIv
                else
                    disp('CentIv interface data is not supplied!')
                end
                
                % Check if any data is given through the interfaces
                if isempty(eMarkToCascades) && isempty(CentIvToCascades)
                    error('No data is coming from the interfaces!');
                end
                
                % Remove the expansion planning option
                if obj.cp.centCasIter == 1 && isempty(eMarkToCascades) && ~isempty(CentIvToCascades) && obj.cp.iter == 1
                    obj.cp.selMethod = 0; % no expansion planning
                elseif obj.cp.centCasIter == 1
                    obj.cp.selMethod = 1; % with expansion planning
                end
                % NOTE: This is only used for the coupled generation and 
                % transmission expansion planning. In this operation only
                % CentIv and Cascades are involved.
                
                % Store the data coming from the interfaces
                obj.inpt.interData = interData;
            end
            
            % Initialize data structure
            if nargin < 3, interData = [];  end
            
            %% %%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
            %                                                             %
            %          SET THE DATA STRUCTURE FOR CASCADES                %
            %_____________________________________________________________%
            %%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
            [ obj.data, obj.cp ] = createDS( obj, interData, nargin );

            %% %%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
            %                                                             %
            %          EXECUTE CASCADING FAILURE SIMULATIONS (CFS) MODEL  %
            %_____________________________________________________________%
            %%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
            [ obj.res.cfsResults ] = runCFS( obj.data, obj.cp );
            
            %% %%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
            %                                                             %
            %          EXECUTE EXPANSION PLANNING                         %
            %_____________________________________________________________%
            %%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%           
            [ obj.res.meResults ] = runMethod( obj.data, obj.cp, obj.res.cfsResults );           
                                    
            %% %%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
            %                                                             %
            %         INTERFACED POST-PROCESSING                          %
            %_____________________________________________________________%
            %%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
            if nargin >= 3 && obj.cp.runType == 1   
                %% Update the cp structure
                if obj.cp.contType == 1 && isfield(obj.res.meResults, 'contBranchList')
                    obj.cp.contBranchList = obj.res.meResults.contBranchList;
                end
                
                %% Return the line rating(s) of the proposed lines to the original
                if ~isempty(obj.res.meResults) && ~isempty(obj.res.meResults.showBran) && obj.cp.btrOPF == 1
                    obj.res.meResults.showBran(:,6) = obj.res.meResults.showBran(:,6)./obj.cp.ltr;
                end
                % NOTE: This update is used only used when the branch ratings 
                % are changed (increased/decreased). In a Nexus-e
                % default use cp.btrOPF should be zero (only setting tripping 
                % thresholds) and not increasing branch ratings.

                %% Summarize the expansion plan
                if ~isempty(obj.res.meResults)
                    % Add the current expansion list from Cascades to the one from the previous iterations
                    obj.res.expPlan = [obj.res.expPlan; obj.res.meResults.showBran];

                    % Add the CentIv expansion list to the combined expansion list
                    if isfield(obj.data, 'branchFromCentIv')
                        obj.res.expPlan = [obj.res.expPlan; obj.data.branchFromCentIv];
                    end
                end
                
                % Set the expansion plan for eMark
                obj.intfa.newBranches = obj.res.expPlan;
                
                % Set the expansion planning list for CentIv
                if ~isempty(obj.res.expPlan)
                    
                    % Get the original TEP given by CentIv
                    tepCentTable = CentIvToCascades.NewLineInvest;
                    % If the Table is empty (no TEP)
                    if isempty(tepCentTable) && width(tepCentTable)==5
                        tepCentTable.LineNum = zeros(0);
                        tepCentTable = movevars(tepCentTable, 'LineNum', 'Before', 'idFromBus');
                    % If the table is not empty
                    else
                        tepCentTable.Properties.VariableNames(1) = "LineNum"; % add a variable name for the first column
                    end
                    % Set model name
                    CentName = table(repmat("CentIv",size(tepCentTable,1),1)); CentName.Properties.VariableNames = "Model";
                    % Add the model name to TEP from CentIv
                    tepCentTable = [tepCentTable CentName];

                    % Get the TEP from Cascades
                    tepCas = obj.res.meResults.showBran;
                    % Create Cascades TEP table
                    idxEP = zeros(size(tepCas,1),1);
                    for i = 1 : size(tepCas,1)
                        a = find(ismember(obj.data.branchInfoTable(:,3:4), ...
                            table(tepCas(i,1),tepCas(i,2),'VariableNames',{'FromNodeNum','ToNodeNum'}),'rows')); % find the index
                        idxEP(i) = a(1); %keep only the first index
                    end
                    % Set the expansion list table
                    tabCasTable = obj.data.branchInfoTable(idxEP,[1 3 4 2]);
                    % Rename the table columns
                    tabCasTable.Properties.VariableNames = ["LineNum","idFromBus","idToBus","LineName"];
                    % Set rank and investment status for TEP from Cascades
                    RankCas = table(ones(size(tepCas,1),1)); RankCas.Properties.VariableNames = "Rank";
                    StatCas = table(ones(size(tepCas,1),1)); StatCas.Properties.VariableNames = "NewInvestment";
                    % Set model name
                    CasName = table(repmat("Cascades",size(tepCas,1),1)); CasName.Properties.VariableNames = "Model";
                    % Add rank, investment status, and model name to TEP from Cascades
                    tabCasTable = [tabCasTable RankCas StatCas CasName];
                    
                    % Combine TEP from Cascades and CentIv
                    expPlanTable = [tabCasTable; tepCentTable];
                    % NOTE: This tables also includes the lines from CentIv
                    % that are not build (i.e., with capacity lower than
                    % 0.5). Such scenario can happen when CentIv uses
                    % linear instead of binary decision variables when
                    % building new lines and transformers.
                else
                    % Assign an empty table
                    expPlanTable = table(zeros(0,5)); % empty table
                end
                % Set the data structure for CentIv
                obj.intfa.expPlanTable = expPlanTable; 
                
                % NOTE: The expansion plan is accumulated with the
                % iterations and as such is provided to both eMark and
                % CentIv. The only difference is the structure of the data.
                % eMark receives the data in a mpc format, while CentIv
                % receives the data in a format tabular format with four
                % columns (Line number, from node, to node, and line name).
                
                %% Create a transmission expansion priority list for CentIv                
                                
                % Get the DNS based and the frequency of trips based lists
                if ~isempty(obj.res.meResults) % from method results
                    list1 = obj.res.meResults.lineDNSList;
                    list2 = obj.res.meResults.lineFreList;
                else % from CFS results
                    list1 = obj.res.cfsResults.lineDNSList;
                    list2 = obj.res.cfsResults.lineFreList;
                end
                
                % Remove intercontectors from the lists
                if obj.cp.candinterRem == 1 && isempty(obj.res.meResults)
                    % Get zone number for each line
                    zone1 = obj.data.bus(arrayfun(@(x) find(obj.data.bus(:,1) == x, 1), obj.data.branch(:,1)), 11);
                    zone2 = obj.data.bus(arrayfun(@(x) find(obj.data.bus(:,1) == x, 1), obj.data.branch(:,2)), 11);
                    
                    % Identify internal lines
                    inttercon = find(zone1 ~= zone2);

                    % Remove interconnectors from both lists
                    list1 = list1(ismember(list1(:,1),inttercon),:);
                    list2 = list2(ismember(list2(:,1),inttercon),:);
                end
                
                % Normalize the lists
                list1(:,2) = list1(:,2)/max(list1(:,2));
                list2(:,2) = list2(:,2)/max(list2(:,2));
                
                % Combine lists
                switch obj.cp.candListType
                    case 1
                        brlist = list1;
                    case 2
                        brlist = list2;
                    case 3
                        brlist = sortrows([list1;list2],2,'descend');
                end
                
                % Remove repeating branches from the list
                [~,un] = unique(brlist(:,1),'stable');
                brlist = brlist(un,:);
                
                % Reduce the list size
                try
                    brlist = brlist(1:obj.cp.candListSize,:);
                catch
                    brlist = brlist(1:size(brlist,1),:);
                    disp(['NOTE: The priority list size is reduced to ', num2str(size(brlist,1)), ' because the original size of the list is smaller.'])  
                end
                
                % Create the priority list for CentiIv
                if ~isempty(obj.res.meResults) % from method results
                    branchList = obj.res.meResults.branch(brlist(:,1),:);
                else
                    branchList = obj.data.branch(brlist(:,1),:);
                end
                idxPriorityList = zeros(size(branchList,1),1);
                for i = 1 : size(branchList,1)
                    a = find(ismember(obj.data.branchInfoTable(:,3:4), ...
                        table(branchList(i,1),branchList(i,2),'VariableNames',{'FromNodeNum','ToNodeNum'}),'rows')); % find the index
                    idxPriorityList(i) = a(1); %keep only the first index
                end
                % Set the expansion list table
                priorityList = obj.data.branchInfoTable(idxPriorityList,[1 3 4 2]);
                priorityList.Rank = brlist(:,2); % add the normalized rank
     
                % Rename the column names according to CentIv's notations
                priorityList.Properties.VariableNames = ["LineNum","idFromBus","idToBus","LineName","Rank"];
                
                % Set the data structure for CentIv
                obj.intfa.priorityList = priorityList;                
                
                %% Remove the database connector to avoid matlab warnings
                % if isfield(obj.cp, 'conn'),  obj.cp = rmfield(obj.cp, 'conn');  end

                %% Store Cascades results at every iteration
                % Store data
                obj.stor{obj.cp.iter}.res           = obj.res;             % cascades results
                obj.stor{obj.cp.iter}.fromInterface = obj.inpt.interData;  % input from the interfaces
                obj.stor{obj.cp.iter}.cp            = obj.cp;              % keep a copy from the input parameters, for printing results
                % Remove unnecessary fields to reduce size
                obj.stor{obj.cp.iter}.fromInterface.CentIv = rmfield(obj.stor{obj.cp.iter}.fromInterface.CentIv,{'NewGenInvest','Demand','Generation','FlowType'});
                %obj.stor{obj.cp.iter}.res.cfsResults       = rmfield(obj.stor{obj.cp.iter}.res.cfsResults,'data');
                %if ~isempty(obj.stor{obj.cp.iter}.res.meResults), obj.stor{obj.cp.iter}.res.meResults = rmfield(obj.stor{obj.cp.iter}.res.cfsResults,'data'); end

                %% Display the final expansion plan
                printEP(obj, obj.cp.iter, interData);

            end
        end
        
        %% %%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
        %                                                                 %
        %         INTERFACE DATA FOR THE eMark MODULE                     %
        %_________________________________________________________________%
        %%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
        function casToEMark = sendToEMark( obj )
            
            % Interface structure - new branches
            casToEMark.newBranches = obj.intfa.newBranches;
            
            % Display interface data structure
            printEP(obj,1)
            
        end
        
        %% %%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
        %                                                                 %
        %         INTERFACE DATA FOR THE CentIv MODULE                    %
        %_________________________________________________________________%
        %%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
        function CascadesToCentIv = sendToCentIv( obj )
            
            % New Branches
            expPlanTable  = obj.intfa.expPlanTable;
            
            % Priority List
            priorityList = obj.intfa.priorityList;
            
            % Set the name of the results directory
            foldername = strcat(obj.cp.wsDb.rootDir, '/Cascades', '/Results', '/CascadesToCentIv_', num2str(obj.cp.wsDb.scenYear));
            % Create the results directory (if does not exist)
            if ~isfolder(foldername),  mkdir(foldername);  end
            
            % Save the folder name for CentIv
            CascadesToCentIv.CascadesResultsFolder = foldername;
            
            % Save the results in Cascades/Results
            if obj.cp.iter == 1
                % Expansion plan
                filename1   = strcat('/expPlanTable.csv');
                fileFolder1 = strcat(foldername, filename1);
                writematrix([],fileFolder1)
                % Priority List
                filename2   = strcat('/priorityList.csv');
                fileFolder2 = strcat(foldername, filename2);
                writetable(priorityList,fileFolder2)
            else
                % Expansion plan
                filename1   = strcat('/expPlanTable.csv');
                fileFolder1 = strcat(foldername, filename1);
                writetable(expPlanTable,fileFolder1)
                % Priority List
                filename2   = strcat('/priorityList.csv');
                fileFolder2 = strcat(foldername, filename2);
                writematrix([],fileFolder2)
            end
            
            % Save the pat in a matlab structure
            % filename   = strcat('/CascadesToCentIv.mat');
            % fileFolder = strcat(foldername, filename);
            % save(fileFolder,'CascadesToCentIv');
            
            % Display interface data structure
            printEP(obj,2)
        end
             
    end
end
