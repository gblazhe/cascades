%% compareOperation
% A script which compares the performance of the two operation modes:
% coordinated and individual.

% Results from latest test
if Cascades.cp.zoneRes == 1
    dnsPrim = cascadesResults1.cfsResults.dnsMw;
    tiePrim = cascadesResults1.cfsResults.tieFail;
    adjPrim = cascadesResults1.cfsResults.adjFail;
    cVarPrim = cascadesResults1.cfsResults.cVar;
    linePrim = cascadesResults1.cfsResults.lineTripped;
else
    dnsPrim = cascadesResults1.cfsResults.extra.dnsMw;
    tiePrim = cascadesResults1.cfsResults.extra.tieFail;
    adjPrim = cascadesResults1.cfsResults.extra.adjFail;
    cVarPrim = cascadesResults1.cfsResults.extra.cVar;
    
    if isfield(cascadesResults1.cfsResults.extra,'lineTrippedZ')
        linePrim = cascadesResults1.cfsResults.lineTripped;
    else
        linePrim = cascadesResults1.cfsResults.extra.lineTripped;
    end
end

% Results from previous test
if Cascades.cp.zoneRes == 1
    dnsSec = cascadesResults2.cfsResults.dnsMw;
    tieSec = cascadesResults2.cfsResults.tieFail;
    adjSec = cascadesResults2.cfsResults.adjFail;
    cVarSec = cascadesResults2.cfsResults.cVar;
    lineSec = cascadesResults2.cfsResults.lineTripped;
else
    dnsSec = cascadesResults2.cfsResults.extra.dnsMw;
    tieSec = cascadesResults2.cfsResults.extra.tieFail;
    adjSec = cascadesResults2.cfsResults.extra.adjFail;
    cVarSec = cascadesResults2.cfsResults.extra.cVar;
    
    if isfield(cascadesResults2.cfsResults.extra,'lineTrippedZ')
        lineSec = cascadesResults2.cfsResults.lineTripped;
    else
        lineSec = cascadesResults2.cfsResults.extra.lineTripped;
    end
end

%% Calculating the differences between the operation modes

line = cat(2, linePrim,lineSec, linePrim-lineSec);
dns  = cat(2, dnsPrim, dnsSec, dnsPrim-dnsSec);
adj  = cat(2, adjPrim, adjSec, adjPrim-adjSec);
tie  = cat(2, tiePrim, tieSec, tiePrim-tieSec);
cVar = cat(2, cVarPrim, cVarSec, cVarPrim-cVarSec);

sumTot = cat(2, sum(line(:,3)), sum(dns(:,3)), sum(adj(:,3)), sum(tie(:,3)));

% Define the size of cascades
Single = 1;
Small = 2;
Average = 3;
Large = 5;
Max = max(line(:,1));

CascType = cat(1, Single, Small, Average, Large);

idxSin = line(:,1) == Single;
idxSma = line(:,1) == Small;
idxAve = line(:,1) >= Average;
idxAvePr = line(:,1) < Large;
idxAve = logical(idxAve.*idxAvePr);
idxLar = line(:,1) >= Large;

sumSin = [sum(line(idxSin,1)), sum(line(idxSin,2)), sum(line(idxSin,3)), sum(line(idxSin,3))/sum(line(idxSin,1))*100, length(nonzeros(line(idxSin,3)))/length(nonzeros(line(idxSin,1)))*100, 0;
    sum(adj(idxSin,1)), sum(adj(idxSin,2)), sum(adj(idxSin,3)), sum(adj(idxSin,3))/sum(adj(idxSin,1))*100, length(nonzeros(adj(idxSin,3)))/length(nonzeros(line(idxSin,3)))*100, 0;
    sum(dns(idxSin,1)), sum(dns(idxSin,2)), sum(dns(idxSin,3)), sum(dns(idxSin,3))/sum(dns(idxSin,1))*100, length(nonzeros(dns(idxSin,1))), length(nonzeros(dns(idxSin,2)));
    sum(tie(idxSin,1)), sum(tie(idxSin,2)), sum(tie(idxSin,3)), sum(tie(idxSin,3))/sum(tie(idxSin,1))*100, length(nonzeros(tie(idxSin,3)))/length(nonzeros(line(idxSin,3)))*100, 0;
    mean(dns(idxSin,1)), mean(dns(idxSin,2)),median(dns(idxSin,1)), median(dns(idxSin,2)), percentileCalc(dns(idxSin,1),95), percentileCalc(dns(idxSin,2),95)];

