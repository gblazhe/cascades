function PRINT( res, data, cp, selMethod, iter )
% PRINT formats and displays the obtained results of:
% (1) The CFS model results,
% (2) The applied Method results,
% (3) Create gifs of the cascading stages if data exists.

% Inputs:
% res           a data structure containing all of the obtained results
% data          a data structure containing the simulated power system
% cp            a data structure containing all of the control parameters
% selMethod     the type of method used
% iter          an indicator used to account for the figure number when
%               plotting the results from the CFS and the methods

% Outputs:      displays the results as a function of performed
%               simulations/analyses and selected inputs

%% History of changes/modifications/upgrades
% When              % Who               % What
% 00.00.2018        B. Gjorgiev         Created
% 30.07.2026        B.Gjorgiev          Distinguished unmet mean-CVaR targets (assisted by Codex, Sol 5.6)
% 30.07.2026        B.Gjorgiev          Aligned expansion status and result reporting (assisted by Codex, Sol 5.6)
% 23.10.2026        B.Gjorgiev          Displayed descriptive branch profiles (assisted by Codex, Astra 6.0)
% 25.10.2026        B.Gjorgiev          Labelled DNS basis and suppressed incompatible comparisons (assisted by Codex, Astra 6.0)
% 28.10.2026        B.Gjorgiev          Simplified branch profile display and grouped branch rankings (assisted by Codex, Astra 6.0)
% 27.11.2026        B.Gjorgiev          Handled DNS-only calibration and absent simulated blackouts (assisted by Codex, Astra 6.0)
% 30.11.2026        B.Gjorgiev          Identified log10 DNS comparison scores (assisted by Codex, Astra 6.0)
% 30.11.2026        B.Gjorgiev          Displayed the enabled event DNS reporting cutoff (assisted by Codex, Astra 6.0)

    %%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
    %%
    %         FORMATING
    %
    %%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
    %% Initialize parameters
    cp = checkDNSReference(cp);
    checkDNSResult(cp,res);
    if isfield(cp,'Ref') && isfield(cp.Ref,'omittedDNSMode')
        % Saved results may still carry comparisons against their old Ref.
        res.riskDiff = [];
        res.disDiff = [];
    end
    symMod = cp.symMod; % type of simulation model: AC, DC, ACsto
    dnsNo  = res.dnsNo; % normalized DNS
    dnsMw  = res.dnsMw; % DNS in MW
    dispRe = cp.dispRe; % display results mode
    if dispRe
        if isfield(res,'dnsCutoffMW') && res.dnsCutoffMW > 0
            fprintf('DNS reporting cutoff: event totals below %g MW are counted as zero.\n',res.dnsCutoffMW)
        end
        if strcmp(dnsMode(cp),'residual')
            disp('DNS basis: Residual - initial radial isolation excluded; later cascade losses included.')
        else
            disp('DNS basis: Total - all modeled interruption included.')
        end
    end
    
    %% Create the risk table
    if ~isempty(res.Risk)
        % Set the entries
        totalDNS   = res.Risk.singleEvDNS + res.Risk.doubleEvDNS + res.Risk.tripleEvDNS;
        riskEntry  = [res.Risk.totalRisk, res.Risk.singleRisk, res.Risk.doubleRisk, res.Risk.tripleRisk];
        eventCount = [length(res.dnsMw), res.Risk.singleEvents, res.Risk.doubleEvents, res.Risk.tripleEvents];
        eventSuces = [totalDNS, res.Risk.singleEvDNS, res.Risk.doubleEvDNS, res.Risk.tripleEvDNS];
        eventPerce = zeros(size(eventCount));
        eventPerce(eventCount>0) = eventSuces(eventCount>0)./eventCount(eventCount>0)*100;
        % Variable names
        rtvNames = {'Total', 'Single', 'Double', 'Triple+'};
        rtcNames = {'Risk(MW)','No. total events','No. events with DNS','Events with DNS (%)'};
        % Create table
        riskTable = array2table([riskEntry;eventCount;eventSuces;eventPerce],'VariableNames',rtvNames,'RowNames',rtcNames);
    end

    %% Create the risk difference table
    if ~isempty(res.riskDiff)
        % Set the entry
        riskDiffEntry  = [res.riskDiff.totalRisk, res.riskDiff.singleRisk, res.riskDiff.doubleRisk, res.riskDiff.tripleRisk];
        % Variable names
        rtvDiffNames = {'Total', 'Single', 'Double', 'Triple+'};
        rtcDiffNames = {'Risk diff.(MW)'};
        % Create table
        riskDiffTable = array2table(riskDiffEntry,'VariableNames',rtvDiffNames,'RowNames',rtcDiffNames);
    end
    
    %% Create distribution difference table
    hasDistributionDifference = isfield(res,'disDiff') && isnumeric(res.disDiff) && ~isempty(res.disDiff);
    if hasDistributionDifference
        if dispRe && isfield(res,'dnsMetrics') && isfield(res.dnsMetrics,'distance') && ...
                isfield(res.dnsMetrics.distance,'logDNS') && isequal(res.dnsMetrics.distance.logDNS,true)
            disp('NOTE: DNS comparison uses log10(DNS); DNS summary statistics and line-outage scores retain their original units.')
        end
        if dispRe && isfield(res,'dnsMetrics') && isfield(res.dnsMetrics,'distance') && ...
                isfield(res.dnsMetrics.distance,'blackoutOnly') && res.dnsMetrics.distance.blackoutOnly
            disp('NOTE: DNS comparison uses blackout events only (DNS > 0); saved results retain safe outcomes.')
            if ~any(dnsMw > 0)
                disp('NOTE: No simulated blackouts; the blackout-size distance is unavailable (Inf). Consider simulating more events.')
            end
        end
        if length(res.disDiff)==2
            % Entry
            entry = [res.disDiff(1), res.disDiff(2)];
            % Variable names
            distNames = {'DNS distribution', 'Branch failure distribution'};
            distColNames = {'Distribution difference'};
            % Create table
            distTable = array2table(entry,'VariableNames',distNames,'RowNames',distColNames);
        else
            % Entry
            entry = [res.disDiff(1)];
            % Variable names
            distNames = {'DNS distribution'};
            distColNames = {'Distribution difference'};
            % Create table
            distTable = array2table(entry,'VariableNames',distNames,'RowNames',distColNames);
        end
    end
    
    %% Create risk curve stats
    if isfield(res,'vulStat') && ~isempty(res.vulStat)
        % Set the entries
        dnsStats = [res.vulStat.meanVulT, res.vulStat.meanVul, res.vulStat.perVul90, res.vulStat.perVul95, res.vulStat.perVul99];
        if ~isempty(res.ensMwh)
            ensStats = [res.resStat.meanResT, res.resStat.meanRes, res.resStat.perRes90, res.resStat.perRes95, res.resStat.perRes99];
        else
            ensStats = [NaN, NaN, NaN, NaN, NaN];
        end
        % Variable names
        stvNames = {'Mean', 'Mean(>0)', '90th perc.', '95th perc.','99th perc.'};
        stcNames = {'Vulnerability (DNS, MW)','Resilience (ENS, MWh)'};
        % Create table
        vulResStatsTable = array2table([dnsStats;ensStats],'VariableNames',stvNames,'RowNames',stcNames);
    else
        vulResStatsTable = [];
    end
    
    %% Define branch legend: for Expansion planning and max DNS search
    if selMethod ~= 2 && isfield(res,'showBran') && size(res.showBran,2) >= 13
        if size(res.showBran,2) < MPTool.brch.LENGTH
            legendBranch = {'from_bus','to_bus','r','x','b','rateA','rateB',...
                'rateC','ratio','angle','status','angmin','angmax'};
            colRest = [];
        else
            legendBranch = {'from_bus','to_bus','r','x','b','rateA','rateB',...
                'rateC','ratio','angle','status','angmin','angmax','cost_km','length'};
            colRest = [MPTool.brch.COST MPTool.brch.LENGTH];
        end
        Tline = array2table(res.showBran(:,[1:length(legendBranch)-length(colRest),colRest]));
        Tline.Properties.VariableNames = legendBranch;
    end
    
    %% Display the evaluated outcome when the selected plan contains no lines
    emptyExpansionPlan = selMethod == 1 && (~isfield(res,'showBran') || isempty(res.showBran));
    if emptyExpansionPlan
        disp(' ')
        disp('   --No expansion plan was selected.')
        printEPRiskStatus(res,~isfield(res,'fitness'))
        % List-based empty results do not contain the detailed simulation
        % fields required below. Optimizer results remain displayable.
        if ~isfield(res,'fitness'), return; end
    end
    
    %% Define calibration parameters legend: for Model calibration
    if selMethod == 2
        if cp.calPar == 1
            % Line threshold legend
            legendCali = cell(1, size(cp.btrb,1));
            for mode = 1 : size(cp.btrb,1)  
               legendCali{mode} = sprintf('alpha%d', mode);
            end
        elseif cp.calPar == 2
            % Failure probability legend
            legendCali = cell(1, size(cp.bfpb,1));
            for mode = 1 : size(cp.bfpb,1)
               legendCali{mode} = sprintf('failure_probability%d', mode);
            end
        else
            % Line threshold legend
            legendCali1 = cell(1, size(cp.btrb,1));
            for mode = 1 : size(cp.btrb,1)  
               legendCali1{mode} = sprintf('alpha%d', mode);
            end
            
            legendCali2 = cell(1, size(cp.bfpb,1));
            for mode = 1 : size(cp.bfpb,1)  
               legendCali2{mode} = sprintf('failure_probability%d', mode);
            end
            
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
    % Get branch data
    if isfield(res,'branch')    % if the branch data comes after expansion planing
        branch = res.branch;
    else                        % if there is no explanation planning
        branch = data.branch;
    end

    % (1) The line impact to DNS list
    lineDNSList = res.lineDNSList;
    if size(lineDNSList,1) > 5
        lineDNSList = lineDNSList(1:5,:);                         % select 5 most important lines
    end
    lineSL = [branch(lineDNSList(:,1),1:2), lineDNSList(:,2)];    % the lines with highest importance
    
    % (2) The frequency of line overload list
    lineFreList = res.lineFreList;
    if size(lineFreList,1) > 5
        lineFreList = lineFreList(1:5,:);                         % select 5 most important lines
    end
    lineFL = [branch(lineFreList(:,1),1:2), lineFreList(:,2)];    % the lines with highest importance
    
    % Importance list legend
    legendBraImp = {'from_bus','to_bus', 'importance'}; % TODO: Differentiate between line types (AC, DC)
    
    % Create the tables
    % The line impact to DNS list
    T1sl = array2table(lineSL);
    T1sl.Properties.VariableNames = legendBraImp;
    % The frequency of line overload list
    T2fl = array2table(lineFL);
    T2fl.Properties.VariableNames = legendBraImp;
    
    %% Get the most important buses for system security (highest frequency of under/over voltage)
    if cp.symMod == "AC"
        % (1) Undervoltage frequency list
        busUnderList = res.busUnderList;
        if size(busUnderList,1) > 5
            busUnder = round(busUnderList(1:5,:),0);                       % select 5 most important buses
        else
            busUnder = busUnderList;
        end

        % (2) Overvoltage frequency list
        busOverList  = res.busOverList;
        if size(busOverList,1) > 5
            busOver = round(busOverList(1:5,:),0);                         % select 5 most important buses
        else
            busOver = busOverList;
        end

        % Importance list legend
        legendBusImp = {'bus_idx', 'importance'};

        % Create the tables
        % The frequency of bus undervoltage
        T1un = array2table(busUnder);
        T1un.Properties.VariableNames = legendBusImp;
        % The frequency of bus overvoltage
        T2ov = array2table(busOver);
        T2ov.Properties.VariableNames = legendBusImp;
    end
    
    %% Create the tables for the cascading stages results
    % Create row names
    colTitO = cell(1,size(res.wos.outStage,2));
    for i = 1 : size(res.wos.outStage,2)
        colTitO{i} = sprintf('stage%d',i);
    end
    colTitD = cell(1,size(res.wds.outStage,2));
    for i = 1 : size(res.wds.outStage,2)
        colTitD{i} = sprintf('stage%d',i);
    end
    % Create tables
    % (1) The cascade with highest number of stages
    T1wos = cell2table([res.wos.outStage;res.wos.dnsStage],'VariableNames',colTitO,'RowNames',{'Contingency','DNS(MW)'});
    % (2) The cascade resulting in the highest DNS
    T2wds = cell2table([res.wds.outStage;res.wds.dnsStage],'VariableNames',colTitD,'RowNames',{'Contingency','DNS(MW)'});        
    
    %% Graphical representation of the cascading stages
    if (isfile(strcat(cp.fPath,'/','coordinates.mat')) || isfield(data,'coordinates')) && selMethod ~= 2
        % Get the bus coordinates data
        if isfield(data,'coordinates')
            coordinates = data.coordinates; % stored in the data
        else
            cord = load(fullfile(cp.fPath,'coordinates.mat')); % load from file
            coordinates = cord.coordinates;
        end
        
        % Initiate figure properties
        h = figure('Visible', 'off', 'units', 'normalized', 'outerposition', [0 0 1 1]);
        axis tight manual % this ensures that getframe() returns a consistent size
        
        % Create file names for each method
        if selMethod == 0
            if isfield(cp,'assignSR')
                filenameD = strcat('TEST_highDNS_CFS_',cp.symMod,'_',datestr(now, 'dd-mmm-yyyy HH-MM'),'.gif');
                filenameS = strcat('TEST_highStage_CFS_',cp.symMod,'_',datestr(now, 'dd-mmm-yyyy HH-MM'),'.gif');
            else
                filenameD = strcat('highDNS_CFS_',cp.symMod,'_',datestr(now, 'dd-mmm-yyyy HH-MM'),'.gif');
                filenameS = strcat('highStage_CFS_',cp.symMod,'_',datestr(now, 'dd-mmm-yyyy HH-MM'),'.gif');
            end
        elseif selMethod == 1
            if cp.expMethod == 2, epMethod = 'List'; else, epMethod = cp.SOA; end
            filenameD = strcat('highDNS_EP_Method_',cp.symMod,'_',epMethod,'_',datestr(now, 'dd-mmm-yyyy HH-MM'),'.gif');
            filenameS = strcat('highStage_EP_Method_',cp.symMod,'_',epMethod,'_',datestr(now, 'dd-mmm-yyyy HH-MM'),'.gif');
        else
            filenameD = strcat('casStage_MD_Method_',cp.symMod,'_',cp.SOA,'_S',num2str(cp.searCon),'_',datestr(now, 'dd-mmm-yyyy HH-MM'),'.gif');
        end
        
        % Set the path to the folder
        foldername = strcat(pwd,'/','Results/',cp.lfName, '/Graphs/');

        % Create results folder for the corresponding system if it does not exist
        if ~exist(foldername, 'dir'),  mkdir(foldername);  end

        % Cascade branch indices refer to the final result topology.
        plotData = data;
        plotData.branch = branch;
    
        % Create GIFs:
        % (1) The cascade with the most stages
        % Set folder path and file name
        fileFolder = strcat(foldername, filenameD);
        % Create and store gif
        createGIF( plotData, res.wds, coordinates, h, fileFolder );
        % (2) The cascade with the highest DNS
        % Set folder path and file name
        if selMethod ~= 3
            fileFolder = strcat(foldername,filenameS);
            % Create and store gif
            createGIF( plotData, res.wos, coordinates, h, fileFolder );
        end
        close(h)        
    end
    
    %% Create tables for the Simple run of the CFS model
    if  isfield(cp, 'assignSR')
        % Get demand per bus per hour
        demandBus = data.hourlyDemandBus;
        demandBus(demandBus<0) = 0; % remove injections
        % Total demand at each hour
        hourlyDemand = sum(demandBus(ismember(data.bus(:,11),cp.zones),:),1);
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
        sres.Properties.RowNames = {'DNS(MW):','DNS(Normalized):', 'Demand(MW)'};
    end
    
    %%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
    %%
    %             DISPLAY RESULTS
    %
    %%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
    %% DISPLAY: CFS RESULTS
    if ~selMethod
        format short
        % Little results
        if dispRe == 1
            disp(' ')
            disp('%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%')
            % Risk 
            disp(' ')
            disp('The cascading failure risk is: ')
            disp(riskTable)
            disp('    *Risk = sum(Probability(i) x DNS(i)); where "i" is the event (contingency).')
            % Risk difference
            if ~isempty(res.riskDiff)
               disp(' ')
               disp('The risk difference is: ')
               disp(riskDiffTable)
               disp('    *The Risk diff. is calculated as the difference between a')
               disp('     reference risk and the risk obtained in the current simulation.')
            end
            % Distribution difference
            disp(' ')
            if hasDistributionDifference
                disp('The distribution difference is: ')
                disp(distTable)
                printDistributionDifferenceNote(selMethod)
            end
            disp(' ')
            % Vulnerability and Resilience stats
            printVulnerabilityStats(vulResStatsTable)
            disp(' ')
            disp(['Total collapses: ', num2str(sum(dnsNo==1))]) %print number of total collapses
            disp(' ')
            disp('%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%')
            
        % Detailed results    
        elseif dispRe == 2
            disp(' ')
            disp('%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%')
            % Risk 
            disp(' ')
            disp('The cascading failure risk is: ')
            disp(riskTable)
            disp('    *Risk = sum(Probability(i) x DNS(i)); where "i" is the event (contingency).')
            % Risk difference
            if ~isempty(res.riskDiff)
               disp(' ')
               disp('The risk difference is: ')
               disp(riskDiffTable)
               disp('    *The Risk diff. is calculated as the difference between a')
               disp('     reference risk and the risk obtained in the current simulation.')
            end
            % Distribution difference
            disp(' ')
            if hasDistributionDifference
                disp('The distribution difference is: ')
                disp(distTable)
                printDistributionDifferenceNote(selMethod)
            end
            % Vulnerability and Resilience stats
            printVulnerabilityStats(vulResStatsTable)
            disp(' ')
            disp(['Total collapses: ', num2str(sum(dnsNo==1))]) %print number of total collapses
            disp('-----------------------------------------------------------------------')
            disp('The most important lines/transformers for system security are: ')
            disp(' ')
            disp('Line impact on DNS importance list: ')
            disp(T1sl)
            disp(' ')
            disp('Frequency of line overload occurrence importance list: ')
            disp(T2fl)
            printBranchProfile(res,lineDNSList,lineFreList)
            if cp.symMod == "AC"
                disp('-----------------------------------------------------------------------')
                disp('The most important buses for system security are: ')
                disp(' ')
                disp('Bus undervoltage frequency list: ')
                disp(T1un)
                disp(' ')
                disp('Bus overvoltage frequency list: ')
                disp(T2ov)
            end
            disp('-----------------------------------------------------------------------')
            disp(['The cascade with the highest number of cascading stages, occurring at ', ...
                num2str(res.wos.nH(2)), ' (hour) with a power demand of ', num2str(res.wos.Demand), ' (MW), is: '])
            disp(T1wos)
            disp(' ')
            disp(['The cascade resulting in the highest DNS, occurring at ', ...
                num2str(res.wds.nH(2)), ' (hour) with a power demand of ', num2str(res.wds.Demand), ' (MW), is: '])
            disp(T2wds)
            disp('-----------------------------------------------------------------------')
            disp(['*The cascading failure simulations are performed with the ', symMod, ' CFS model.'])
            disp(' ')
            disp('%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%')
            printFigures(res, cp, iter);
        
        % Test mode results
        elseif dispRe == 3
            disp(' ')
            disp('%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%')
            disp(' ')
            disp(['Total collapses: ', num2str(sum(dnsNo==1))]) %print number of total collapses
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
            disp(['*The cascading failure simulations are performed with the ', symMod, ' CFS model.'])
            disp(' ')
            disp('%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%')
        end
        
    %% DISPLAY: EXPANSION PLANNING RESULTS
    elseif selMethod == 1       
        format short
        if ~emptyExpansionPlan
            disp(' ')
            printEPRiskStatus(res,false)
        end
        %% Display the results of multi-objective objective optimization
        if strcmp(cp.SOA,'NSGAII') && isfield(res,'fitness')
            if dispRe == 1
                disp(' ')
                disp('%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%')
                if ~emptyExpansionPlan
                    disp(' ')
                    disp('The expansion plan for the BCS is:')
                    disp(Tline)
                end
                disp('-----------------------------------------------------------------------')
                disp(['The cost of grid expansion for the BCS is: ', num2str(res.costEP), ' (currency units)'])
                % Distribution difference
                disp(' ')
                if hasDistributionDifference
                    disp('The distribution difference for the BCS is: ')
                    disp(distTable)
                    printDistributionDifferenceNote(selMethod)
                end
                disp(' ')
                disp('%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%')
               
            elseif dispRe == 2
                disp(' ')
                disp('_______________________________________________________________________')
                disp('%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%')
                if ~emptyExpansionPlan
                    disp(' ')
                    disp('The expansion plan for the BCS is:')
                    disp(Tline)
                end
                disp(' ')
                disp(['The cost of grid expansion for the BCS is: ', num2str(res.costEP), ' (currency units)'])
                disp('-----------------------------------------------------------------------')
                % Risk 
                disp(' ')
                disp('The cascading failure risk for the BCS is: ')
                disp(riskTable)
                disp('    *Risk = sum(Probability(i) x DNS(i)); where "i" is the event (contingency).')
                % Risk difference
                if ~isempty(res.riskDiff)
                   disp(' ')
                   disp('The risk difference for the BCS is: ')
                   disp(riskDiffTable)
                   disp('    *The Risk diff. is calculated as the difference between a')
                   disp('     reference risk and the risk obtained in the current simulation.')
                end
                % Distribution difference
                disp(' ')
                if hasDistributionDifference
                    disp('The distribution difference is: ')
                    disp(distTable)
                    printDistributionDifferenceNote(selMethod)
                end
                % Vulnerability and Resilience stats
                printVulnerabilityStats(vulResStatsTable)
                disp('-----------------------------------------------------------------------')          
                disp(' ')
                disp('The most important lines/transformers for system security at the BCS are: ')
                disp(' ')
                disp('Line impact on DNS importance list: ')
                disp(T1sl)
                disp(' ')
                disp('Frequency of line overload occurrence importance list: ')
                disp(T2fl)
                printBranchProfile(res,lineDNSList,lineFreList)
                if cp.symMod == "AC"
                    disp('-----------------------------------------------------------------------')
                    disp('The most important buses for system security are: ')
                    disp(' ')
                    disp('Bus undervoltage frequency list: ')
                    disp(T1un)
                    disp(' ')
                    disp('Bus overvoltage frequency list: ')
                    disp(T2ov)
                end
                disp('-----------------------------------------------------------------------')
                disp(['The cascade with the highest number of cascading stages, occurring at ', ...
                    num2str(res.wos.nH(2)), ' (hour) with a power demand of ', num2str(res.wos.Demand), ' (MW), is: '])
                disp(T1wos)
                disp(' ')
                disp(['The cascade resulting in the highest DNS, occurring at ', ...
                    num2str(res.wds.nH(2)), ' (hour) with a power demand of ', num2str(res.wds.Demand), ' (MW), is: '])
                disp(T2wds)
                disp('-----------------------------------------------------------------------')
                disp(['*The cascading failure simulations are performed with the ', symMod, ' CFS model.'])
                disp(['*The TS expansion plan is obtained with the ', cp.SOA, ' optimizer.'])
                disp(' ')
                disp('%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%')
                printFigures(res, cp, iter);
                % Plot the Pareto front of all non-dominated solutions
                figure(iter+1)
                plot(res.objND(:,1), res.objND(:,2), 'o')
                hold on
                for i = 1 : length(res.posBCS)
                    plot(res.objND(res.posBCS(i),1), res.objND(res.posBCS(i),2), 'r*')
                end
                xlabel('Security'); ylabel('Cost of Expansion');
            end
        %% Display the results of the single-objective optimization or the importance list based model
        else 
            if dispRe == 1
                disp(' ')
                disp('%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%')
                if ~emptyExpansionPlan
                    disp(' ')
                    disp('The best expansion plan is:')
                    disp(Tline)
                end
                disp(' ')
                if isfield(res, 'fitness')
                    disp(' ')
                    disp(['The best fitness function value is: ', num2str(res.fitness(1))])
                end
                if ~isempty(res.costEP) && res.costEP ~= 0
                    disp(' ')
                    disp(['The cost of grid expansion is: ', num2str(res.costEP), ' (currency units)'])
                end
                disp('-----------------------------------------------------------------------')
                % Distribution difference
                disp(' ')
                if hasDistributionDifference
                    disp('The distribution difference is: ')
                    disp(distTable)
                    printDistributionDifferenceNote(selMethod)
                end
                disp(' ')
                disp('%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%')
            elseif dispRe == 2
                disp(' ')
                disp('%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%')
                if ~emptyExpansionPlan
                    disp(' ')
                    disp('The best expansion plan is:')
                    disp(Tline)
                end
                disp(' ')
                if isfield(res, 'fitness')
                    disp(' ')
                    disp(['The best fitness function value is: ', num2str(res.fitness(1))])
                end
                if ~isempty(res.costEP) && res.costEP ~= 0
                    disp(' ')
                    disp(['The cost of grid expansion is: ', num2str(res.costEP), ' (currency units)'])
                end
                disp('-----------------------------------------------------------------------')
                % Risk 
                disp(' ')
                disp('The cascading failure risk is: ')
                disp(riskTable)
                disp('    *Risk = sum(Probability(i) x DNS(i)); where "i" is the event (contingency).')
                % Risk difference
                if ~isempty(res.riskDiff)
                   disp(' ')
                   disp('The risk difference is: ')
                   disp(riskDiffTable)
                   disp('    *The Risk diff. is calculated as the difference between a')
                   disp('     reference risk and the risk obtained in the current simulation.')
                end
                % Distribution difference
                disp(' ')
                if hasDistributionDifference
                    disp('The distribution difference is: ')
                    disp(distTable)
                    printDistributionDifferenceNote(selMethod)
                end
                % Vulnerability and Resilience stats
                printVulnerabilityStats(vulResStatsTable)
                disp('-----------------------------------------------------------------------')            
                disp('The most important lines/transformers for system security are: ')
                disp(' ')
                disp('Line impact on DNS importance list: ')
                disp(T1sl)
                disp(' ')
                disp('Frequency of line overload occurrence importance list: ')
                disp(T2fl)
                printBranchProfile(res,lineDNSList,lineFreList)
                if cp.symMod == "AC"
                    disp('-----------------------------------------------------------------------')
                    disp('The most important buses for system security are: ')
                    disp(' ')
                    disp('Bus undervoltage frequency list: ')
                    disp(T1un)
                    disp(' ')
                    disp('Bus overvoltage frequency list: ')
                    disp(T2ov)
                end
                disp('-----------------------------------------------------------------------')
                disp(['The cascade with the highest number of cascading stages, occurring at ', ...
                    num2str(res.wos.nH(2)), ' (hour) with a power demand of ', num2str(res.wos.Demand), ' (MW), is: '])
                disp(T1wos)
                disp(' ')
                disp(['The cascade resulting in the highest DNS, occurring at ', ...
                    num2str(res.wds.nH(2)), ' (hour) with a power demand of ', num2str(res.wds.Demand), ' (MW), is: '])
                disp(T2wds)
                disp('-----------------------------------------------------------------------')
                disp(['*The cascading failure simulations are performed with the ', symMod, ' CFS model.'])
                if cp.expMethod == 1
                    disp(['*The TS expansion plan is obtained with the ', cp.SOA, ' optimizer.'])
                else
                    disp('*The TS expansion plan is obtained with the Importance List based method.')
                end
                disp(' ')
                disp('%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%')
                printFigures(res, cp, iter);
            end
        end
    
    %% DISPLAY: MODEL CALIBRATION RESULTS 
    elseif selMethod == 2
        format short
        %% Display the results of multi-objective objective optimization
        if strcmp(cp.SOA,'NSGAII') && isfield(res,'fitness')
            disp(' ')
            disp('%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%')
            disp(' ')
            disp('The best compromise solution (BCS) is: ')
            disp(Tcali)
            disp('-----------------------------------------------------------------------')
            % Risk 
            disp(' ')
            disp('The cascading failure risk for the BCS is: ')
            disp(riskTable)
            disp('    *Risk = sum(Probability(i) x DNS(i)); where "i" is the event (contingency).')
            % Risk difference
            if ~isempty(res.riskDiff)
               disp(' ')
               disp('The risk difference for the BCS is: ')
               disp(riskDiffTable)
               disp('    *The Risk diff. is calculated as the difference between a')
               disp('     reference risk and the risk obtained in the current simulation.')
            end
            % Distribution difference
            disp(' ')
            if hasDistributionDifference
                disp('The distribution difference for the BCS is: ')
                disp(distTable)
                printDistributionDifferenceNote(selMethod)
            end
            % Vulnerability and Resilience stats
            printVulnerabilityStats(vulResStatsTable)
            disp('-----------------------------------------------------------------------')
            disp(['The cascading failure simulations are performed with the ', symMod, ' CFS model.'])
            disp(['The model calibration (MC) is obtained with the ', cp.SOA, ' optimizer.'])
            disp(' ')
            disp('%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%')
            printFigures(res, cp, iter);
            % A Pareto plot needs both DNS and line-outage objectives.
            if size(res.objND,2) > 1
                figure(iter+1)
                plot(res.objND(:,1), res.objND(:,2), 'o')
                hold on
                for i = 1 : length(res.posBCS)
                    plot(res.objND(res.posBCS(i),1), res.objND(res.posBCS(i),2), 'r*')
                end
                xlabel('Fun. difference DNS'); ylabel('Fun. difference line failure');
            end
            
        %% Display the results of the single-objective optimization
        else 
            disp(' ')
            disp('_______________________________________________________________________')
            disp('%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%')
            disp(' ')
            disp('The optimal solution is: ')
            disp(Tcali)
            disp('-----------------------------------------------------------------------')          
            % Risk 
            disp(' ')
            disp('The cascading failure risk is: ')
            disp(riskTable)
            disp('    *Risk = sum(Probability(i) x DNS(i)); where "i" is the event (contingency).')
            % Risk difference
            if ~isempty(res.riskDiff)
               disp(' ')
               disp('The risk difference is: ')
               disp(riskDiffTable)
               disp('    *The Risk diff. is calculated as the difference between a')
               disp('     reference risk and the risk obtained in the current simulation.')
            end
            % Distribution difference
            disp(' ')
            if hasDistributionDifference
                disp('The distribution difference is: ')
                disp(distTable)
                printDistributionDifferenceNote(selMethod)
            end
            % Vulnerability and Resilience stats
            printVulnerabilityStats(vulResStatsTable)
            disp('-----------------------------------------------------------------------')
            disp(['The cascading failure simulations are performed with the ', symMod, ' CFS model.'])
            disp(['The model calibration (MC) is obtained with the ', cp.SOA, ' optimizer.'])
            disp(' ')
            disp('%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%')
            printFigures(res, cp, iter);
        end
    %% DISPLAY: SVULNERABILITY ANALYSES RESULTS
    else
        format short
        disp(' ')
        disp('%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%')
        disp(' ')
        if cp.objTypeSV == 1
            disp(['The fitness function value is: ', num2str(res.fitness(1)), ' corresponding to an average DNS of: ', num2str(res.DNSav), ' (MW).'])
            disp(['The maximum DNS of ', num2str(res.DNSmax), ' (MW) occurs at hour ', num2str(res.hrDNS),' with load demand of ', num2str(res.hrDemand), ' (MW).'])
        else
            disp(['The fitness function value is: ', num2str(res.fitness(1)), ' corresponding to maximum DNS of: ', num2str(res.DNSmax), ' (MW).'])
            disp(['The maximum DNS of ', num2str(res.DNSmax), ' (MW) occurs at hour ', num2str(res.hrDNS),' with load demand of ', num2str(res.hrDemand), ' (MW).'])
            disp(['The average DNS is: ', num2str(res.DNSav), ' (MW).'])
        end
        disp(' ')
        disp('The DNS occurring at each of the simulated hours:')
        disp(Tmd)
        disp('-----------------------------------------------------------------------')
        disp(['The ', num2str(cp.searCon), ' contingencies with the highest impact to system security are: '])
        disp(Tline)
        disp('-----------------------------------------------------------------------')
        disp('The cascading stages and corresponding DNS are: ')
        disp(T2wds)
        disp('-----------------------------------------------------------------------')          
        disp(['The cascading failure simulations are performed with the ', symMod, ' CFS model.'])
        disp(['The search for the ', num2str(cp.searCon),' contingencies resulting in the highest DNS is obtained with the ', cp.SOA, ' optimizer.'])
        disp(' ')
        disp('%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%')
    end
