function [ data, cp ] = createDS( obj, interData, nargin )
% CREATEDS constructs the system data structure and updates input parameter 
% data fields in accordance to the Cascades module.
%
% Both options of the Cascades algorithm utilization are covered, i.e., the
% Integrated and the Stand-alone operation. For more info on the required
% data inputs open readSys.m script and closely follow the given instructions.
% 
% The function is also updating the input parameters, i.e. is loading the  
% reference data and is selecting the list of hours and contingencies.
% Additionally performs parameter correction based on the selected
% simulation requirements

% Inputs:
% rawData       the raw form of the power system data
% cp            the algorithm control parameters

% Outputs:
% data          a data structure containing all system data including the power dispatch if it exists
% cp            the updated control parameter structure

%% History of changes/modifications/upgrades
% When              % Who               % What
% 00.02.2019        B. Gjorgiev         Created
% 00.05.2025        B. Gjorgiev         Restructured to include 2 functions
% 27.07.2026        B.Gjorgiev          Aligned retained contingencies with accepted CentIv grids
% 22.10.2026        B.Gjorgiev          Loaded the selected system by full path (assisted by Codex, Astra 6.0)
% 01.12.2026        B.Gjorgiev          Resolved selective Q-limit support before parallel simulations (assisted by Codex, Astra 6.0)

