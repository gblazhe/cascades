function [ wspace, conn ] = estabConn( dbName, scenNo )
% ESTABCONN establishes the connection to the source of data, i.e. a local
% folder or a MySQL database

% Inputs:
% dbName          the name of the database

% Outputs:      
% cfsResults    a data structure containing all relevant results from the CFS

%% History of changes/modifications/upgrades
% When              % Who               % What
% 12.12.2019        B.Gjorgiev          Created

    %% Database connector
    if ~isempty(dbName)
        % Call names and passwords
        [name,password,server] = namesPass();
        
        % Establish connection
        conn = database(dbName,name,password,'Vendor','MySQL','Server',server); 

        % Scenario data
        try
            Data = select(conn,['SELECT * FROM ',conn.DataSource,'.scenarioconfiguration']);
        catch
            error('A connection to the databse is not established! Check the database name and the availability of the datbase storage!')
        end
        scenId   = double(Data.idScenario(scenNo,1)); % Scenario ID
        scenYear = double(Data.Year(scenNo,1));       % Scenario year
        scenName = Data.name(scenId);                 % Scenario name

        disp(' ')
        disp(['The Scenario ID is: ', num2str(scenId), ', corresponding to Scenario year ', num2str(scenYear), '.'])
    else
        conn     = [];
        scenId   = [];
        scenYear = [];
        scenName = [];
        rootDir  = [];
    end
    
    % Create initialization structure
    wspace.scenId   = scenId;
    wspace.scenYear = scenYear;
    wspace.scenName = scenName;
    wspace.dbName   = dbName;
    try  wspace.rootDir  = rootDir;  catch,  wspace.rootDir = [];  end
end

