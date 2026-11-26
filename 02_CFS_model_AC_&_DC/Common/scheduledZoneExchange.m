function [imports, combinations] = scheduledZoneExchange(mpc, zones, parent, zoneCoeff, RATE)
% SCHEDULEDZONEEXCHANGE Carry parent exchanges through island/zone changes.
% Reassign branch endpoints by bus identity, including former internal lines
% that become ties after singleton merger. The importing zone pays AC losses.
%
% Inputs:
% mpc               the current island with its current control-zone labels
% zones             current zone identifiers, imbalances and sizes
% parent            pre-event bus identities and branch flows
% zoneCoeff         relative zone-merger threshold
% RATE              selected branch-rating column
%
% Outputs:
% imports           inherited net imports for each current zone (MW)
% combinations      zone pairs, directed transfers and spare tie capacity

%% History of changes/modifications/upgrades
% When              % Who               % What
% 16.11.2026        B.Gjorgiev          Preserved schedules through fragment mergers (assisted by Codex, Astra 6.0)
% 16.11.2026        B.Gjorgiev          Used named matrix-column indices (assisted by Codex, Astra 6.0)

    %% Identify the parent zones represented in the current island
    [~,~,~,~,BUS_I,~,~,~,~,~,~,~,~,~,ZONE] = idx_bus;
    BR_STATUS = MPTool.brch.BR_STATUS; PF = MPTool.brch.PF; PT = MPTool.brch.PT;
    F_BUS = MPTool.brch.F_BUS; T_BUS = MPTool.brch.T_BUS;
    count = size(zones,1);
    imports = zeros(count,1); combinations = zeros(0,5);
    if count < 2, return, end
    [~,rows] = ismember(mpc.bus(:,BUS_I),parent.busPF(:,1));
    ancestors = parent.busPF(rows,2);
    parentSize = zeros(count,1);
    for i = 1:count
        ids = unique(ancestors(mpc.bus(:,ZONE)==zones(i,1)));
        parentSize(i) = sum(ismember(parent.busPF(:,2),ids));
    end
    if all(zones(:,3)<=zoneCoeff*parentSize), return, end
    
    % Recover scheduled transfers from parent branch flows using the current zone labels.
    flows = parent.branchFlows;
    [fromPresent,from] = ismember(flows(:,F_BUS),mpc.bus(:,BUS_I));
    [toPresent,to] = ismember(flows(:,T_BUS),mpc.bus(:,BUS_I));
    keep = fromPresent & toPresent & flows(:,BR_STATUS)>0;
    flows = flows(keep,:); from = from(keep); to = to(keep);
    fromZone = mpc.bus(from,ZONE); toZone = mpc.bus(to,ZONE);
    keep = fromZone~=toZone;
    flows = flows(keep,:); fromZone = fromZone(keep); toZone = toZone(keep);
    dc = MPTool.getBranchType(flows); flows(dc,PT) = -flows(dc,PT);
    % Use the sending-end MW in either flow direction.
    power = flows(:,PF);
    reverse = power<0; power(reverse) = -flows(reverse,PT);
    [~,from] = ismember(fromZone,zones(:,1)); [~,to] = ismember(toZone,zones(:,1));
    imports = accumarray(to,power,[count 1])-accumarray(from,power,[count 1]);

    % Keep old exchange partners even if their direct tie has tripped, while
    % allowing hybrid assistance only over a remaining physical connection.
    live = mpc.branch(mpc.branch(:,BR_STATUS)>0,:);
    [~,a] = ismember(live(:,F_BUS),mpc.bus(:,BUS_I));
    [~,b] = ismember(live(:,T_BUS),mpc.bus(:,BUS_I));
    pairs = sort([mpc.bus(a,ZONE) mpc.bus(b,ZONE)],2);
    livePairs = pairs(pairs(:,1)~=pairs(:,2),:);
    pairs = unique([livePairs;sort([fromZone toZone],2)],'rows');
    combinations = [pairs zeros(size(pairs,1),3)];
    for i = 1:size(pairs,1)
        forward = fromZone==pairs(i,1) & toZone==pairs(i,2);
        backward = fromZone==pairs(i,2) & toZone==pairs(i,1);
        value = sum(power(forward))-sum(power(backward));
        combinations(i,3:4) = [value -value];
        connected = (mpc.bus(a,ZONE)==pairs(i,1) & mpc.bus(b,ZONE)==pairs(i,2)) ...
            | (mpc.bus(a,ZONE)==pairs(i,2) & mpc.bus(b,ZONE)==pairs(i,1));
        if any(connected)
            limits = live(connected,RATE)-abs(live(connected,[PF PT]));
            combinations(i,5) = max(min(limits,[],'all'),0);
        end
    end
end
