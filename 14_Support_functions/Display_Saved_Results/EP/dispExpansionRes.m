% PRINTscript formats and displays the obtained results of:
% (1) The CFS model results,
% (2) The applied Method results,
% (3) Create gifs of the cascading stages if data exists.

% Inputs:
% res           a data structure containing all of the obtained results
% cp            a data structure containing all of the control parameters
% selMethod     the type of method used
% iter          a indicator used to aacount for the figure number when
%               plotting the results from the CFS and the methods

% Outputs:      displays the results as a function of performed
%               simulations/analyses and selected inputs

%% History of changes/modifications/upgrades
% When              % Who               % What
% 00.00.2018        B. Gjorgiev         Created

    %% Load data
    
    % load('Results');
    res = meResults;
    iter = 4;
    selMethod = 1; % selected method
    posBCS = [10]; % position of the BCS
    % [] for the default
    % 1,2.. for any solution you want to display
    
    %%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
    %%
    %         FORMATING
    %
    %%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
    %% Initialize parameters
    symMod    = cp.symMod; % type of simulation model: AC, DC, ACsto
    dispRe    = cp.dispRe; % display results mode
    if  selMethod == 0
        dnsNo = res.dnsNo;
        dnsMw = res.dnsMw;
        lineFreList = res.lineFreList;
        lineDNSList = res.lineDNSList;
        wosStage = res.wos.outStage;
        wdsStage = res.wds.outStage;
        wosDnsStage = res.wos.dnsStage;
        wdsDnsStage = res.wds.dnsStage;
        branch      = res.data.branch;
    else
        if isempty(posBCS),  posBCS = res.posBCS(1);  end
        showBran = meResults.showBranPop{posBCS};
        costEP = sum(showBran(:,MPTool.brch.COST).*showBran(:,MPTool.brch.LENGTH));
        dnsNo = res.dnsNoND{posBCS}; % normalized DNS
        dnsMw = res.dnsMwND{posBCS}; % DNS in MW
        lineTripped = res.lineTrippedND{posBCS};
        lineFreList = res.lineFreListND{posBCS};
        lineDNSList = res.lineDNSListND{posBCS};
        wosStage = res.wosND(posBCS).outStage;
        wdsStage = res.wdsND(posBCS).outStage;
        wosDnsStage = res.wosND(posBCS).dnsStage;
        wdsDnsStage = res.wdsND(posBCS).dnsStage;
        branch      = updateBranch( res.popND(posBCS,:), res.data.branchOrig ); %get the branch data 
        
        if isempty(cp.Ref.dnsNo) || isempty(cp.Ref.dnsMw)
            % DNS
            Ref.dnsNo = cfsResults.dnsNo;
            Ref.dnsMw = cfsResults.dnsMw;
            % Number of line failures
            nlf = cfsResults.lineTripped;
        end
        [ res.disDiff ] = dEstimation( dnsNo, dnsMw, lineTripped, cp, Ref );
    end
    
    %% Define branch legend: for Expansion planning and max DNS search
    if selMethod ~= 2 && isfield(res, 'showBran')
        if ~isempty(showBran)
            if size(showBran,2) < MPTool.brch.COST
                legendBranch = {'from_bus','to_bus','r','x','b','rateA','rateB',...
                    'rateC','ratio','angle','status','angmin','angmax'};
                colRest = [];
            else
                legendBranch = {'from_bus','to_bus','r','x','b','rateA','rateB',...
                    'rateC','ratio','angle','status','angmin','angmax','cost_km','length'};
                colRest = [MPTool.brch.COST MPTool.brch.LENGTH];
            end
            Tline = array2table(showBran(:,[1:length(legendBranch)-length(colRest),colRest]));
            Tline.Properties.VariableNames = legendBranch;
        else
            disp(' ')
            disp('The system security is adequate, no expnasion is requried!')
            return;
        end
    end
            
    %% Define calibration parameters legend: for Model calibration
    if selMethod == 2
        if cp.calPar == 1
            % Line threshold legend
            legendCali = cell(1, size(cp.btrb,1));
            for mode = 1 : size(cp.btrb,1)  
               legendCali{mode} = sprintf('alpha%d', mode); %1st input of arrayfun, sort of
            end
        elseif cp.calPar == 2
            % Failure probability legend
            legendCali = {'failure_probability'};
        else
            % Line threshold legend
            legendCali1 = cell(1, size(cp.btrb,1));
            for mode = 1 : size(cp.btrb,1)  
               legendCali1{mode} = sprintf('alpha%d', mode); %1st input of arrayfun, sort of
            end
            
            % Failure probability legend
            legendCali2 = {'failure_probability'};
            
            % Combine legends
            legendCali = [legendCali1 legendCali2];
        end
        
        % Create the table
        if strcmp(cp.SOA,'NSGAII') && isfield(res,'fitness')
            Tcali = array2table(res.BCS(1,:));
        else
            Tcali = array2table(res.bestSolution);
        end
        Tcali.Properties.VariableNames = legendCali;
    end
    
    %% Create the table for the max DNS search results
    if selMethod == 3
        % Create variable name
        varName = cell(1,length(res.simHours));
        for i = 1 : length(res.simHours)
            varName{i} = sprintf('hour%d',i);
        end
        Tmd = array2table([res.simHours; res.siDemand; res.DNS]);
        Tmd.Properties.VariableNames = varName;
        Tmd.Properties.RowNames = {'Hour:','Demand:','DNS:'};
    end
    
    %% Get the most important lines for system security
    % (1) The line impact to DNS list
    if size(lineDNSList,1) > 5
        lineDNSList = round(lineDNSList(1:5,:),0);               % select 5 most important lines
    end
    lineSL = [branch(lineDNSList(:,1),1:2), lineDNSList(:,2)];   % the lines with highest importance
    
    % (2) The frequency of line overload list
    if size(lineFreList,1) > 5
        lineFreList = round(lineFreList(1:5,:),0);               % select 5 most important lines   
    end
    lineFL = [branch(lineFreList(:,1),1:2), lineFreList(:,2)];   % the lines with highest importance
    
    % Importance list legend
    legendBraImp = {'from_bus','to_bus', 'importance'};
    
    % Create the tables
    % The line impact to DNS list
    T1sl = array2table(lineSL);
    T1sl.Properties.VariableNames = legendBraImp;
    % The frequency of line overload list
    T2fl = array2table(lineFL);
    T2fl.Properties.VariableNames = legendBraImp;
    
    %% Create the tables for the cascading stages results
    % Create row names
    colTitO = cell(1,size(wosStage,2));
    for i = 1 : size(wosStage,2)
        colTitO{i} = sprintf('stage%d',i);
    end
    colTitD = cell(1,size(wdsStage,2));
    for i = 1 : size(wdsStage,2)
        colTitD{i} = sprintf('stage%d',i);
    end
    % Create tables
    % (1) The cascade with highest number of stages
    T1wos = cell2table([wosStage;wosDnsStage],'VariableNames',colTitO,'RowNames',{'Contingency','DNS(MW)'});
    % (2) The cascade resulting in the highest DNS
    T2wds = cell2table([wdsStage;wdsDnsStage],'VariableNames',colTitD,'RowNames',{'Contingency','DNS(MW)'});        
    
    %% Graphical representation of the cascading stages