%% Instructions for data structure creation
    
    % The power system data structure should contain at minimum:
    %  * data.bus       [Nbus  * 13]
    %  * data.gen       [Ngen  * 21]
    %  * data.branch    [Nline * 13]
    %  * data.gencost   [Ngen  *  7]
    % NOTE: The data structure must be the same format as the MATPOWER mpc structure!!!
    % However, in respecting the mpc structure, the grid data can be
    % provided in .m, .xlsx, and .ods. The file name must be System (.m, .xlsx, .ods)
    % As an example, check the files in the existing Power_system data
    % folders. The .m is the fastest option, the others are significantly
    % slower. If you insist to use anything else than .m, to speed up the
    % data loading step, store the time series data (demand per bus,
    % dispatch) in to .mat files.
    
    % NOTE: If data of costs and length of lines build/upgrade exists,
    % additional columns in the branch data must be added at position 22  
    % and 23. The columns between 14 to 21 are all zero columns and used
    % later in the simulations. Additional at position 24, the branch TYPE
    % is added, i.e., AC==0, DC==1;
    
    % For the expansion planning model an additional structure of potential
    % new branches to be built can be added in the data structure in the same
    % format as the data.branch structure (look below):
    %  * data.branchCand [Nline * 13] without costs, [Nline * 23] with costs
    % NOTE! The status of these branches must be zero, i.e., offline.
    
    % For the load demand per bus the following structure should be given:
    %  * hourlyDemandBus [Nbus * Nhours]
    % If limited data exist, check the LoadPerBus.m (13_Suport_functions).
    % It can be used to create the load demand per bus, if the total load
    % demand curve exists and if a single snapshot of the demand per bus is
    % given.
    % If the reactive load demand per bus is available, it should be given:
    %  * hourlyDemandBusQ [Nbus * Nhours]
    
    % If dispatchable and non-dispatchable units power output, and reserves  
    % exist must be in the following format:
    %  * powerOutputDI [Nunits * Nhours]
    %  * powerOutputND [Nunits * Nhours]
    % Alternative to the above non-dispatchable unit power output, one can
    % provide the installed unit capacity and its capacity factor:
    %  * powerOutputND [Rpower, factor]
    %  * reserves [Nunits * Nhours]; additional field must exist for 
    %              each reserve type: Rone_pos; Rone_neg; Rtwo_pos; 
    %              Rtwo_neg; Rthr_pos; Rthr_neg). The reserves order must
    %              be the same as the order of the dispatchable units.
    % If you provide a generation dispatch (data.powerOutputDI), you must 
    % specify which method is used, i.e., AC such that the dispatch 
    % includes the losses in the network (Pg = Pd + Ploss) or DC such that  
    % the dispatch is equal to the demand (Pg = Pd)
    %  * disMethod ('AC' or 'DC, e.g., disMethod = 'AC')
    
    % NOTE! The dispatchable and non-dispatchable unit data must be ordered
    % in the data.gen such that first come the dispatchable units and then
    % the non-dispatchable units!!! The power output structures must have
    % the same order as in the data.gen field!!!
    % NOTE! The generation output of the dispatchable and non-dispatchable
    % units must be given in a separate structures. Having this information 
    % we add additional column in the data.gen structure (index DIS) where 
    % one stands for dispatchable units and zero stands for 
    % non-dispatchable units.
    % NOTE! Currently the cascading failure model supports only two reserve 
    % types. If more than two exists, combine the primary and secondary
    % reserves in one field, i.e., Rone_pos + Rtwo_pos; Rone_neg + Rtwo_neg.
    
        
    %% %%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
    %                                                                     %
    %           CREATE THE DATA STRUCTURE                                 %
    %                                                                     %
    %%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
    disp(' ')
    %% Initialize
    cp = obj.cp;
    

    if nargin < 3
        %% The data formatting for the Cascades in a stand-alone mode 
        % Get the raw data
        switch cp.datSour
            case 1 % from folder
                % Get system data from .m file
                if isfile(strcat(cp.fPath,'/','System.m'))
                    % Read the system file (mpc)
                    gridData = loadcase(fullfile(cp.fPath,'System.m'));
                % Get data from .xlsx file
                elseif isfile(strcat(cp.fPath,'/','System.xlsx'))
                    systemFile = fullfile(cp.fPath,'System.xlsx');
                    Sheets = sheetnames(systemFile);
                    nSh    = length(Sheets);
                    gridData = [];
                    for i = 1 : nSh
                        sheeti   = Sheets{i};
                        xlsxData = readtable(systemFile, 'Sheet', sheeti,'VariableNamingRule','preserve');
                        xlsxData = xlsxData{:,:};
                        gridData.(sheeti) = xlsxData;
                    end
                % Get system data from .ods file
                elseif isfile(strcat(cp.fPath,'/','System.ods'))
                    systemFile = fullfile(cp.fPath,'System.ods');
                    Sheets = sheetnames(systemFile);
                    nSh    = length(Sheets);
                    gridData = [];
                    for i = 1 : nSh
                        sheeti  = Sheets{i};
                        odsData = readtable(systemFile, 'Sheet', sheeti,'VariableNamingRule','preserve');
                        odsData = odsData{:,:};
                        gridData.(sheeti) = odsData;
                    end
                else
                    error('The system data file is not existing!')
                end

                % Create the final data structure
                [ data ] = stda2CascadesLF( gridData, cp );
            case 2 % from database
                [ data ] = stda2CascadesDB( cp ); 
            case 3 % hybrid
                error('Cascades:UnsupportedDataSource', ...
                    'Hybrid data input is not implemented. Select datSour = 1 (local) or 2 (database).')
        end
        
        
    elseif nargin >= 3
        %% The Cascades interfaced with the eMark/CentIv models from the Nexus-e project
        % Used only if integrated with a dispatch/market model
        % Load data or set an interface with the providing model/algorithm
        
        % Get the reference Demand Not Served (DNS) and Number of Line Failures (NLF) from the DB      
        refSec = select(cp.conn,['SELECT * FROM ',cp.conn.DataSource,'.securityref']);
        dns = cellfun(@str2num,refSec.DNS_vals,'UniformOutput',false);
        nlf = cellfun(@str2num,refSec.NLF_vals,'UniformOutput',false);
        % Add the DNS and NLF into a Ref structure
        % obj.cp.Ref.dnsMw = dns{1}';
        % obj.cp.Ref.dnsNo = 0;
        % obj.cp.Ref.nlf = nlf{1}';
        
        % Create the final structure for Cascades to use
        if ~isempty(interData.eMark)
            [ data ]     = eMark2Cascades( interData.eMark );   % The eMark interface data is default
        else
            [ data, cp ] = CentIv2Cascades( obj, interData.CentIv );  % The CentIv interface data is optional
        end
        % NOTE: To be modified!!! Once the new eMark interface is built, 
        % both data sets will enter the same script, where the data will
        % be combined.
        
        % Update the zone number
        if isfield(interData, 'SwissZoneNum') && ~isempty(cp.zones)
            cp.zones = interData.SwissZoneNum;
        elseif isfield(data,'SwissZoneNum')
            cp.zones = data.SwissZoneNum;
        else
            disp(' ')
            disp('No zone number is provided by eMark/CentIv, check if the zone number set in configNexuse.m is correct!')
        end
        % NOTE: When a single zone number is provided in configNexuse.m the
        % zone number is changed to the zone number of Switzerland,
        % provided by the eMark model.
        
        %+++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++%
        % data is the Cascades module ready data structure
        % mpcRem is the removed buses, branches, generators and
        % gencosts from the original mpc structure, i.e. mpc components
        % from the neighboring countries
        % lineCond is the conditions of lines after the market
        % dispatch, i.e. line overload, line loading, etc.
        %+++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++%
        
        % Print the status of the TS after the dispatch
        % disp(' ')
        if any(data.lineCond.nOverLoad)
            disp('Warning! Overloaded lines found with the current generation dispatch!')
            disp(['The maximum number of overloaded lines in one time step is: ', num2str(max(data.lineCond.nOverLoad))])
            disp(['The minimum number of overloaded lines in one time step is: ', num2str(min(data.lineCond.nOverLoad))])
        else
            disp('No overloaded lines found with the current generation dispatch!')
        end
        disp(['The maximum number of lines with capacity over 80% in one time step is: ', num2str(max(data.lineCond.nlineLoaded))])
        disp(['The minimum number of lines with capacity over 80% in one time step is: ', num2str(min(data.lineCond.nlineLoaded))])
        disp(' ')
        
        % Remove the lineCond field to reduce size of the saved results
        % if isfield(data, 'lineCond'),  data.lineCond = rmfield(data, 'lineCond');  end
        
        % The bus, generator, branch and gencost data can be part of data
        % given by the interfaced algorithm, can be red from an .m file 
        % (standard MATPOWER data structure), or taken from a database 
        % connected to Matlab.
        
    else
        error('No data input is provided! Check your data input and try again!')   
    end
    
    %% %%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
    %                                                                     %
    %           UPDATE BRANCH DATA WITH DC AND CANDIDATES                 %
    %                                                                     %
    %%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
    %% Activate or remove DC branches
    [ cp, data ] = acrRemDCbranch( cp, data );

    %% Update the current branch data with the potential branch data
    [ cp, data ] = updateBranchCand( cp, data );
    data = MPTool.ensureBranchColumns(data);

    %% %%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
    %                                                                     %
    %           UPDATE REF. SECURITY, HOURS, AND CONTINGENCIES            %
    %                                                                     %
    %%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
    % Reference DNS/Line failure occurrence
    % Simulation hours and Contingencies
    [ cp ] = selectHC( data, cp );
        
    %% %%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
    %                                                                     %
    %           UPDATE INPUT PARAMETER STRUCTURES AND GIVE WARNINGS       %
    %                                                                     %
    %%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
    [ data, cp ] = updateStructs( data, cp );

    %% Resolve selective AC Q limits before starting parallel simulations
    % Pass the effective setting to all workers and optimizer evaluations,
    % so an unavailable extension is reported once during input preparation.
    if strcmp(cp.symMod,'AC') && cp.enforceQLims == 3
        mpopt = initMPOptions(cp.legacyMatpower,cp.enforceQLims);
        cp.enforceQLims = mpopt.pf.enforce_q_lims;
    end

    %% Align retained contingencies with a newly accepted CentIv topology
    % The retained lists index the previous accepted grid. Align them after
    % all current branch preparation, so data and cp describe the same input.
    if nargin >= 3 && isempty(interData.eMark) && cp.iter > 1 && ...
            ismember(cp.contType,[1 2]) && cp.contBranchSel ~= 0
        cp = updateCentIvContingencies(data,cp,obj.data.branch);
    end
    
end


    %% %%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
    %                                                                     %
    %           FUNCTIONS                                                 %
    %                                                                     %
    %%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
    %% Activate or remove DC branches
    function [ cp, data ] = acrRemDCbranch( cp, data )
        cp.idxDC = [];
        if cp.addDcLine
            % Join AC and DC branches
            [data,cp.idxDC] = MPTool.joinBranches(data);
            % Join the AC and DC candidate branches if any
            data            = MPTool.joinBranchesCand(data);
        else
            % Remove DC lines from branch data
            data = MPTool.removeDcBranches(data);
            % Check DC line flags/settings
            if cp.enforceQLims == 3
                cp.enforceQLims = 0;
                disp('NOTE: Enforcing the Q limits for DC lines is set to 0 (cp.enforceQLims=0), given that DC lines are not considered.')
            end
        end
    end
    
    %% Update the current branch data with the candidate branch data
    function [ cp, data ] = updateBranchCand( cp, data )
        cp.idxCand = []; %initiate line index
        if isfield(cp, 'selMethod') && cp.selMethod == 1 && ...                % if expansion planning is performed
                isfield(cp, 'expMethod') && cp.expMethod == 1 && ...           % if the optimization method is used
                isfield(cp, 'expType') && (cp.expType == 2 || cp.expType == 3) % if expansion type 2 and 3 are selected (both consider building new branches)
            if isfield(data, 'branchCand')                                     % if candidate branches exist
                % Ensure that the potential lines are offline
                data.branchCand(:,11) = 0;
    
                % Join branches; if needed add zero columns to ensure compatible sizes
                nCol1 = size(data.branch,2);
                nCol2 = size(data.branchCand,2);
                if nCol1 < nCol2
                    data.branch = padarray(data.branch, [0 nCol2-nCol1], 0, 'post');
                elseif nCol1 > nCol2
                    data.branchCand = padarray(data.branchCand, [0 nCol1-nCol2], 0, 'post');
                end
                data.branch = [data.branch; data.branchCand];

                % Sort branches
                [data.branch, cp.idxCand] = sortrows(data.branch, [1 2]);
            else                                                               % if no candidate branches exist
                disp('NOTE: List of potential branches does not exist.')
                disp('Two options are available: ')
                disp('   1. Add a list of potential branches in the data structure under the name branchCand.')
                disp('   2. Change the expansion type (expType = 1), thus the algorithm only upgrades the existing branches.')
                error('ERROR: Follow the above provided instructions before running the expansion planning.')
            end
        end
    end
