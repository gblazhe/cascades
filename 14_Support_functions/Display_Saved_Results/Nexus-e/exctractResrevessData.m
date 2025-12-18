
%% Reserves before expansion
rvrNoE = cascadesResults{1, 1}.res.cfsResults.rvrUsed;
rvrPosNoE = sum(rvrNoE(:,1));
rvrNegNoE = -sum(rvrNoE(:,2));
rvr1 = [rvrPosNoE rvrNegNoE];

%% Reserves after expansion
rvrWiE = cascadesResults{1, length(cascadesResults)}.res.cfsResults.rvrUsed;
rvrPosWiE = sum(rvrWiE(:,1));
rvrNegWiE = -sum(rvrWiE(:,2));
rvr2 = [rvrPosWiE rvrNegWiE];