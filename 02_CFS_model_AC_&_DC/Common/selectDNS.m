function [dns,stages] = selectDNS(dns,stages,initial,cp,branches)
% SELECTDNS Applies the selected DNS definition after the physical cascade.
% Only served pre-event demand in qualifying pockets is deducted. Prior OPF
% shedding and later cascade losses remain counted.

% Inputs:
% dns            Final per-bus total DNS.
% stages         Cell array of cumulative per-bus stage DNS.
% initial        Dispatched pre-event network.
% cp             Control parameters, optionally with precomputed radialPockets.
% branches       Branch indices in the initiating outage set.

% Outputs:
% dns            Final per-bus DNS under the selected definition.
% stages         Cumulative stage DNS under the same definition.

%% History of changes/modifications/upgrades
% When              % Who               % What
% 25.10.2026        B.Gjorgiev          Created (assisted by Codex, Astra 6.0)

    %% Find radial load pockets for the initiating outages under residual DNS
    if ~strcmp(dnsMode(cp),'residual') || isempty(branches), return; end
    if isfield(cp,'radialPockets')
        pockets = cp.radialPockets;
    else
        pockets = radialLoadPockets(initial,branches);
    end

    % Count each affected bus once and limit its deduction to the smaller of
    % final DNS and the demand served before the event.
    buses = unique(vertcat(pockets{branches}));
    deduction = zeros(size(dns));
    deduction(buses) = min(dns(buses),max(initial.bus(buses,3),0));
    dns = max(dns-deduction,0);
    for stage = 1:numel(stages)
        if ~isempty(stages{stage})
            stages{stage} = max(stages{stage}-deduction,0);
        end
    end
end
