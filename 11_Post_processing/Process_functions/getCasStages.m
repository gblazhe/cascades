function [stageTotal, st, stZ] = getCasStages(cfsRes, contBranchList, idxBZ)
% getCasStages gets the stages and computes the DNS at each stage

% Inputs:
% cfsRes             the cascading failure simulation results structure
% contBranchList     the contingency list

% Outputs:
% st                 a data structure of outages and the associated DNS for all zones
% stZ                a data structure of outages and the associated DNS for the selected zones

%% History of changes/modifications/upgrades
% When              % Who               % What
% 22.07.2024        B. Gjorgiev         Created

    %% Get the raw cascading stage data
    stageTotal  = cat(2,cfsRes.stageTotal);
    outage      = getStructField(stageTotal, 'outage')';
    dnsBusStage = getStructField(stageTotal, 'dnsBusStage')';
    
    % Process the data, i.e. calculate the DNS at each stage, all zones and the selected zones
    if length(contBranchList) > 1
        dnsStage   = cell(length(dnsBusStage),1); % DNS at each stage, all zones
        dnsStageZ  = cell(length(dnsBusStage),1); % DNS at each state, selected zones only
        for i = 1 : length(dnsBusStage)
            % Get the DNS at each bus, at each stage, at each set of contingencies, for the current hour "i"
            dnsBusH  = dnsBusStage{i};
            dnsBusHZ = dnsBusStage{i};
            for j = 1 : length(dnsBusH)
                % Get the DNS at each bus, at each stage, for the current set of contingencies "j"
                dnsBusHC  = dnsBusH{j};
                dnsBusHCZ = dnsBusH{j};
                for k = 1 : length(dnsBusHC)
                    % Open the cell
                    a = dnsBusHC{k};
                    % Set the DNS at each bus not belonging to the selected zones to zero
                    a(idxBZ) = 0;
                    % Update the cells
                    dnsBusHC{k}  = sum(dnsBusHC{k});
                    dnsBusHCZ{k} = sum(a);
                end
                % Update the cells for current set of contingency
                dnsBusH{j}  = dnsBusHC;
                dnsBusHZ{j} = dnsBusHCZ;
            end
            % Update the cells for the current demand hour 
            dnsStage{i}  = dnsBusH;
            dnsStageZ{i} = dnsBusHZ;
        end
        % Create data structures
        st  = struct('outage',outage, 'dns', dnsStage);  % all zones
        stZ = struct('outage',outage, 'dns', dnsStageZ); % selected zones
    else % for the simple run of the Cascades 
        dnsBusH  = dnsBusStage;
        dnsBusHZ = dnsBusStage;
        outageH   = cell(length(dnsBusH),1);
        for j = 1 : length(dnsBusH)
            % Get the DNS at each bus, at each stage, for the current set of contingencies "j"
            dnsBusHC  = dnsBusH{j};
            dnsBusHCZ = dnsBusH{j};
            for k = 1 : length(dnsBusHC)
                % Open the cell
                a = dnsBusHC{k};
                % Set the DNS at each bus not belonging to the selected zones to zero
                a(idxBZ) = 0;
                % Update the cells
                dnsBusHC{k}  = sum(dnsBusHC{k});
                dnsBusHCZ{k} = sum(a);
            end
            % Update the cells for current set of contingency
            dnsBusH{j}  = {dnsBusHC};
            dnsBusHZ{j} = {dnsBusHCZ};
            outageH{j}  = outage(j);
        end
        st  = struct('outage',outageH, 'dns', dnsBusH);  % all zones
        stZ = struct('outage',outageH, 'dns', dnsBusHZ); % selected zones
    end
end