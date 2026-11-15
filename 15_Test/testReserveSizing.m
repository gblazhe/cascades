function tests = testReserveSizing
% Analytical requirements, empirical coverage and full tertiary replacement.
% 14.11.2026 B.Gjorgiev (assisted by Codex, Astra 6.0)
    tests = functiontests(localfunctions);
end

function setupOnce(t)
    root = fileparts(fileparts(mfilename('fullpath')));
    oldPath = path; addTeardown(t,@() path(oldPath));
    addpath(fullfile(root,'11_Post_processing','Risk_vulnerability_resilience'));
end

function testFourRequirementRows(t)
    used = zeros(2,6,5);
    events = observations([0 10 20 40 30]',[0 0 5 10 20]');
    result = computeReserve([],used,60,events);
    verifyEqual(t,result.reserveNeeds.Properties.RowNames, ...
        {'Secondary up';'Secondary down';'Tertiary up';'Tertiary down'});
    verifyEqual(t,result.reserveNeeds.Properties.VariableNames, ...
        {'ReserveMW','CoveredCases','CoveragePct'});
    verifyEqual(t,result.reserveNeeds.ReserveMW,[20;5;20;5]);
    verifyEqual(t,result.reserveNeeds.CoveredCases,[3;3;3;3]);
    verifyEqual(t,result.reserveNeeds.CoveragePct,[60;60;60;60]);
    verifyFalse(t,any(isfield(result,{'balancingDemand','reserveRiskTot','jointCoveragePct'})));
    verifyEqual(t,result.sampleCount,5);
    verifyEqual(t,result.coveragePct,60);
    verifyEqual(t,result.reserveUsedAll,used);
    verifyTrue(t,result.available);
end

