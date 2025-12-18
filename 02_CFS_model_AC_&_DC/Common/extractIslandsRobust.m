function mpck = extractIslandsRobust(mpc, varargin)
% extractIslandsRobust finds and extracts each island in a network
% NOTE: this is an extension of the original Matpower function. It allows 
% us to distinguish between dispatchable and non-dispatchable generators.
% Function features:
%   MPC_ARRAY = EXTRACT_ISLANDS(MPC)
%   MPC_ARRAY = EXTRACT_ISLANDS(MPC, GROUPS)
%   MPC_K = EXTRACT_ISLANDS(MPC, K)
%   MPC_K = EXTRACT_ISLANDS(MPC, GROUPS, K)
%   MPC_K = EXTRACT_ISLANDS(MPC, K, CUSTOM)
%   MPC_K = EXTRACT_ISLANDS(MPC, GROUPS, K, CUSTOM)
%
%   Returns a cell array of MATPOWER case structs for each island in
%   the input case struct. If the optional second argument is a cell
%   array GROUPS it is assumed to be a cell array of vectors of bus
%   indices for each island (as returned by FIND_ISLANDS). Providing
%   the GROUPS avoids the need for another traversal of the network
%   connectivity and can save a significant amount of time on very
%   large systems. If an additional argument K is included, it indicates
%   which island(s) to return and the return value is a single case
%   struct, rather than a cell array. If K is a scalar or vector, it
%   it specifies the index(indices) of the island(s) to include in
%   the resulting case file. K can also be the string 'all' which
%   will include all islands. This is the same as simply eliminating
%   all isolated buses.
%
%   A final optional argument CUSTOM is a struct that can be used to
%   indicate custom fields of MPC from which to extract data
%   corresponding to buses generators, branches or DC lines. It has
%   the following structure:
%
%       CUSTOM.<ORDERING>{DIM} = FIELDS
%
%   <ORDERING> is either 'bus', 'gen', 'branch' or 'dcline' and
%   indicates that dimension DIM of FIELDS has dimensions
%   corresponding to this <ORDERING> and should have the appropriate
%   dimension extracted as well. FIELDS is a cell array, where
%   each element is either a single string (field name of MPC) or
%   a cell array of strings (nested fields of MPC).
%
%   Examples:
%       Extract each island into it's own case struct:
%           mpc_list = extract_islands(mpc);
%
%       Extract the 2nd (that is, 2nd largest) island:
%           mpc2 = extract_islands(mpc, 2);
%
%       Extract the first and 3rd islands without a re-traverals of the
%       network:
%           groups = find_islands(mpc);
%           mpc1 = extract_islands(mpc, groups, 1);
%           mpc3 = extract_islands(mpc, groups, 3);
%
%       Extract the 2nd island, including custom fields, where
%       mpc.bus_name{b} contains the name of bus b, and mpc.genfuel{g},
%       mpc.emissions.rate(g, :), and mpc.genloc(:, g) contain,
%       respectively, the generator's fuel type, emission rates and
%       location coordinates:
%           custom.bus{1} = {'bus_name'};
%           custom.gen{1} = {'genfuel', {'emissions', 'rate'}};
%           custom.gen{2} = {'genloc'};
%           mpc = extract_islands(mpc, 1, custom);
%
%   See also FIND_ISLANDS, CASE_INFO, CONNECTED_COMPONENTS.

%   MATPOWER
%   Copyright (c) 2012-2016 by Power System Engineering Research Center (PSERC)
%   by Ray Zimmerman, PSERC Cornell
%
%   This file is part of MATPOWER.
%   Covered by the 3-clause BSD License (see LICENSE file for details).
%   See http://www.pserc.cornell.edu/matpower/ for more info.

%% History of changes/modifications/upgrades
%% History of changes/modifications/upgrades
% When              % Who                     % What
% 00.00.2017        B. Gjorgiev               Created based on a previous modification by B. Li
% 11.26.2025        B. Gjorgiev               Extended for robustness. Assisted by ChatGPT.

%% Define named indices into data matrices
[~, ~, ~, ~, BUS_I, ~, ~, ~, ~, ~, ~, ~, ...
    ~, ~, ~, ~, ~, ~, ~, ~, ~] = idx_bus;
[GEN_BUS, ~, ~, ~, ~, ~, ~, GEN_STATUS, ~, ~, ...
    ~, ~, ~, ~, ~, ~, ~, ~, ~, ~, ~, ~, ~, ~, ~] = idx_gen;
[F_BUS, T_BUS, ~, ~, ~, ~, ~, ~, ~, ~, BR_STATUS, ...
    ~, ~, ~, ~, ~, ~, ~, ~, ~, ~] = idx_brch; 