%     if isfile(strcat(cp.fPath,'\','coordinates.mat')) && selMethod ~= 2
%         % Load the bus coordinates data
%         cord = load('coordinates.mat');
%         coordinates = cord.coordinates;
%         
%         % Initiate figure properties
%         h = figure('Visible', 'off', 'units', 'normalized', 'outerposition', [0 0 1 1]);
%         axis tight manual % this ensures that getframe() returns a consistent size
%         
%         % Create file names for each method
%         if selMethod == 0
%             filenameD = strcat('highDNS_CFS_',cp.symMod,'_',datestr(now, 'dd-mmm-yyyy HH-MM'),'.gif');
%             filenameS = strcat('highStage_CFS_',cp.symMod,'_',datestr(now, 'dd-mmm-yyyy HH-MM'),'.gif');
%         elseif selMethod == 1
%             filenameD = strcat('highDNS_EP_Method_',cp.symMod,'_',cp.SOA,'_',datestr(now, 'dd-mmm-yyyy HH-MM'),'.gif');
%             filenameS = strcat('highStage_EP_Method_',cp.symMod,'_',cp.SOA,'_',datestr(now, 'dd-mmm-yyyy HH-MM'),'.gif'); 
%         else
%             filenameD = strcat('casStage_MD_Method_',cp.symMod,'_',cp.SOA,'_',datestr(now, 'dd-mmm-yyyy HH-MM'),'.gif');
%         end
%         
%         % Set the path to the folder
%         foldername = strcat('Results\',cp.PS, '\Graphs\');
% 
%         % Create results folder for the corresponding system if it does not exist
%         if ~exist(foldername, 'dir'),  mkdir(foldername);  end
%     
%         % Create GIFs:
%         % (1) The cascade with the most stages
%         % Set folder path and file name
%         fileFolder = strcat(foldername, filenameD);
%         % Create and store gif
%         createGIF( res.data, res.wds, coordinates, h, fileFolder );
%         % (2) The cascade with the highest DNS
%         % Set folder path and file name
%         if selMethod ~= 3
%             fileFolder = strcat(foldername,filenameS);
%             % Create and store gif
%             createGIF( res.data, res.wos, coordinates, h, fileFolder );
%         end
%         close(h)        
%     end
    
    %% Create tables for the Simple run of the CFS model
    if  isfield(cp, 'assignSR')
        % Get demand per bus per hour
        demandBus = res.data.hourlyDemandBus;
        demandBus(demandBus<0) = 0; % remove injections
        % Total demand at each hour
        hourlyDemand = sum(demandBus(ismember(res.data.bus(:,11),cp.zones),:),1);
        siDemand     = cell(1,length(cp.contBranchList));
        for i = 1 : length(cp.contBranchList)
            siDemand{i} = repmat(hourlyDemand(cp.simHours(i)),1,length(cp.contBranchList{i}));
        end
        siDemand = cat(2,siDemand{:});
        % Create variable name
        varName = cell(1,length(dnsMw));
        for i = 1 : length(dnsMw)
            varName{i} = sprintf('ContSet%d',i);
        end
        sres = array2table([dnsMw'; dnsNo'; siDemand]);
        sres.Properties.VariableNames = varName;
        sres.Properties.RowNames = {'DNS(MW):','DNS(normalized):', 'Demand(MW)'};
    end
    
    %%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
    %%
    %             DISPLAY RESULTS
    %
    %%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
    %% DISPLAY: CFS RESULTS
    if ~selMethod
        format short
        if dispRe == 1
            disp(' ')
            disp('_______________________________________________________________________')
            disp('%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%')
            disp(' ')
            if ~isempty(res.disDiff)
                disp(['The DNS distributions difference is: ', num2str(res.disDiff(1))])
                if length(res.disDiff)==2
                    disp(['The Line Probability distributions difference is: ', num2str(res.disDiff(2))])
                end
            end
            disp(['Total collapses: ', num2str(sum(dnsNo==1))]) %print number of total collapses
            disp('-----------------------------------------------------------------------')
            disp('The most important lines/transformers for system security are: ')
            disp(' ')
            disp('Line impact on DNS importance list: ')
            disp(T1sl)
            disp(' ')
            disp('Frequency of line overload occurrence importance list: ')
            disp(T2fl)
            disp('-----------------------------------------------------------------------')
            disp(['The cascade with the highest number of cascading stages, occurring at ', ...
                num2str(res.wos.nH(2)), ' (hour) with a power demand of ', num2str(res.wos.Demand), ' (MW), is: '])
            disp(T1wos)
            disp(' ')
            disp(['The cascade resulting in the highest DNS, occurring at ', ...
                num2str(res.wds.nH(2)), ' (hour) with a power demand of ', num2str(res.wds.Demand), ' (MW), is: '])
            disp(T2wds)
            disp('-----------------------------------------------------------------------')
            disp(['The cascading failure simulations are performed with the ', symMod, ' CFS model.'])
            disp(' ')
            disp('%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%')
            disp('_______________________________________________________________________')
            disp(' ')
            prFigures(res, cp, iter, dnsNo, dnsMw);
            
        elseif dispRe == 2
            disp(' ')
            disp('_______________________________________________________________________')
            disp('%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%')
            disp(' ')
            disp(['Total collapses: ', num2str(sum(dnsNo==1))]) %print number of total colapses
            disp('-----------------------------------------------------------------------')
            disp('The DNS for each set of contingencies is :')
            disp(sres)
            disp('-----------------------------------------------------------------------')
            disp(['The cascade with the highest number of cascading stages, occurring at ', ...
                num2str(res.wos.nH(2)), ' (hour) with a power demand of ', num2str(res.wos.Demand), ' (MW), is: '])
            disp(T1wos)
            disp(' ')
            disp(['The cascade resulting in the highest DNS, occurring at ', ...
                num2str(res.wds.nH(2)), ' (hour) with a power demand of ', num2str(res.wds.Demand), ' (MW), is: '])
            disp(T2wds)
            disp('-----------------------------------------------------------------------')
            disp(['The cascading failure simulations are performed with the ', symMod, ' CFS model.'])
            disp(' ')
            disp('%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%')
            disp('_______________________________________________________________________')
            disp(' ')
        end
        
    %% DISPLAY: EXPANSION PLANNING RESULTS
    elseif selMethod == 1       
        format short
        %% Dispaly the results when no expansion is needed
        if ~isfield(res, 'showBran') || isempty(res.showBran) %No need of expansion planning
            disp(' ')
            disp('_______________________________________________________________________')
            disp('%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%')
            disp(' ')
            disp('The system security is adequate!')
            disp('NO aditional lines/transformers capcity is necessary!')                       
            disp(' ')
            disp('%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%')
            disp('_______________________________________________________________________')
            disp(' ')
            
        %% Display the results of multi-objective objective optimization
        elseif strcmp(cp.SOA,'NSGAII') && isfield(res,'fitness')
            disp(' ')
            disp('_______________________________________________________________________')
            disp('%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%')
            disp(' ')
            disp('The expansion plan for the BCS is:')
            disp(Tline)
            disp('-----------------------------------------------------------------------')
            disp(['The DNS distributions difference for the BCS is: ', num2str(res.disDiff(1))])
            if length(res.disDiff)==2
                disp(['The Line Probability distributions difference for the BCS is: ', num2str(res.disDiff(2))])
            end
            disp(' ')
            disp(['The cost of grid expansion for the BCS is: ', num2str(costEP), ' ($)'])
            disp('-----------------------------------------------------------------------')          
            disp(' ')
            disp('The most important lines/transformers for system security at the BCS are: ')
            disp(' ')
            disp('Line impact on DNS importance list: ')
            disp(T1sl)
            disp(' ')
            disp('Frequency of line overload occurrence importance list: ')
            disp(T2fl)
            disp('-----------------------------------------------------------------------')
            disp(['The cascade with the highest number of cascading stages, occurring at ', ...
                num2str(res.wos.nH(2)), ' (hour) with a power demand of ', num2str(res.wos.Demand), ' (MW), is: '])
            disp(T1wos)
            disp(' ')
            disp(['The cascade resulting in the highest DNS, occurring at ', ...
                num2str(res.wds.nH(2)), ' (hour) with a power demand of ', num2str(res.wds.Demand), ' (MW), is: '])
            disp(T2wds)
            disp('-----------------------------------------------------------------------')
            disp(['The cascading failure simulations are performed with the ', symMod, ' CFS model.'])
            disp(['The TS expansion plan is obtained with the ', cp.SOA, ' optimizer.'])
            disp(' ')
            disp('%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%')
            disp('_______________________________________________________________________')
            disp(' ')
            prFigures(res, cp, iter, dnsNo, dnsMw);
            % Plot the Pareto front of all non-dominated solutions
            figure(iter+1)
            plot(res.objND(:,1), res.objND(:,2), 'o')
            hold on
            for i = 1 : length(posBCS)
                plot(res.objND(posBCS(i),1), res.objND(posBCS(i),2), 'r*')
            end
            xlabel('Security'); ylabel('Cost of Expansion');
            
        %% Display the results of the single optimization or the importance list based model
        else 
            disp(' ')
            disp('_______________________________________________________________________')
            disp('%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%')
            disp(' ')
            disp('The best expansion plan is:')
            disp(Tline)
            disp(' ')
            disp('-----------------------------------------------------------------------')
            disp(['The DNS distributions difference is: ', num2str(res.disDiff(1))])
            if length(res.disDiff)==2
                disp(['The Line Probability distributions difference is: ', num2str(res.disDiff(2))])
            end
            if isfield(res, 'fitness')
                disp(' ')
                disp(['The best fitness function value is: ', num2str(res.fitness(1))])
            end
            if ~isempty(res.costEP) && res.costEP ~= 0
                disp(' ')
                disp(['The cost of grid expansion is: ', num2str(costEP), ' ($)'])
            end
            disp('-----------------------------------------------------------------------')            
            disp('The most important lines/transformers for system security are: ')
            disp(' ')
            disp('Line impact on DNS importance list: ')
            disp(T1sl)
            disp(' ')
            disp('Frequency of line overload occurrence importance list: ')
            disp(T2fl)
            disp('-----------------------------------------------------------------------')
            disp(['The cascade with the highest number of cascading stages, occurring at ', ...
                num2str(res.wos.nH(2)), ' (hour) with a power demand of ', num2str(res.wos.Demand), ' (MW), is: '])
            disp(T1wos)
            disp(' ')
            disp(['The cascade resulting in the highest DNS, occurring at ', ...
                num2str(res.wds.nH(2)), ' (hour) with a power demand of ', num2str(res.wds.Demand), ' (MW), is: '])
            disp(T2wds)
            disp('-----------------------------------------------------------------------')
            disp(['The cascading failure simulations are performed with the ', symMod, ' CFS model.'])
            if cp.expMethod == 1
                disp(['The TS expansion plan is obtained with the ', cp.SOA, ' optimizer.'])
            else
                disp('The TS expansion plan is obtained with the Importance List based method.')
            end
            disp('%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%')
            disp('_______________________________________________________________________')
            disp(' ')
            prFigures(res, cp, iter, dnsNo, dnsMw);
        end
    
    %% DISPLAY: MODEL CALIBRATION RESULTS 
    elseif selMethod == 2
        format short
        %% Display the results of multi-objective objective optimization
        if strcmp(cp.SOA,'NSGAII') && isfield(res,'fitness')
            disp(' ')
            disp('_______________________________________________________________________')
            disp('%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%')
            disp(' ')
            disp('The best compromise solution (BCS) is: ')
            disp(Tcali)
            disp('-----------------------------------------------------------------------')
            disp(['The DNS distributions difference for the BCS is: ', num2str(res.disDiff(1))])
            disp(['The Line Probability distributions difference for the BCS is: ', num2str(res.disDiff(2))])
            disp('-----------------------------------------------------------------------')
            disp(['The cascading failure simulations are performed with the ', symMod, ' CFS model.'])
            disp(['The model calibration (MC) is obtained with the ', cp.SOA, ' optimizer.'])
            disp(' ')
            disp('%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%')
            disp('_______________________________________________________________________')
            disp(' ')
            printFigures(res, cp, iter);
            % Plot the Pareto front of all non-dominated solutions
            figure(iter+1)
            plot(res.objND(:,1), res.objND(:,2), 'o')
            hold on
            for i = 1 : length(res.posBCS)
                plot(res.objND(res.posBCS(i),1), res.objND(res.posBCS(i),2), 'r*')
            end
            xlabel('Fun. difference DNS'); ylabel('Fun. difference line failure');
            
        %% Display the results of the single optimization
        else 
            disp(' ')
            disp('_______________________________________________________________________')
            disp('%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%')
            disp(' ')
            disp('The optimal solutions is: ')
            disp(Tcali)
            disp('-----------------------------------------------------------------------')          
            disp(['The DNS distributions difference is: ', num2str(res.disDiff(1))])
            disp(['The Line Probability distributions difference is: ', num2str(res.disDiff(2))])
            disp('-----------------------------------------------------------------------')
            disp(['The cascading failure simulations are performed with the ', symMod, ' CFS model.'])
            disp(['The model calibration (MC) is obtained with the ', cp.SOA, ' optimizer.'])
            disp(' ')
            disp('%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%')
            disp('_______________________________________________________________________')
            disp(' ')
            printFigures(res, cp, iter);
        end
    %% DISPLAY: SEARCH FOR MAX DNS RESULTS
    else
        format short
        disp(' ')
        disp('_______________________________________________________________________')
        disp('%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%')
        disp(' ')
        if cp.objTypeSV == 1
            disp(['The fitness function value is: ', num2str(res.fitness(1)), ' coresponding to an average DNS of: ', num2str(res.DNSav), ' (MW).'])
            disp(['The maximum DNS of ', num2str(res.DNSmax), ' (MW) occurs at hour ', num2str(res.hrDNS),' with load demand of ', num2str(res.hrDemand), ' (MW).'])
        else
            disp(['The fitness function value is: ', num2str(res.fitness(1)), ' coresponding to maximum DNS of: ', num2str(res.DNSmax), ' (MW).'])
            disp(['The maximum DNS of ', num2str(res.DNSmax), ' (MW) occurs at hour ', num2str(res.hrDNS),' with load demand of ', num2str(res.hrDemand), ' (MW).'])
            disp(['The average DNS is: ', num2str(res.DNSav), ' (MW).'])
        end
        disp(' ')
        disp('The DNS occuring at each of the simlated hours:')
        disp(Tmd)
        disp('-----------------------------------------------------------------------')
        disp(['The ', num2str(cp.searCon), ' contingencies with the highest impact to system security are: '])
        disp(Tline)
        disp('-----------------------------------------------------------------------')
        disp('The cascading stages and coresponding DNS are: ')
        disp(T2wds)
        disp('-----------------------------------------------------------------------')          
        disp(['The cascading failure simulations are performed with the ', symMod, ' CFS model.'])
        disp(['The search for the ', num2str(cp.searCon),' contingencies resulting in the highest DNS is obtained with the ', cp.SOA, ' optimizer.'])
        disp(' ')
        disp('%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%')
        disp('_______________________________________________________________________')
        disp(' ')
    end    