function obs = reserveObservation(mpc, zones, imbalance)
% RESERVEOBSERVATION captures the control input before UFLS. No dispatch changes.
% Rows of zones correspond to imbalance; zone 0 denotes coordinated control.
% 06.11.2026        B. Gjorgiev          Added observational balancing records (assisted by Codex, Astra 6.0)
    obs.bus = mpc.bus(:,[1 3 11]);
    obs.zones = zones(:);
    obs.imbalance = imbalance(:);
    obs.transfer = zeros(size(imbalance(:)));
end