c = idx_dcline;

%% set up connectivity matrices
nb  = size(mpc.bus, 1);
nl  = size(mpc.branch, 1);
if isfield(mpc, 'dcline')
    ndc = size(mpc.dcline, 1);
else
    ndc = 0;
end
ng  = size(mpc.gen, 1);

% Detect whether genDI / genND exist and are non-empty
hasDI = isfield(mpc, 'genDI') && ~isempty(mpc.genDI);
hasND = isfield(mpc, 'genND') && ~isempty(mpc.genND);
ngd = 0; ngn = 0;
if hasDI, ngd = size(mpc.genDI, 1); end
if hasND, ngn = size(mpc.genND, 1); end

% Mapping from bus number to index (handles non-consecutive BUS_I)
e2i = sparse(mpc.bus(:, BUS_I), ones(nb, 1), 1:nb, max(mpc.bus(:, BUS_I)), 1);

C_on = sparse(1:nl, e2i(mpc.branch(:, F_BUS)), -mpc.branch(:, BR_STATUS), nl, nb) + ...
       sparse(1:nl, e2i(mpc.branch(:, T_BUS)),  mpc.branch(:, BR_STATUS), nl, nb);
C = sparse(1:nl, e2i(mpc.branch(:, F_BUS)), -1, nl, nb) + ...
    sparse(1:nl, e2i(mpc.branch(:, T_BUS)),  1, nl, nb);

if ndc
    Cdc_on = sparse(1:ndc, e2i(mpc.dcline(:, c.F_BUS)), -mpc.dcline(:, c.BR_STATUS), ndc, nb) + ...
            sparse(1:ndc, e2i(mpc.dcline(:, c.T_BUS)),  mpc.dcline(:, c.BR_STATUS), ndc, nb);
    Cdc = sparse(1:ndc, e2i(mpc.dcline(:, c.F_BUS)), -1, ndc, nb) + ...
          sparse(1:ndc, e2i(mpc.dcline(:, c.T_BUS)),  1, ndc, nb);
end

Cg_on = sparse(1:ng, e2i(mpc.gen(:, GEN_BUS)), mpc.gen(:, GEN_STATUS), ng, nb);
Cg    = sparse(1:ng, e2i(mpc.gen(:, GEN_BUS)), 1, ng, nb);

if hasDI
    Cgd = sparse(1:ngd, e2i(mpc.genDI(:, GEN_BUS)), 1, ngd, nb);
end
if hasND
    Cgn = sparse(1:ngn, e2i(mpc.genND(:, GEN_BUS)), 1, ngn, nb);
end

%% Parse optional inputs (groups, k, custom)
if nargin >= 2 && iscell(varargin{1})
    groups = varargin{1};
    argOff = 1;
else
    groups = {};
    argOff = 0;
end

if argOff+1 <= nargin-1
    k = varargin{argOff+1};
else
    k = [];
end

if argOff+2 <= nargin-1
    custom = varargin{argOff+2};
else
    custom = struct();
end

%% Find islands if not provided
if isempty(groups)
    groups = connected_components(C_on);
end

%% Determine islands to extract
if isempty(k)
    g1 = 1;
    gn = length(groups);
else
    if ischar(k)
        if strcmpi(k, 'all')
            k = (1:length(groups))';
        else
            error('extractIslands: K = ''%s'' is not a valid input', k);
        end
    end
    if max(k) > length(groups)
        error('extractIslands: cannot extract island %d, network has only %d islands', max(k), length(groups));
    end
    if length(k) > 1
        tmpgroup = groups{k(1)};
        for jj = 2:length(k)
            tmpgroup = union(tmpgroup, groups{k(jj)});
        end
        groups = { tmpgroup };
        g1 = 1;
        gn = 1;
    else
        g1 = k;
        gn = k;
    end
end

%% Optional: enable sanity checks (set to true while debugging)
sanityCheck = false;

