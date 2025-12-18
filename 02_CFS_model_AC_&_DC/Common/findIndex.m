function [ idxGlobal ]= findIndex( mpc, mpcIsland )
% FINDINDEX maps the indices of the branches of the current island in the
% initial branch structure. This allows us to update the branch data from 
% the original mpc structure after the islands are formed and assessed.
%
% Each original branch index is used at most once.
% If island contains N branches identical to N original branches, each
% island branch is matched to exactly one distinct original index.

% Inputs:
% mpc                the mpc data structure of the power system
% mpcIsland          the mpc data structure of the current island

% Outputs:          
% idxGlobal       the island branch index mapped according to the initial branch index

%% History of changes/modifications/upgrades
% When              % Who               % What
% 00.00.2018        B. Li               Created
% 00.00.2018        B. Gjorgiev         Upgraded so it can recognize parallel circuits
% 11.12.2025        B. Gjorgiev         Upgraded for robustness, with the help of ChatGPT.

    %% Initiate
    % FINDINDEX assigns each island branch a unique corresponding index from the
    % original MPC branch list. 
    %
    % This function handles:
    %   - parallel branches   (multiple identical lines between two buses)
    %   - reversed branches   (mpcIsland may list j->i while mpc lists i->j)
    %   - arbitrary sorting   (mapping remains stable even if branches are reordered)
    %
    % The essential requirement:
    %   Each original branch index must be used AT MOST ONCE.
    %   If island contains N branches identical to N original branches, 
    %   each island branch is matched to exactly one distinct original index.
    
    %% Extract endpoints of original and island branches
    orig_f = mpc.branch(:,1);   % from-bus of each branch in original case
    orig_t = mpc.branch(:,2);   % to-bus of each branch in original case
    
    isl_f  = mpcIsland.branch(:,1);  % from-bus of island branch
    isl_t  = mpcIsland.branch(:,2);  % to-bus of island branch
    
    n_island = size(mpcIsland.branch,1);  % number of branches in the island
    
    % Final output: one scalar index per island branch
    idxGlobal = zeros(n_island,1);
    
    %% For each island branch, collect *all* original indices that match either (from,to) or (to,from).
    % This collects the full pool of physically identical branches. 
    % Parallel or reversed lines will appear as multiple matches.
    matches = cell(n_island,1);  % each cell will contain all candidate matches
    for k = 1:n_island
        f = isl_f(k);
        t = isl_t(k);
    
        % Matches with same orientation
        m1 = find(orig_f == f & orig_t == t);
    
        % Matches with reversed orientation (important for proper islanding)
        m2 = find(orig_f == t & orig_t == f);
    
        % Combine all physically equivalent branches
        matches{k} = [m1; m2];
    end
    
    %% Flatten all match lists and ensure consistency.
    % This is mainly a sanity check so that logic errors (if they arise) are
    % detected early instead of silently producing bad mappings.
    allMatches = vertcat(matches{:});     % concatenates all candidate lists
    counts = cellfun(@numel, matches);    % number of matches per island branch
    
    % Sanity check: total element count should match total concatenated list
    if sum(counts) ~= numel(allMatches)
        error('Mismatch in match counting: internal list assembly failure.');
    end
    
    %% Assign each island branch ONE unique original index.
    % We walk through island branches in order and:
    %   - inspect its candidate list
    %   - choose the first unused original index
    %   - mark that original index as used
    %
    % This prevents duplicates and guarantees a one-to-one mapping.
    used = false(size(orig_f));  % tracks whether each original branch index is consumed
    for k = 1:n_island
        candidates = matches{k};    % all possible matches for this island branch
    
        % find first candidate not yet used
        pickIdx = find(~used(candidates), 1, 'first');
    
        if isempty(pickIdx)
            % This should never happen unless island branches exceed physically
            % available original branches. Indicates malformed islanding or data.
            error('No unused matching branch available for island branch #%d.', k);
        end
    
        chosen = candidates(pickIdx);  % actual original index selected
        idxGlobal(k) = chosen;         % store mapping result
        used(chosen) = true;           % prevent reuse of this original branch
    end  
end