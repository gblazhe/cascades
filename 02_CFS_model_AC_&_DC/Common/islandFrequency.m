function [frequency, areas] = islandFrequency(mpc, FC, cfsMode, cancLosses)
% ISLANDFREQUENCY estimates settled frequency separately for AC-connected areas.
% HVDC terminal powers enter each area's balance but do not synchronize it.
%
% Inputs:
% mpc               the current network, with extended branch terminal flows
% FC                external MW/Hz coefficient or bounded local droop curve
% cfsMode           1 for AC, 2 for the DC power-flow approximation
% cancLosses        the losses cancellation type
%
% Outputs:
% frequency         [bus identifier, frequency drop in Hz]; negative is surplus
% areas             bus/gen rows and losses plus net HVDC exports for each area
%
%% History of changes/modifications/upgrades
% When              % Who               % What
% 16.11.2026        B.Gjorgiev          Separated frequency from control-zone obligations (assisted by Codex, Astra 6.0)

    %% Identify areas connected by in-service AC branches
    [~,~,~,~,BUS_I,~,PD] = idx_bus;
    [GEN_BUS,PG] = idxGen;
    F_BUS = MPTool.brch.F_BUS; T_BUS = MPTool.brch.T_BUS;
    PF = MPTool.brch.PF; PT = MPTool.brch.PT;
    nb = size(mpc.bus,1);
    groups = ones(nb,1);
    dc = false(0,1); live = false(0,1);
    from = []; to = [];
    if isfield(mpc,'branch') && ~isempty(mpc.branch)
        dc = MPTool.getBranchType(mpc.branch);
        live = mpc.branch(:,MPTool.brch.BR_STATUS)>0;
        [~,from] = ismember(mpc.branch(:,F_BUS),mpc.bus(:,BUS_I));
        [~,to] = ismember(mpc.branch(:,T_BUS),mpc.bus(:,BUS_I));
        if any(dc)
            ac = live & ~dc;
            groups = conncomp(graph(from(ac),to(ac),[],nb))';
        end
    end

    %% Calculate the power imbalance and frequency drop for each AC area
    frequency = [mpc.bus(:,BUS_I) zeros(nb,1)];
    areas = repmat(struct('bus',[],'gen',[],'losses',0),max(groups),1);
    for i = 1:numel(areas)
        buses = find(groups==i);
        generators = find(ismember(mpc.gen(:,GEN_BUS),mpc.bus(buses,BUS_I)));
        part = mpc; part.bus = mpc.bus(buses,:); part.gen = mpc.gen(generators,:);
        losses = 0;
        if isfield(mpc,'branch')
            internal = groups(from)==i & groups(to)==i;
            part.branch = mpc.branch(internal,:);
            losses = calLoss(part,PD,PF,PT,cancLosses,cfsMode);
            % MATPOWER HVDC PF is sent power and PT is received power.
            outward = live & dc & groups(from)==i & groups(to)~=i;
            inward = live & dc & groups(to)==i & groups(from)~=i;
            received = mpc.branch(:,PT);
            if cancLosses == 1, received(dc) = mpc.branch(dc,PF); end
            losses = losses+sum(mpc.branch(outward,PF))-sum(received(inward));
        end
        curve = FC;
        if isstruct(FC), curve = frequencyCharacteristic(part,FC.f0,FC.dampingPct); end
        imbalance = sum(part.bus(:,PD))+losses-sum(part.gen(:,PG));
        frequency(buses,2) = frequencyDeviation(imbalance,curve);
        areas(i) = struct('bus',buses,'gen',generators,'losses',losses);
    end
end
