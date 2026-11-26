function drop = frequencyDeviation(imbalance, FC)
% FREQUENCYDEVIATION Positive for a deficit, negative for a surplus (Hz).
% Scalar FC represents the supplied external-area characteristic. A local
% curve solves |imbalance| = D*|df| + sum(min(K_i*|df|, capability_i)).
% Breakpoints give an exact piecewise-linear solution without iteration.

%% History of changes/modifications/upgrades
% 15.11.2026 B.Gjorgiev (assisted by Codex, Astra 6.0)

    %% Check imbalance
    if imbalance == 0, drop = 0; return, end
    if isnumeric(FC), drop = imbalance/FC; return, end
    if imbalance > 0, capacity = FC.up; else, capacity = FC.down; end
    [limits,order] = sort(capacity./FC.droop);
    slope = FC.damping+sum(FC.droop);
    remaining = abs(imbalance);
    previous = 0;
    for i = 1:numel(limits)
        delivered = slope*(limits(i)-previous);
        if remaining <= delivered
            drop = sign(imbalance)*(previous+remaining/slope);
            return
        end
        remaining = remaining-delivered;
        previous = limits(i);
        slope = slope-FC.droop(order(i));
    end
    if FC.damping > 0
        drop = sign(imbalance)*(previous+remaining/FC.damping);
    else
        drop = sign(imbalance)*Inf; % No equilibrium within available response.
    end
end