sumSma = [sum(line(idxSma,1)), sum(line(idxSma,2)), sum(line(idxSma,3)), sum(line(idxSma,3))/sum(line(idxSma,1))*100, length(nonzeros(line(idxSma,3)))/length(nonzeros(line(idxSma,1)))*100, 0;
    sum(adj(idxSma,1)), sum(adj(idxSma,2)), sum(adj(idxSma,3)), sum(adj(idxSma,3))/sum(adj(idxSma,1))*100, length(nonzeros(adj(idxSma,3)))/length(nonzeros(line(idxSma,3)))*100, 0;
    sum(dns(idxSma,1)), sum(dns(idxSma,2)), sum(dns(idxSma,3)), sum(dns(idxSma,3))/sum(dns(idxSma,1))*100, length(nonzeros(dns(idxSma,1))), length(nonzeros(dns(idxSma,2)));
    sum(tie(idxSma,1)), sum(tie(idxSma,2)), sum(tie(idxSma,3)), sum(tie(idxSma,3))/sum(tie(idxSma,1))*100, length(nonzeros(tie(idxSma,3)))/length(nonzeros(line(idxSma,3)))*100, 0;
    mean(dns(idxSma,1)), mean(dns(idxSma,2)),median(dns(idxSma,1)), median(dns(idxSma,2)), percentileCalc(dns(idxSma,1),95), percentileCalc(dns(idxSma,2),95)];

sumAve = [sum(line(idxAve,1)), sum(line(idxAve,2)), sum(line(idxAve,3)), sum(line(idxAve,3))/sum(line(idxAve,1))*100, length(nonzeros(line(idxAve,3)))/length(nonzeros(line(idxAve,1)))*100, 0;
    sum(adj(idxAve,1)), sum(adj(idxAve,2)), sum(adj(idxAve,3)), sum(adj(idxAve,3))/sum(adj(idxAve,1))*100, length(nonzeros(adj(idxAve,3)))/length(nonzeros(line(idxAve,3)))*100, 0;
    sum(dns(idxAve,1)), sum(dns(idxAve,2)), sum(dns(idxAve,3)), sum(dns(idxAve,3))/sum(dns(idxAve,1))*100, length(nonzeros(dns(idxAve,1))), length(nonzeros(dns(idxAve,2)));
    sum(tie(idxAve,1)), sum(tie(idxAve,2)), sum(tie(idxAve,3)), sum(tie(idxAve,3))/sum(tie(idxAve,1))*100, length(nonzeros(tie(idxAve,3)))/length(nonzeros(line(idxAve,3)))*100, 0;
    mean(dns(idxAve,1)), mean(dns(idxAve,2)),median(dns(idxAve,1)), median(dns(idxAve,2)), percentileCalc(dns(idxAve,1),95), percentileCalc(dns(idxAve,2),95)];

sumLar = [sum(line(idxLar,1)), sum(line(idxLar,2)), sum(line(idxLar,3)), sum(line(idxLar,3))/sum(line(idxLar,1))*100, length(nonzeros(line(idxLar,3)))/length(nonzeros(line(idxLar,1)))*100, 0;
    sum(adj(idxLar,1)), sum(adj(idxLar,2)), sum(adj(idxLar,3)), sum(adj(idxLar,3))/sum(adj(idxLar,1))*100, length(nonzeros(adj(idxLar,3)))/length(nonzeros(line(idxLar,3)))*100, 0;
    sum(dns(idxLar,1)), sum(dns(idxLar,2)), sum(dns(idxLar,3)), sum(dns(idxLar,3))/sum(dns(idxLar,1))*100, length(nonzeros(dns(idxLar,1))), length(nonzeros(dns(idxLar,2)));
    sum(tie(idxLar,1)), sum(tie(idxLar,2)), sum(tie(idxLar,3)), sum(tie(idxLar,3))/sum(tie(idxLar,1))*100, length(nonzeros(tie(idxLar,3)))/length(nonzeros(line(idxLar,3)))*100, 0;
    mean(dns(idxLar,1)), mean(dns(idxLar,2)),median(dns(idxLar,1)), median(dns(idxLar,2)), percentileCalc(dns(idxLar,1),95), percentileCalc(dns(idxLar,2),95)];

