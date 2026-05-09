
%% Reserves before expansion
rvrNoE = cascadesResults{1, 1}.res.cfsResults.reserveResults.reserveUsedGenTot;
rvrPosNoE = sum(rvrNoE(:,2));
rvrNegNoE = -sum(rvrNoE(:,3));
rvr1 = [rvrPosNoE rvrNegNoE];

%% Reserves after expansion
rvrWiE = cascadesResults{1, length(cascadesResults)}.res.cfsResults.reserveResults.reserveUsedGenTot;
rvrPosWiE = sum(rvrWiE(:,2));
rvrNegWiE = -sum(rvrWiE(:,3));
rvr2 = [rvrPosWiE rvrNegWiE];