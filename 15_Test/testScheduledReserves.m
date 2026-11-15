function tests = testScheduledReserves
% Logical synthetic schedules exercised through complete AC/DC cascades.
% 14.11.2026 B.Gjorgiev (assisted by Codex, Astra 6.0)
    tests = functiontests(localfunctions);
end

function setupOnce(t)
    root = fileparts(fileparts(mfilename('fullpath')));
    oldPath = path; addTeardown(t,@() path(oldPath));
    for folder = {'02_CFS_model_AC_&_DC','08_Data_structures','14_Support_functions','11_Post_processing'}
        addpath(genpath(fullfile(root,folder{1})))
    end
end

function testScheduledUseShortageAndCoverage(t)
    % A 40 MW generator trips; the other generator starts at 40 MW.
    % All schedules fit the surviving unit's 160 MW physical headroom.
    schedules = [50 30;10 50;10 20;0 50];
    expected = [40 0 0;10 30 0;10 20 10;0 40 0]; % secondary, tertiary, DNS
    for ac = [false true]
        for i = 1:size(schedules,1)
            [data,cp] = fixture(ac,schedules(i,:));
            raw = simulate(data,cp,ac,{[],1,1});
            used = reshape(sum(raw.rvrUsed,1),6,[]);
            verifyEqual(t,used([1 3],:),[zeros(2,1),repmat(expected(i,1:2)',1,2)],'AbsTol',1e-6);
            verifyEqual(t,sum(raw.dnsMwBus,1),[0 expected(i,3) expected(i,3)],'AbsTol',1e-6);
            estimate = computeReserve([],raw.rvrUsed,60,raw.reserveDemand);
            verifyEqual(t,estimate.reserveNeeds.ReserveMW([1 3]),[40;40],'AbsTol',1e-6);
            verifyEqual(t,estimate.reserveNeeds.CoveragePct([1 3]),[100;100]);
            % Requirements include the shortage, independently of product use.
            verifyEqual(t,raw.reserveDemand{2}.peakMW([1 3 5]), ...
                [40 sum(expected(i,1:2)) expected(i,3)],'AbsTol',1e-6);
        end
    end
end

function testEmergencyThresholdAndUnscheduledUse(t)
    for ac = [false true]
        [data,cp] = fixture(ac,[5 10]);
        for coefficient = [201 200 199]
            cp.S_area = coefficient;
            raw = simulate(data,cp,ac,{1});
            % 40/201 < 0.2: schedule limits dispatch to 15 MW.
            % At and above 0.2 Hz: physical headroom supplies all 40 MW.
            verifyEqual(t,sum(raw.dnsMwBus(:)),25*(coefficient>200),'AbsTol',1e-6);
            verifyEqual(t,sum(raw.rvrUsed(:,[1 3],1),1),[5 10],'AbsTol',1e-6);
        end
        cp.reservIn = 0; cp.S_area = 1000;
        raw = simulate(data,cp,ac,{1});
        estimate = computeReserve([],raw.rvrUsed,99,raw.reserveDemand);
        verifySize(t,estimate.reserveNeeds,[4 3]);
        verifyEqual(t,estimate.reserveNeeds.ReserveMW,[40;0;40;0],'AbsTol',1e-6);
        verifyEqual(t,sum(raw.dnsMwBus(:)),0,'AbsTol',1e-6);
    end
end

function testPrimaryCombinationLabelsAndUse(t)
    for ac = [false true]
        [data,cp] = fixture(ac,[10 50]);
        data.reserves.Rone_pos = [0;15]; data.reserves.Rone_neg = [0;5];
        cp.combReservs = 1;
        raw = simulate(data,cp,ac,{1});
        estimate = computeReserve([],raw.rvrUsed,99,raw.reserveDemand);
        verifyEqual(t,estimate.reserveNeeds.ReserveMW([1 3]),[40;40],'AbsTol',1e-6);
        verifyEqual(t,estimate.reserveNeeds.Properties.RowNames{1},'Secondary up');
    end
end

function testScheduledDownwardUseAndCoverage(t)
    % Disconnecting the last feeder removes 40 MW of demand. Each surviving
    % 40 MW unit reduces by 20 MW: 5 secondary and 15 tertiary per unit.
    for ac = [false true]
        [data,cp] = fixture(ac,[10 50]);
        data.reserves.Rtwo_neg = [5;5];
        data.reserves.Rthr_neg = [20;20];
        if ac, run = @cfsAC; else, run = @cfsDC; end
        evalc('raw = run(data,cp,{[],3,3},{[],[],[]},cell(2,3),1);');
        used = reshape(sum(raw.rvrUsed,1),6,[]);
        verifyEqual(t,used([2 4],:),[0 10 10;0 30 30],'AbsTol',1e-6);
        verifyEqual(t,used([1 3],:),zeros(2,3),'AbsTol',1e-6);
        estimate = computeReserve([],raw.rvrUsed,60,raw.reserveDemand);
        verifyEqual(t,estimate.reserveNeeds.ReserveMW,[0;40;0;40],'AbsTol',1e-6);
        verifyEqual(t,raw.reserveDemand{2}.peakMW([2 4 6]),[40 40 0],'AbsTol',1e-6);
    end
end

function testAllGenerationLostStillHasARequirement(t)
    for ac = [false true]
        [data,cp] = fixture(ac,[10 20]);
        raw = simulate(data,cp,ac,{[1;2]});
        verifyEqual(t,sum(raw.dnsMwBus(:)),80,'AbsTol',1e-6);
        estimate = computeReserve([],raw.rvrUsed,99,raw.reserveDemand);
        verifyEqual(t,estimate.reserveNeeds.ReserveMW,[80;0;80;0],'AbsTol',1e-6);
        verifyEqual(t,raw.reserveDemand{1}.peakMW([1 3 5]),[80 0 80],'AbsTol',1e-6);
    end
end

function raw = simulate(data,cp,ac,generatorEvents)
    if ac, run = @cfsAC; else, run = @cfsDC; end
    branches = repmat({[]},size(generatorEvents));
    evalc('raw = run(data,cp,branches,generatorEvents,cell(2,numel(generatorEvents)),1);');
end

function [data,cp] = fixture(ac,schedule)
    data.version = '2'; data.baseMVA = 100;
    data.bus = zeros(4,13);
    data.bus(:,1) = [10;20;30;40]; data.bus(:,2) = [3;1;2;1];
    data.bus(:,3) = [0;40;0;40]; data.bus(:,7:8) = 1;
    data.bus(:,10) = 110; data.bus(:,11) = [1;1;2;2];
    data.bus(:,12) = 1.1; data.bus(:,13) = 0.9;
    data.gen = zeros(2,35);
    data.gen(:,1) = [10;30]; data.gen(:,2) = 40;
    data.gen(:,4:5) = repmat([1000 -1000],2,1);
    data.gen(:,6) = 1; data.gen(:,7) = 100;
    data.gen(:,8:9) = repmat([1 200],2,1);
    data.gen(:,26) = 1; data.gen(:,27:28) = 100;
    data.branch = zeros(3,13);
    data.branch(:,1:2) = [10 20;20 30;30 40];
    data.branch(:,4) = 0.02; data.branch(:,6:8) = 1000;
    data.branch(:,11) = 1; data.branch(:,12) = -360; data.branch(:,13) = 360;
    data.gencost = repmat([2 0 0 2 1 0],2,1);
    data = MPTool.ensureBranchColumns(data);
    options = mpoption('verbose',0,'out.all',0,'exp.use_legacy_core',1);
    if ac, data = MPTool.runPF(data,options); else, data = MPTool.runDcPF(data,options); end
    assert(data.success,'Synthetic initial dispatch must solve.')
    data.hourlyDemandBus = data.bus(:,3); data.hourlyDemandBusQ = data.bus(:,4);
    data.powerOutputDI = data.gen(:,2); data.powerOutputND = [];
    data.reserves = struct('Rtwo_pos',[0;schedule(1)],'Rtwo_neg',[0;10], ...
        'Rthr_pos',[0;schedule(2)],'Rthr_neg',[0;10]);
    data.disMethod = 'AC'; data.adjustedRating = data.branch;
    data.UFLStable = [1 1.5 0.9;1.5 2 0.8;2 2.5 0.7];
    cp = struct('legacyMatpower',1,'enforceQLims',0,'reservIn',1,'combReservs',0, ...
        'parall',0,'simHours',1,'rateType',6,'fcMethod',1,'f0',50, ...
        'S_area',1000,'D_coeff',0,'zoneCoeff',0,'ocMethod',1, ...
        'hidFail',0,'hidProb',0,'branTripType',0,'branFailMethod',1);
    cp.oltc.enable = 0;
end
