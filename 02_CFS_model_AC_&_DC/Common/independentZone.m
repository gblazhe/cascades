function [ mpcIslandReturn, unconCheck ] = independentZone( mpcIsland, zone, ZONE, BR_STATUS, tieID)
% INDEPENDENTZONE extracts the buses and equipment of one control zone.
% Explicit bus selection retains disconnected components and singletons,
% while excluding all connections to other zones.
%==========================================================================

% Inputs:
% mpcIsland         the mpc data structure of the current island
% zone              the current zone of interest
% BR_STATUS         status of the lines within the control zone
% tieID             retained for call compatibility; extraction uses bus rows.

% Outputs:          
% mpcIslandReturn   the updated mpc data structure of the current island

%% History of changes/modifications/upgrades
% When              % Who                     % What
% 12.12.2025        A. Stankovski             Created
% 18.12.2025        B. Gjorgiev               Updated for catching/correcting zone index inadequacy 
% 15.11.2026        B. Gjorgiev               Preserved parent row order and scalar metadata across zone components (assisted by Codex, Astra 6.0)
% 16.11.2026        B. Gjorgiev               Excluded offline zone connections (assisted by Codex, Astra 6.0)
% 16.11.2026        B. Gjorgiev               Extracted explicit zone bus rows, including singletons (assisted by Codex, Astra 6.0)

    rows = find(mpcIsland.bus(:,ZONE)==zone);
    ids = mpcIsland.bus(rows,1);
    internal = all(ismember(mpcIsland.branch(:,1:2),ids),2) ...
        & mpcIsland.branch(:,BR_STATUS)>0;
    unconCheck = ~any(internal);
    % Explicit bus groups preserve row order and all generator metadata.
    % They also retain singleton fragments instead of returning the island.
    mpcIslandReturn = extractIslands(mpcIsland,{rows},1);
end
