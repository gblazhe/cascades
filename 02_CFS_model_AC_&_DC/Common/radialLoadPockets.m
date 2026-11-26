function pockets = radialLoadPockets(mpc, branches)
% RADIALLOADPOCKETS Identifies load-only pockets behind one pre-event supply branch.
% Topology and sources are assessed before the starting outages. Available
% generation, imports and alternative live connections prevent exclusion.

% Inputs:
% mpc            Dispatched pre-event MATPOWER network.
% branches       Candidate initiating branch indices, numeric or cell array.

% Outputs:
% pockets        Cell per branch containing bus-row indices of its load-only pocket.

%% History of changes/modifications/upgrades
% When              % Who               % What
% 25.10.2026        B.Gjorgiev          Created (assisted by Codex, Astra 6.0)

    %% Identify load-only pockets 
    nb = size(mpc.bus,1);
    nl = size(mpc.branch,1);

    % Collect the initiating branch indices in one list and index the results by branch row.
    pockets = cell(nl,1);
    if iscell(branches)
        branches = cellfun(@(x) x(:),branches,'UniformOutput',false);
        branches = vertcat(branches{:});
    end

    % Map the ends of in-service branches and DC links to bus rows.
    active = find(mpc.branch(:,11) ~= 0);
    [~,ends] = ismember(mpc.branch(active,1:2),mpc.bus(:,1));
    if isfield(mpc,'dcline') && ~isempty(mpc.dcline)
        dc = mpc.dcline(mpc.dcline(:,3) ~= 0,1:2);
        [~,dc] = ismember(dc,mpc.bus(:,1));
        ends = [ends;dc];
    end
    
    % Identify the pre-event islands and their sources of supply.
    grid = graph(ends(:,1),ends(:,2),[],nb);
    before = conncomp(grid);
    source = mpc.bus(:,3) < 0;
    online = mpc.gen(:,8) > 0 & (mpc.gen(:,9) > 0 | mpc.gen(:,2) > 0);
    source(ismember(mpc.bus(:,1),mpc.gen(online,1))) = true;
    candidates = intersect(unique(branches(:)),active);
    % Remove one candidate branch at a time and check which buses lose their supply.
    for branch = candidates'
        row = find(active == branch,1);
        remaining = ends;
        remaining(row,:) = [];
        after = conncomp(graph(remaining(:,1),remaining(:,2),[],nb));
        a = ends(row,1); b = ends(row,2);
        if after(a) == after(b), continue; end
        % An already source-free island does not lose a supply connection.
        if ~any(source(before == before(a))), continue; end
        for component = [after(a) after(b)]
            buses = find(after == component)';
            if ~any(source(buses)) && any(mpc.bus(buses,3) > 0)
                pockets{branch} = buses;
            end
        end
    end
end
