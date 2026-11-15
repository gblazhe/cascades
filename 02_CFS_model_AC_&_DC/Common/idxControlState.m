function [ACTIVE, PEAK] = idxControlState
% Per-generator cascade state, carried with the standard gen matrix.
% ACTIVE: signed secondary, tertiary and unprocured response (MW).
% PEAK: largest active secondary up/down and tertiary up/down (MW).
% 15.11.2026 B.Gjorgiev (assisted by Codex, Astra 6.0)
    ACTIVE = 36:38;
    PEAK = 39:42;
end
