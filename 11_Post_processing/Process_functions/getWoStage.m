function [ wos, wds ] = getWoStage( stageTotal, data, cp, demandZ )
% GETWOSTAGE gets the the worst cascades: (1) highest number of cascading 
% stages, and (2) the largest DNS.

% Inputs:
% stageTotal       a data structure containing all stages and DNS events per stage for all simulations
% cp               a data structure containing all of the control parameters

% Outputs:
% wos              a data structure containing the information of the cascade with the highest number of stages
% wds              a data structure containing the information of the cascade resulting in the highest DNS

%% History of changes/modifications/upgrades
% When              % Who               % What
% 17.06.2019        B. Gjorgiev         Created
% 29.07.2026        B. Gjorgiev         Corrected hour indexing for multiple contingencies

    %% Initialize parameters
    simHours  = cp.simHours;          % the simulation hours
    zoneRes   = cp.zoneRes;           % the storing/printing of the results according to selected zones    
    demandBus = data.hourlyDemandBus; % hourly demand per bus
    
    % Remove injections
    demandBus(demandBus<0) = 0;
    % Total demand at each hour, ALL ZONES
    demand = sum(demandBus,1);

    % With one simulated hour, getCasStages stores each contingency in a
    % separate structure row. All of those rows still belong to hour one.
    if isscalar(simHours)
        hourPosition = ones(size(stageTotal,1),1);
    elseif size(stageTotal,1) == numel(simHours)
        hourPosition = (1:numel(simHours))';
    else
        error('Cascades:InvalidCascadeStageShape', ...
            'The cascade-stage groups do not match the number of simulated hours.')
    end
    
    %% Perform the search
    for i = 1 : size(stageTotal,1)
        hourIndex = hourPosition(i);
        outStageR  = stageTotal(i).outage;
        dnsStageR  = stageTotal(i).dns;
        for j = 1 : length(outStageR)
            outStage = outStageR{j}; % take the outage stage cell at iteration j
            dnsStage = dnsStageR{j}; % take the dns stage cell at iteration j
            if i == 1 && j == 1
                % Store the results in the first iteration
                % The cascade with the largest number of stages
                wos.outStage = outStage;
                wos.dnsStage = dnsStage;
                wos.nH       = [hourIndex simHours(hourIndex)];
                % The cascade with the highest DNS
                wds.outStage = outStage;
                wds.dnsStage = dnsStage;
                wds.nH       = [hourIndex simHours(hourIndex)];
                % Note: In the first iteration they are the same!
            else
                % Replace the worst cascade with the current if the current has 
                % more stages or the same stages with worst but higher DNS 
                if length(outStage) > length(wos.outStage) || (length(outStage) == length(wos.outStage) ...
                        && cell2mat(dnsStage(end)) > cell2mat(wos.dnsStage(end)))
                    wos.outStage = outStage;
                    wos.dnsStage = dnsStage;
                    wos.nH       = [hourIndex simHours(hourIndex)];
                end
                % Replace the worst cascade with the current if the current has higher DNS 
                if cell2mat(dnsStage(end)) > cell2mat(wds.dnsStage(end)) || (cell2mat(dnsStage(end)) == ...
                        cell2mat(wds.dnsStage(end)) && length(outStage) > length(wds.outStage))
                    wds.outStage = outStage;
                    wds.dnsStage = dnsStage;
                    wds.nH       = [hourIndex simHours(hourIndex)];
                end
            end
        end
    end
    
    %% Get bus numbers for the contingencies
    branch = data.branch;
    for i = 1 : length(wds.outStage)
        wds.outStageBus{i} = branch(wds.outStage{i},[1,2]);
    end
    for i = 1 : length(wos.outStage)
        wos.outStageBus{i} = branch(wos.outStage{i},[1,2]);
    end
    
    %% Record the power demand at the hour of occurrence
    if zoneRes == 1 % all zones
        wos.Demand = demand(wos.nH(2));
        wds.Demand = demand(wds.nH(2));
    else % selected zones
        wos.Demand = demandZ(wos.nH(1));
        wds.Demand = demandZ(wds.nH(1));
    end
end
