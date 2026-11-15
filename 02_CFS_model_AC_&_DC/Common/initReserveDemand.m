function state = initReserveDemand(mpc)
% INITRESERVEDEMAND initializes compact, observational event accounting.
% response and shed retain earlier control actions by bus through island splits.
% current/peak columns: required, delivered and unmet MW, each [up down].
% uncontrolled stores disconnected/voltage-related load outside this estimate.
% 06.11.2026        B. Gjorgiev          Added observational balancing records (assisted by Codex, Astra 6.0)
    state.busID = mpc.bus(:,1);
    state.response = zeros(size(state.busID));
    state.shed = zeros(size(state.busID));
    state.current = zeros(numel(state.busID),6);
    state.peak = zeros(1,6);
    state.records = zeros(0,11);
    state.uncontrolled = zeros(size(state.busID));
end