function testObservedThresholdMeetsRequestedCoverage(t)
    result = computeReserve([],zeros(1,6,4),60,observations((1:4)',zeros(4,1)));
    verifyEqual(t,result.reserveNeeds.ReserveMW(1),3);
    verifyEqual(t,result.reserveNeeds.CoveragePct(1),75);
    counts = [100 1000 1500 10000 18000];
    expectedRanks = [100 999 1499 9990 17982];
    for i = 1:numel(counts)
        n = counts(i);
        result = computeReserve([],zeros(1,6,n),99.9,observations((1:n)',zeros(n,1)));
        verifyEqual(t,result.reserveNeeds.ReserveMW([1 3]),repmat(expectedRanks(i),2,1));
        verifyEqual(t,result.reserveNeeds.CoveredCases(1),expectedRanks(i));
        verifyGreaterThanOrEqual(t,result.reserveNeeds.CoveragePct(1),99.9);
    end
end

function testUnmetNeedAndUnusedTertiary(t)
    % A persistent 100 MW loss receives only 60 MW secondary and no tertiary.
    events = observations(100,0);
    events{1}.peakMW = [100 0 60 0 40 0];
    events{1}.records = [1 10 0 100 0 100 0 60 0 40 0];
    used = [60 0 0 0 0 0];
    result = computeReserve([],used,99,events);
    verifyEqual(t,result.reserveNeeds.ReserveMW,[100;0;100;0]);
    used([1 3]) = [20 40];
    other = computeReserve([],used,99,events);
    verifyEqual(t,result.reserveNeeds,other.reserveNeeds);
    % Repeated stages of an already covered imbalance are not added.
    events{1}.records(2,:) = [2 10 0 0 0 100 0 60 0 40 0];
    repeated = computeReserve([],used,99,events);
    verifyEqual(t,repeated.reserveNeeds,result.reserveNeeds);
end

function testMissingOrInvalidObservationsAreQuiet(t)
    used = ones(1,6,2);
    valid = observations([10;20],[5;0]);
    invalid = valid; invalid{2}.peakMW(1) = NaN;
    disabled = valid; disabled{2}.available = false;
    for events = {{},valid(1),invalid,disabled}
        verifyWarningFree(t,@() computeReserve([],used,99,events{1}));
        result = computeReserve([],used,99,events{1});
        verifyFalse(t,result.available);
        verifyTrue(t,all(isnan(result.reserveNeeds{:,:}),'all'));
        verifyEqual(t,result.reserveUsedAll,used);
    end
    legacy = computeReserve([],used);
    verifyFalse(t,legacy.available); % Usage alone cannot recover unmet need.
end

function testZerosTiesAndSingleCase(t)
    events = observations([0;0;0;10;10],zeros(5,1));
    result = computeReserve([],zeros(1,6,5),60,events);
    verifyEqual(t,result.reserveNeeds.ReserveMW([1 3]),[0;0]);
    verifyEqual(t,result.reserveNeeds.CoveragePct([1 3]),[60;60]);
    for level = [61 100]
        result = computeReserve([],zeros(1,6,5),level,events);
        verifyEqual(t,result.reserveNeeds.ReserveMW([1 3]),[10;10]);
        verifyEqual(t,result.reserveNeeds.CoveragePct([1 3]),[100;100]);
    end
    result = computeReserve([],zeros(1,6),99.9,observations(40,60));
    verifyEqual(t,result.reserveNeeds.ReserveMW,[40;60;40;60]);
    verifyEqual(t,result.reserveNeeds.CoveragePct,100*ones(4,1));
end

function testCoverageIsPerDirection(t)
    up = zeros(1000,1); down = up; up(1) = 100; down(2) = 80;
    result = computeReserve([],zeros(1,6,1000),99.9,observations(up,down));
    verifyEqual(t,result.reserveNeeds.ReserveMW,zeros(4,1));
    verifyEqual(t,result.reserveNeeds.CoveredCases,999*ones(4,1));
    verifyEqual(t,result.reserveNeeds.CoveragePct,99.9*ones(4,1),'AbsTol',1e-12);
end

function testSavedArrayMatchesHourCellsAndPreservesRankings(t)
    data.genDI = [101;202];
    first = [1 2 3 4 0 0;10 20 30 40 0 0];
    events = observations([50;100;150],[70;140;210]);
    original = computeReserve(data,{first,cat(3,2*first,3*first)},50,events);
    saved = computeReserve(data,original.reserveUsedAll,50,events);
    verifyEqual(t,saved,original);
    verifyEqual(t,saved.reserveUsedGenTot,[data.genDI,6*first]);
    verifyEqual(t,saved.reserveRanking.positiveTotal,[202 240;101 24]);
    verifyEqual(t,saved.reserveNeeds.ReserveMW,[100;140;100;140]);
end

function testInvalidCoverageAndShape(t)
    for level = {[],0,-1,101,NaN,Inf,[95 99],'99'}
        verifyError(t,@() computeReserve([],zeros(1,6),level{1}), ...
            'Cascades:InvalidReserveCoverage');
    end
    for samples = {[],zeros(2,5),zeros(1,6,0),zeros(1,6,2,2)}
        verifyError(t,@() computeReserve([],samples{1}), ...
            'Cascades:InvalidReserveSamples');
    end
end

function testInvalidUsagePreservesIndependentRequirements(t)
    data.genDI = [101;202];
    events = observations([0;100;20],[0;0;5]);
    for value = [NaN Inf -Inf -1 1i]
        used = ones(2,6,3); used(1,1,2) = value;
        verifyWarningFree(t,@() computeReserve(data,used,99,events));
        result = computeReserve(data,used,99,events);
        verifyTrue(t,result.available);
        verifyEqual(t,result.reserveNeeds.ReserveMW,[100;5;100;5]);
        verifyTrue(t,isequaln(result.reserveUsedAll,used));
        verifyEmpty(t,result.reserveRanking);
        verifyEmpty(t,result.reserveUsedGenTot);
    end
end

function events = observations(up,down)
    events = cell(1,numel(up));
    for k = 1:numel(up)
        events{k} = struct('available',true,'peakMW',[up(k) down(k) 0 0 up(k) down(k)], ...
            'records',zeros(0,11));
    end
end
