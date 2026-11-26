function state = recordReserveDemand(state, before, after, obs, stage, blackout)
% RECORDRESERVEDEMAND observes balancing actions without modifying the network.
% State is bus-indexed so generation response and frequency-related shedding
% follow their physical locations when islands split. Required MW includes
% response already activated and earlier shedding; stages are never summed.
% Transfer is the change of scheduled imports during this control call.

%% History of changes/modifications/upgrades
% 06.11.2026        B. Gjorgiev          Added observational balancing records (assisted by Codex, Astra 6.0)
    
    %% Sum generator output at each island bus before and after control
    [~,b] = ismember(before.bus(:,1),state.busID);
    [~,gb] = ismember(before.gen(:,1),before.bus(:,1));
    [~,ga] = ismember(after.gen(:,1),before.bus(:,1));
    generationBefore = accumarray(gb,before.gen(:,2),[numel(b) 1]);
    generationAfter = accumarray(ga,after.gen(:,2),[numel(b) 1]);

    % Retain net response, including pumping stopped at zero generation.
    previous = state.response(b);
    shed = state.shed(b);
    delta = generationAfter-generationBefore;
    response = previous + delta;
    if blackout, response(:) = 0; end

    % Include earlier response and shedding in the reserve requirement for each zone.
    % An increase in net imports reduces the MW required from local control.
    for k = 1:numel(obs.zones)
        z = obs.zones(k);
        group = obs.bus(:,3)==z | z==0;
        required = sum(previous(group)) + sum(shed(group)) ...
            + obs.imbalance(k) - obs.transfer(k);
        delivered = sum(response(group));
        values = [max(required,0),max(-required,0), ...
            max(delivered,0),max(-delivered,0), ...
            max(required-max(delivered,0),0),max(-required-max(-delivered,0),0)];
        % Share the zonal totals equally across its buses for later aggregation.
        state.current(b(group),:) = repmat(values/sum(group),sum(group),1);
        % Stage, island anchor bus, control zone, original incremental
        % imbalance, transferred imports, required/delivered/unmet up/down.
        state.records(end+1,:) = [stage,min(before.bus(:,1)),z, ...
            obs.imbalance(k),obs.transfer(k),values];
    end
    state.response(b) = response;
    state.shed(b) = shed + max(before.bus(:,3)-after.bus(:,3),0);
end
