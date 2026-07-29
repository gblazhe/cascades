function [ disDiff ] = dEstimation( dnsNo, dnsMw, lineTripped, cp, Ref )
% DESTIMATION recalculates distribution differences for saved EP results.
% The regular difference function is used so current and saved results
% follow the same configured metric and sign convention.

% Inputs:
% dnsNo             normalized DNS outcomes
% dnsMw             DNS outcomes in MW
% lineTripped       line-outage counts
% cp                saved control parameters
% Ref               reference distributions

% Outputs:
% disDiff           DNS and line-outage distribution differences

%% History of changes/modifications/upgrades
% When              % Who               % What
% 00.00.2017        B.Gjorgiev          Created
% 28.07.2026        B.Gjorgiev          Reused the current metric implementation

    cp.Ref = Ref;
    disDiff = diffEstimation(dnsNo,dnsMw,lineTripped,cp);
end