%% Extract islands
mpck = cell(1,gn-g1+1);
for ii = g1:gn
    kk = ii - g1 + 1;
    b  = groups{ii};                      % buses in group ii
    ibr = find(sum(abs(C(:, b)), 2) & ~sum(C(:, b), 2));   % branches internal to island
    ig  = find(sum(Cg(:, b), 2));         % gens in island (indices into mpc.gen)
    
    if hasDI
        igd = find(sum(Cgd(:, b), 2));   % indices into mpc.genDI
    else
        igd = [];
    end
    if hasND
        ign = find(sum(Cgn(:, b), 2));   % indices into mpc.genND
    else
        ign = [];
    end
    
    if ndc
        idc = find(sum(abs(Cdc(:, b)), 2) & ~sum(Cdc(:, b), 2));
    else
        idc = [];
    end
    
    % Create island MP C
    this = mpc;                           % copy template
    this.bus    = mpc.bus(b, :);
    this.branch = mpc.branch(ibr, :);
    
    % Extract island gens (note: ig indexes into global mpc.gen)
    if ~isempty(ig)
        this.gen = mpc.gen(ig, :);
    else
        this.gen = zeros(0, size(mpc.gen, 2)); % empty with correct width
    end
    
    % Extract DI/ND sublists (preserve original ordering contained in mpc.genDI/genND)
    if hasDI
        if ~isempty(igd)
            this.genDI = mpc.genDI(igd, :);
        else
            this.genDI = zeros(0, size(mpc.genDI, 2));
        end
    else
        this.genDI = zeros(0, size(mpc.gen,2)); % empty, same column count as gen
    end
    if hasND
        if ~isempty(ign)
            this.genND = mpc.genND(ign, :);
        else
            this.genND = zeros(0, size(mpc.genND, 2));
        end
    else
        this.genND = zeros(0, size(mpc.gen,2));
    end
    
    % If no genDI present in original but all gens are ND (or vice versa), keep fields defined
    % (keeps downstream code robust expecting these fields)
    
    % Handle gencost if present
    if isfield(mpc, 'gencost') && ~isempty(mpc.gencost)
        % gencost can be [ng x ?] or [2*ng x ?] (piecewise)
        [r, ~] = size(mpc.gencost);
        if r == 2*ng
            % piecewise stored as [P; Q] or similar in some MATPOWER setups
            if isempty(ig)
                this.gencost = zeros(0, size(mpc.gencost, 2));
            else
                this.gencost = mpc.gencost([ig; ng+ig], :);
            end
        elseif r == ng
            if isempty(ig)
                this.gencost = zeros(0, size(mpc.gencost, 2));
            else
                this.gencost = mpc.gencost(ig, :);
            end
        else
            % Unknown mapping: try to select rows that correspond to global gens,
            % but be conservative and return empty or a warning.
            warning('extractIslands: unexpected gencost size (%d). gencost for island set to empty.', r);
            this.gencost = zeros(0, size(mpc.gencost, 2));
        end
    end
    
    % Dcline handling
    if ndc
        this.dcline = mpc.dcline(idc, :);
        if isfield(mpc, 'dclinecost') && ~isempty(mpc.dclinecost)
            this.dclinecost = mpc.dclinecost(idc, :);
        end
    end
    
    % Handle custom fields similarly to MATPOWER original, but with robust indices and
    % without index variable collisions
    orderings = {'bus', 'gen', 'branch', 'dcline'};
    indexes = { b, ig, ibr, idc };
    for ordIdx = 1:length(orderings)
        ord = orderings{ordIdx};
        if isfield(custom, ord)
            for dimIdx = 1:length(custom.(ord))
                fieldsCell = custom.(ord){dimIdx};
                for fIdx = 1:length(fieldsCell)
                    fld = fieldsCell{fIdx};
                    if ischar(fld)
                        fld = { fld };
                    end
                    % Build subsref/subsasgn indexing structure for nested fields
                    tmp = this;
                    skip = false;
                    S = struct('type', {}, 'subs', {});
                    for m = 1:length(fld)
                        S(m).type = '.';
                        S(m).subs = fld{m};
                        if isfield(tmp, fld{m}) && ~isempty(tmp.(fld{m}))
                            tmp = tmp.(fld{m});
                        else
                            skip = true;
                            break;
                        end
                    end
                    if ~skip
                        try
                            val = subsref(this, S);
                            val_reordered = get_reorder(val, indexes{ordIdx}, dimIdx);
                            this = subsasgn(this, S, val_reordered);
                        catch ME
                            warning('extractIslands: failed to reorder custom field %s: %s', strjoin(fld, '.'), ME.message);
                        end
                    end
                end
            end
        end
    end
    
    % Optional sanity check: ensure this.gen is equal to [this.genDI; this.genND]
    if sanityCheck
        concatenated = [this.genDI; this.genND];
        if size(concatenated, 1) ~= size(this.gen, 1) || ...
           (size(concatenated,1) > 0 && any(any(concatenated ~= this.gen)))
            warning('extractIslands: sanity check failed for island %d: gen vs (genDI;genND) mismatch', ii);
        end
    end
    
    mpck{kk} = this;
end

% Return single struct if k specified
if ~isempty(k)
    mpck = mpck{1};
end

end