end


% Display vulnerability and resilience statistics only when they exist.
function printVulnerabilityStats(vulResStatsTable)

    if isempty(vulResStatsTable), return; end
    disp(' ')
    disp('The vulnerability and resilience statistics are: ')
    disp(vulResStatsTable)
end


% Supporting detail follows the importance lists in detailed CFS/EP output.
function printBranchProfile(res,lineDNSList,lineFreList)

    if ~isfield(res,'branchProfile') || isempty(res.branchProfile), return, end
    profile = res.branchProfile;
    rows = unique([lineDNSList(:,1);lineFreList(:,1)],'stable');
    disp('-----------------------------------------------------------------------')
    disp('Supporting branch profile for the assessed topology (top DNS/trip-list entries):')
    columns = {'DNSRank','TripRank','FromBus','ToBus','InitiatingSamples','MeanDNS_MW','FurtherTripPct'};
    disp(profile.metrics(rows,columns))
    disp('DNSRank           - Position in the full DNS importance list (1 = highest).')
    disp('TripRank          - Position in the full overload importance list (1 = highest).')
    disp('FromBus           - Bus number at the first end of the branch.')
    disp('ToBus             - Bus number at the other end of the branch.')
    disp('InitiatingSamples - Number of runs where this branch is one of the initial outages.')
    disp('MeanDNS_MW        - Average DNS in those runs, including zero-DNS runs (MW).')
    disp('FurtherTripPct    - Percentage of those runs with another branch tripping after the initial outages.')
    disp('NaN               - No entry in the ranking, or no runs with this branch as an initial outage.')
    if isempty(profile.zones)
        disp('Profile DNS scope: all zones. Full table: results.branchProfile.metrics.')
    else
        disp(['Profile DNS scope: zones ',mat2str(profile.zones),'. Full table: results.branchProfile.metrics.'])
    end
end


% Explain the magnitude and direction reported by the selected measure.
function printDistributionDifferenceNote(selMethod)

    if selMethod == 2
        disp('    *The values are magnitudes of the selected distribution measure.')
    else
        disp('    *Positive values indicate a more favorable simulation according to the selected measure''s direction convention.')
    end
end