% Statistical operations
statSin = [mean(line(idxSin,1)), mean(line(idxSin,2)), median(line(idxSin,1)), median(line(idxSin,2)), percentileCalc(line(idxSin,1),95), percentileCalc(line(idxSin,2),95);
    mean(adj(idxSin,1)), mean(adj(idxSin,2)), median(adj(idxSin,1)), median(adj(idxSin,2)), percentileCalc(adj(idxSin,1),95), percentileCalc(adj(idxSin,2),95);
    mean(tie(idxSin,1)), mean(tie(idxSin,2)), median(tie(idxSin,1)), median(tie(idxSin,2)), percentileCalc(tie(idxSin,1),95), percentileCalc(tie(idxSin,2),95);
    length(nonzeros(line(idxSin,1))), length(nonzeros(line(idxSin,2))),length(nonzeros(adj(idxSin,1))), length(nonzeros(adj(idxSin,2))),length(nonzeros(tie(idxSin,1))), length(nonzeros(tie(idxSin,2)))];

statSma = [mean(line(idxSma,1)), mean(line(idxSma,2)), median(line(idxSma,1)), median(line(idxSma,2)), percentileCalc(line(idxSma,1),95), percentileCalc(line(idxSma,2),95);
    mean(adj(idxSma,1)), mean(adj(idxSma,2)), median(adj(idxSma,1)), median(adj(idxSma,2)), percentileCalc(adj(idxSma,1),95), percentileCalc(adj(idxSma,2),95);
    mean(tie(idxSma,1)), mean(tie(idxSma,2)), median(tie(idxSma,1)), median(tie(idxSma,2)), percentileCalc(tie(idxSma,1),95), percentileCalc(tie(idxSma,2),95);
    length(nonzeros(line(idxSma,1))), length(nonzeros(line(idxSma,2))),length(nonzeros(adj(idxSma,1))), length(nonzeros(adj(idxSma,2))),length(nonzeros(tie(idxSma,1))), length(nonzeros(tie(idxSma,2)))];


statAve = [mean(line(idxAve,1)), mean(line(idxAve,2)), median(line(idxAve,1)), median(line(idxAve,2)), percentileCalc(line(idxAve,1),95), percentileCalc(line(idxAve,2),95);
    mean(adj(idxAve,1)), mean(adj(idxAve,2)), median(adj(idxAve,1)), median(adj(idxAve,2)), percentileCalc(adj(idxAve,1),95), percentileCalc(adj(idxAve,2),95);
    mean(tie(idxAve,1)), mean(tie(idxAve,2)), median(tie(idxAve,1)), median(tie(idxAve,2)), percentileCalc(tie(idxAve,1),95), percentileCalc(tie(idxAve,2),95);
    length(nonzeros(line(idxAve,1))), length(nonzeros(line(idxAve,2))),length(nonzeros(adj(idxAve,1))), length(nonzeros(adj(idxAve,2))),length(nonzeros(tie(idxAve,1))), length(nonzeros(tie(idxAve,2)))];

statLar = [mean(line(idxLar,1)), mean(line(idxLar,2)), median(line(idxLar,1)), median(line(idxLar,2)), percentileCalc(line(idxLar,1),95), percentileCalc(line(idxLar,2),95);
    mean(adj(idxLar,1)), mean(adj(idxLar,2)), median(adj(idxLar,1)), median(adj(idxLar,2)), percentileCalc(adj(idxLar,1),95), percentileCalc(adj(idxLar,2),95);
    mean(tie(idxLar,1)), mean(tie(idxLar,2)), median(tie(idxLar,1)), median(tie(idxLar,2)), percentileCalc(tie(idxLar,1),95), percentileCalc(tie(idxLar,2),95);
    length(nonzeros(line(idxLar,1))), length(nonzeros(line(idxLar,2))),length(nonzeros(adj(idxLar,1))), length(nonzeros(adj(idxLar,2))),length(nonzeros(tie(idxLar,1))), length(nonzeros(tie(idxLar,2)))];

