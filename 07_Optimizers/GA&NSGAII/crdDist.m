function fitness = crdDist(fitness, Fronts)
% CRDDIST performs the crowding distance operator on the population.

% Inputs:
% fitness       [popsize x 6] matrix containing the info of each solution: (1) solution index,
%               (2) objective function 1 values, (3) objective function 2 values, (4) constraint 
%               violation values, (5) feasibility values, (6) non-dominance rank 
% Fronts        a structure where each field contains the indices of each front

% Outputs:
% fitness       [popsize x 7] matrix containing the info of each solution: (1) solution index,
%               (2) objective function 1 values, (3) objective function 2 values, (4) constraint 
%               violation values, (5) feasibility values, (6) non-dominance  rank, (7) crowding distance

%% History of changes/modifications/upgrades
% When              % Who               % What
% 06.11.2025        B.Gjorgiev          Created (ChatGPT used for assistance)
% 27.11.2026        B.Gjorgiev          Handled infinite calibration scores without NaN distances (assisted by Codex, Astra 6.0)

    %% Initialize
    nObj = size(fitness,2) - 3; % exclude index, violation, feasibility, rank
    fitness(:,end+1) = 0;       % initialize crowding distance column
    
    %% Run crowding distance
    for f = 1 : numel(Fronts)
        members = Fronts(f).members;
        nMembers = numel(members);
        
        if nMembers == 0
            continue;
        elseif nMembers <= 2
            % 1 or 2 members → assign infinite distance
            fitness(members,end) = inf;
            continue;
        end
        
        % Extract objective values for this front
        obj_front = fitness(members, 2:1+nObj);  % columns 2:(1+nObj)
        
        % Initialize distances
        distance = zeros(nMembers,1);
        
        for m = 1 : nObj
            [sorted_vals, sorted_idx] = sort(obj_front(:,m));
            distance(sorted_idx(1)) = inf;
            distance(sorted_idx(end)) = inf;

            % Non-finite scores have no normalized spacing. Retain the
            % boundary distances; dominance ranks still prefer finite scores.
            if any(~isfinite(sorted_vals))
                continue;
            end
            
            fmax = max(sorted_vals);
            fmin = min(sorted_vals);
            range = fmax - fmin;
            if range == 0
                range = 1; % avoid division by zero
            end
            
            % Compute normalized distances for interior points
            for k = 2:nMembers-1
                if ~isinf(distance(sorted_idx(k)))
                    distance(sorted_idx(k)) = distance(sorted_idx(k)) + ...
                        (sorted_vals(k+1) - sorted_vals(k-1)) / range;
                end
            end
        end
        
        % Optional: penalize infeasible solutions slightly
        infeasible = fitness(members, end-2) == 1; % feasibility column
        distance(infeasible) = distance(infeasible) * 0.5; % reduce crowding for infeasible
        
        % Assign back
        fitness(members,end) = distance;
    end

end
