function FC = frequencyCharacteristic(mpc, f0, dampingPct)
% FREQUENCYCHARACTERISTIC Local steady-state droop with physical limits.
% Uses the existing 5% droop assumption for online dispatchable generators.
% Pump disconnection is handled separately by performUFLS.
% This curve estimates the settled deviation, not the transient nadir.

%% History of changes/modifications/upgrades
% When              % Who                                      % What
% 15.11.2026        B.Gjorgiev (assisted by Codex, Astra 6.0)

    %% Compute frequency characteristic
    online = mpc.gen(:,8)>0 & mpc.gen(:,26)==1 & mpc.gen(:,2)>=0 & mpc.gen(:,9)>0;
    gen           = mpc.gen(online,:);
    FC.f0         = f0;
    FC.dampingPct = dampingPct;
    FC.damping    = dampingPct/100*max(sum(mpc.bus(:,3)),0);
    FC.droop      = gen(:,9)/(0.05*f0);
    FC.up         = max(gen(:,9)-gen(:,2),0);
    FC.down       = max(gen(:,2)-max(gen(:,10),0),0);
end