% Processing
results.LineTrips.Cascades = cat(2, CascType, cat(1, sumSin(1,:), sumSma(1,:), sumAve(1,:), sumLar(1,:)));
results.LineTrips.Probability = cat(2, CascType, cat(1, statSin(1,:), statSma(1,:), statAve(1,:), statLar(1,:)));
results.LineTrips.Total= cat(2, sum(line(:,1)), sum(line(:,2)), sum(line(:,3)), sum(line(:,3))/sum(line(:,1))*100, length(nonzeros(line(:,3)))/length(nonzeros(line(:,1)))*100);

results.AdjTrips.Cascades = cat(2, CascType, cat(1, sumSin(2,:), sumSma(2,:), sumAve(2,:), sumLar(2,:)));
results.AdjTrips.Probability = cat(2, CascType, cat(1, statSin(2,:), statSma(2,:), statAve(2,:), statLar(2,:)));
results.AdjTrips.Total = cat(2, sum(adj(:,1)), sum(adj(:,2)), sum(adj(:,3)), sum(adj(:,3))/sum(adj(:,1))*100, sum(adj(:,3))/sum(line(:,3))*100, length(nonzeros(adj(:,3)))/length(nonzeros(line(:,3)))*100);

results.DNS.Cascades = cat(2, CascType, cat(1, sumSin(3,:), sumSma(3,:), sumAve(3,:), sumLar(3,:)));
results.DNS.Probability = cat(2, CascType, cat(1, sumSin(5,:), sumSma(5,:), sumAve(5,:), sumLar(5,:)));
results.DNS.Total = cat(2, sum(dns(:,1)), sum(dns(:,2)), sum(dns(:,3)), sum(dns(:,3))/sum(dns(:,1))*100, length(nonzeros(dns(:,3)))/length(nonzeros(dns(:,1)))*100);

results.TieTrips.Cascades = cat(2, CascType, cat(1, sumSin(4,:), sumSma(4,:), sumAve(4,:), sumLar(4,:)));
results.TieTrips.Probability = cat(2, CascType, cat(1, statSin(3,:), statSma(3,:), statAve(3,:), statLar(3,:)));
results.TieTrips.Total = cat(2, sum(tie(:,1)), sum(tie(:,2)), sum(tie(:,3)), sum(tie(:,3))/sum(tie(:,1))*100, sum(tie(:,3))/sum(line(:,3))*100, length(nonzeros(tie(:,3)))/length(nonzeros(line(:,3)))*100);

results.Nonzeros.Line = cat(2, CascType, cat(1, statSin(4,1:2), statSma(4,1:2), statAve(4,1:2), statLar(4,1:2)));
results.Nonzeros.Adj = cat(2, CascType, cat(1, statSin(4,3:4), statSma(4,3:4), statAve(4,3:4), statLar(4,3:4)));
results.Nonzeros.Tie = cat(2, CascType, cat(1, statSin(4,5:6), statSma(4,5:6), statAve(4,5:6), statLar(4,5:6)));
results.Nonzeros.DNS = cat(2, CascType, cat(1, sumSin(3,5:6), sumSma(3,5:6), sumAve(3,5:6), sumLar(3,5:6)));

figure
plot(sort(nonzeros(dns(idxSin,1))), 'b')
hold on
plot(sort(nonzeros(dns(idxSin,2))), 'r')

figure
plot(sort(nonzeros(dns(idxAve,1))), 'b')
hold on
plot(sort(nonzeros(dns(idxAve,2))), 'r')

figure
plot(dns(idxLar,1), 'b')
hold on
plot(dns(idxLar,2), 'r')
