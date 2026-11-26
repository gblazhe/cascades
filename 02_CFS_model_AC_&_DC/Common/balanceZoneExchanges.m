function [imports, available] = balanceZoneExchanges(zones, parts, imports, combinations, reservIn, FC, frequency)
% BALANCEZONEEXCHANGES Reduce infeasible exchanges and propagate corrections.
% Each sweep treats all zones together. Reductions are proportional to the
% remaining transfer and cannot reverse it. Local deficits left after all
% exports are withdrawn remain for the existing shedding/redispatch policy.
%
% Inputs:
% zones             control-zone identifiers, imbalances and sizes
% parts             network structure for each zone
% imports           scheduled net imports for each zone (MW)
% combinations      zone pairs, directed transfers and spare tie capacity
% reservIn          whether supplied reserve schedules are used
% FC                frequency characteristic for standalone legacy calls
% frequency         optional [bus identifier, common AC-area frequency drop]
%
% Outputs:
% imports           feasible remaining exchange obligations (MW)
% available         zone identifiers and upward/downward capabilities (MW)
%
%% History of changes/modifications/upgrades
% When              % Who               % What
% 16.11.2026        B.Gjorgiev          Propagated bounded exchange reductions (assisted by Codex, Astra 6.0)
% 16.11.2026        B.Gjorgiev          Used common AC-area frequency for capability (assisted by Codex, Astra 6.0)

    %% Calculate upward and downward response available in each zone
    if nargin < 7, frequency = []; end
    [~,PG,~,~,~,~,~,GEN_STATUS,PMAX,~,~,~,~,~,~,~,~,~,~,~,~,~,~,~,~,~,~,~, ...
        R1_POS,R1_NEG,R2_POS,R2_NEG] = idxGen;
    count = size(zones,1);
    physical = zeros(count,2); scheduled = physical;
    for i = 1:count
        [gen,cancelUp,cancelDown] = updateReserveState(parts{i}.genDI);
        online = gen(:,GEN_STATUS)>0;
        up = max(gen(:,PMAX)-gen(:,PG),0).*online;
        down = max(gen(:,PG),0).*online;
        physical(i,:) = [sum(up) sum(down)];
        procuredUp = min(up,cancelUp+sum(gen(:,[R1_POS R2_POS]),2));
        procuredDown = min(down,cancelDown+sum(gen(:,[R1_NEG R2_NEG]),2));
        if ~isempty(frequency)
            [~,rows] = ismember(gen(:,1),frequency(:,1));
            emergency = abs(frequency(rows,2))>=0.2;
            procuredUp(emergency) = up(emergency);
            procuredDown(emergency) = down(emergency);
        end
        scheduled(i,:) = [sum(procuredUp) sum(procuredDown)];
    end
    % The row zone exports to the column zone.
    transfers = zeros(count);
    for i = 1:size(combinations,1)
        [~,a] = ismember(combinations(i,1),zones(:,1));
        [~,b] = ismember(combinations(i,2),zones(:,1));
        transfers(a,b) = max(combinations(i,3),0);
        transfers(b,a) = max(combinations(i,4),0);
    end

    %% Reduce transfers that exceed either zone's balancing capability
    while true
        capability = physical;
        if reservIn == 1
            if isempty(frequency)
                limited = arrayfun(@(i) abs(frequencyDeviation(zones(i,2)-imports(i),FC))<.2,(1:count)');
                capability(limited,:) = scheduled(limited,:);
            else
                capability = scheduled;
            end
        end
        export = sum(transfers,2); import = sum(transfers,1)';
        shortfall = max(zones(:,2)-imports-capability(:,1),0);
        surplus = max(imports-zones(:,2)-capability(:,2),0);
        exportRatio = zeros(count,1); importRatio = exportRatio;
        exporting = export>0; importing = import>0;
        exportRatio(exporting) = min(shortfall(exporting)./export(exporting),1);
        importRatio(importing) = min(surplus(importing)./import(importing),1);
        % Apply the larger fractional reduction to both ends of the transfer.
        reduction = transfers.*max(exportRatio,importRatio');
        if max(reduction,[],'all')<1e-10, break, end
        transfers = max(transfers-reduction,0);
        imports = imports+sum(reduction,2)-sum(reduction,1)';
    end
    available = [zones(:,1) capability];
end
