function tests = testControlState
% Sequential actions, bounded droop and state propagation through AC/DC.
% Expected values follow MW conservation and clipped linear droop equations.
% 15.11.2026 B.Gjorgiev (assisted by Codex, Astra 6.0)
    tests = functiontests(localfunctions);
end

function setupOnce(t)
    root = fileparts(fileparts(mfilename('fullpath')));
    oldPath = path;
    scratch = tempname; mkdir(scratch);
    addTeardown(t,@() restore(oldPath,scratch));
    for folder = {'02_CFS_model_AC_&_DC','08_Data_structures','14_Support_functions'}
        addpath(genpath(fullfile(root,folder{1})))
    end
    t.TestData.source = fileread(fullfile(root,'02_CFS_model_AC_&_DC','Common','frequencyControl.m'));
    t.TestData.scratch = scratch;
    addpath(scratch,'-begin');
end

function testActivationWithdrawalAndReactivation(t)
    for option = 1:3
        select(t,option);
        for ac = [false true]
            for method = 1:3
                m = fixture([50;50]);
                m.gen(:,29:32) = repmat([10 10 10 10],2,1); m = sync(m);
                [~,zones,buses] = identifyZones(m,method,0.1,2-ac,2,3,14,16,11,11,1);
                for demand = [70 50 70]
                    m.bus(2,3) = demand;
                    [m,dns] = wrapped(m,ac,method,500,zones,buses,1);
                    verifyEqual(t,sum(m.gen(:,2)),demand+50,'AbsTol',1e-7);
                    verifyEqual(t,dns,0,'AbsTol',1e-7);
                    verifyEqual(t,m.gen(:,29:32)+ ...
                        [max(m.gen(:,36),0) max(-m.gen(:,36),0) ...
                         max(m.gen(:,37),0) max(-m.gen(:,37),0)], ...
                        repmat([10 10 10 10],2,1),'AbsTol',1e-7);
                end
                % Repeated activation is capacity reuse, not twice the MW.
                verifyLessThanOrEqual(t,m.gen(:,39:42),10+zeros(2,4));
            end
        end
    end
end

function testPartialReversalAndNoInventedProcurement(t)
    for option = 1:3
        select(t,option);
        m = fixture(50); m.gen(:,29:32) = [5 7 10 11]; m = sync(m);
        m.bus(2,3) = 80; m = direct(m,1,100); % +5 S, +10 T, +15 emergency
        verifyEqual(t,m.genDI(:,36:38),[5 10 15],'AbsTol',1e-7);
        m.bus(2,3) = 70; m = direct(m,1,1000);
        verifyEqual(t,m.genDI(:,29:32),[0 7 0 11],'AbsTol',1e-7);
        m.bus(2,3) = 55; m = direct(m,1,1000);
        verifyEqual(t,m.genDI(:,29:32),[0 7 10 11],'AbsTol',1e-7);
        m.bus(2,3) = 45; m = direct(m,1,1000);
        verifyEqual(t,m.genDI(:,29:32),[5 2 10 11],'AbsTol',1e-7);
        m.bus(2,3) = 50; m = direct(m,1,1000);
        verifyEqual(t,m.genDI(:,29:32),[5 7 10 11],'AbsTol',1e-7);
        verifyEqual(t,m.genDI(:,36:38),zeros(1,3),'AbsTol',1e-7);
        verifyEqual(t,m.genDI(:,39:42),[5 5 10 0],'AbsTol',1e-7);
    end
end

function testStoppedUnitsStayOffline(t)
    for option = 1:3
        select(t,option);
        for ac = [false true]
            m = fixture([60;60]); m.bus(:,11) = 1;
            m.gen(:,10) = 50; m = sync(m);
            m.bus([2 4],3) = [45;45];
            m = wrapped(m,ac,1,500,[],struct(),0);
            if option<3
                verifyEqual(t,m.gen(:,[2 8]),[0 0;90 1],'AbsTol',1e-7);
                verifyEqual(t,m.bus(m.bus(:,2)==3,1),3);
                % The stopped reference generator must stay offline through
                % the next power flow, with either MATPOWER implementation.
                for legacy = [false true]
                    opt = mpoption('verbose',0,'out.all',0,'exp.use_legacy_core',legacy);
                    if ac, solved = MPTool.runPF(m,opt); else, solved = MPTool.runDcPF(m,opt); end
                    verifyTrue(t,logical(solved.success));
                    verifyEqual(t,solved.gen(:,[2 8]),[0 0;90 1],'AbsTol',1e-7);
                    injection = accumarray(solved.gen(:,1),solved.gen(:,2),[4 1]) - solved.bus(:,3);
                    flow = accumarray(solved.branch(:,1),solved.branch(:,14),[4 1]) ...
                         + accumarray(solved.branch(:,2),solved.branch(:,16),[4 1]);
                    verifyEqual(t,injection,flow,'AbsTol',1e-6);
                end
            end
            m.bus([2 4],3) = [50;50];
            [m,dns] = wrapped(m,ac,1,500,[],struct(),0);
            if option<3, expected = [0;100]; else, expected = [50;50]; end
            verifyEqual(t,m.gen(:,2),expected,'AbsTol',1e-7);
            verifyEqual(t,dns,0,'AbsTol',1e-7);
            if option<3
                m.bus([2 4],3) = [55;55];
                [m,dns] = wrapped(m,ac,1,500,[],struct(),0);
                verifyEqual(t,m.gen(:,[2 8]),[0 0;100 1],'AbsTol',1e-7);
                verifyEqual(t,dns,10,'AbsTol',1e-7);
            end
        end
    end
end

function testIslandExtractionPreservesActivation(t)
    select(t,1);
    m = fixture([50;50]); m.gen(:,29) = 20; m = sync(m);
    m.bus([2 4],3) = [60;60]; m = direct(m,1,1000);
    m.gen = m.genDI; m.branch(end,11) = 0;
    islands = extractIslands(m);
    verifyEqual(t,numel(islands),2);
    for i = 1:2
        island = islands{i}; island.bus(:,11) = 1;
        island.bus(2,3) = 50;
        island = direct(island,1,1000);
        verifyEqual(t,island.genDI(:,29),20,'AbsTol',1e-7);
        verifyEqual(t,island.genDI(:,36),0,'AbsTol',1e-7);
        verifyEqual(t,island.genDI(:,39),10,'AbsTol',1e-7);
    end
end

function testCorrectiveOPFUsesWithdrawableResponse(t)
    select(t,1);
    for ac = [false true]
        m = fixture([50;50]); m.bus(:,11) = 1;
        m.gen(:,30) = 20; m = sync(m);
        m.bus([2 4],3) = [30;30]; m = direct(m,1,1000); m.gen = m.genDI;
        m.bus([2 4],3) = [40;40];
        [out,dns,~,ok] = corrective(m,ac,20,1000,1);
        verifyEqual(t,ok,1); verifyEqual(t,dns,0,'AbsTol',1e-5);
        verifyEqual(t,sum(out.gen(:,2)),80,'AbsTol',1e-5);
        verifyEqual(t,sum(out.gen(:,30)),20,'AbsTol',1e-5);
        verifyEqual(t,out.gen(:,29),zeros(2,1),'AbsTol',1e-7);
    end
end

function testCorrectiveOPFDoesNotRestartStoppedUnit(t)
    select(t,2);
    for ac = [false true]
        m = fixture([60;60]); m.bus(:,11) = 1; m.gen(:,10) = 50; m = sync(m);
        m.bus([2 4],3) = [45;45]; m = direct(m,0,1000); m.gen = m.genDI;
        m.bus(1,2) = 1; m.bus(3,2) = 3;
        m.bus([2 4],3) = [49;49];
        [out,dns,~,ok] = corrective(m,ac,8,1000,0);
        verifyEqual(t,ok,1); verifyEqual(t,dns,0,'AbsTol',1e-5);
        verifyEqual(t,out.gen(:,[2 8]),[0 0;98 1],'AbsTol',1e-5);
    end
end

function testBoundedFrequencyAnalyticalValues(t)
    m = fixture([100;50]); m.bus([2 4],3) = [80;85];
    curve = frequencyCharacteristic(m,50,2);
    verifyEqual(t,frequencyDeviation(15,curve),15/(40+3.3),'AbsTol',1e-12);
    verifyEqual(t,frequencyDeviation(15,83.3),15/83.3,'AbsTol',1e-12);
    % At minimum, the first unit cannot contribute downward response.
    m.gen(:,10) = [100;0]; curve = frequencyCharacteristic(m,50,2);
    verifyEqual(t,frequencyDeviation(-15,curve),-15/43.3,'AbsTol',1e-12);
    % Exceed both headroom limits: only load damping remains incremental.
    verifyEqual(t,frequencyDeviation(60,curve),(60-50)/3.3,'AbsTol',1e-12);
    curve = frequencyCharacteristic(m,50,0);
    verifyEqual(t,frequencyDeviation(60,curve),Inf);
    verifyEqual(t,frequencyDeviation(0,curve),0);
end

function testBoundedFrequencyExcludesOfflineUnits(t)
    m = fixture([0;50]); m.gen(1,8) = 0;
    curve = frequencyCharacteristic(m,50,2);
    verifyEqual(t,curve.droop,40);
    verifyEqual(t,frequencyDeviation(10,curve),10/41,'AbsTol',1e-12);
end

function testBoundedFrequencySelectsEmergencyPolicy(t)
    for option = 1:3
        select(t,option);
        m = fixture([100;50]); m.bus(:,11) = 1;
        m.bus([2 4],3) = [80;85]; m.gen(:,29) = [0;5]; m = sync(m);
        curve = frequencyCharacteristic(m,50,2);
        [out,dns] = direct(m,1,curve);
        verifyEqual(t,[sum(out.genDI(:,2)) dns],[165 0],'AbsTol',1e-7);
        % Explicit external support retains its supplied MW/Hz characteristic.
        [out,dns] = direct(m,1,83.3);
        verifyEqual(t,[sum(out.genDI(:,2)) dns],[155 10],'AbsTol',1e-7);
    end
end

function testBoundedFrequencyFeedsUFLSInBothModels(t)
    for option = 1:3
        select(t,option);
        for ac = [false true]
            m = fixture([100;50]); m.bus(:,11) = 1;
            m.bus([2 4],3) = [100;100];
            % 50/(40+4)=1.136 Hz: first UFLS band sheds 10% = 20 MW.
            curve = frequencyCharacteristic(m,50,2);
            [out,~,~,black] = wrapped(m,ac,1,curve,[],struct(),0);
            verifyEqual(t,sum(out.bus(:,3)),180,'AbsTol',1e-7);
            verifyEqual(t,sum(out.gen(:,2)),180,'AbsTol',1e-7);
            verifyFalse(t,logical(black));
            % Unbounded supplied-area coefficient: 50/84 < 1 Hz, no UFLS.
            out = wrapped(m,ac,1,84,[],struct(),0);
            verifyEqual(t,sum(out.bus(:,3)),200,'AbsTol',1e-7);
        end
    end
end

function testSaturatedLocalDeficitUsesUFLSBeforeBlackout(t)
    for option = 1:3
        select(t,option);
        for ac = [false true]
            for damping = [0 1e-4 2]
                m = fixture(50); m.gen(:,9) = 50; m = sync(m); m.bus(2,3) = 60;
                curve = frequencyCharacteristic(m,50,damping);
                % No upward headroom. 10% shedding leaves 54>50 MW;
                % the next cumulative step leaves 48 MW, which is feasible.
                [out,~,~,black] = wrapped(m,ac,1,curve,[],struct(),0);
                verifyEqual(t,sum(out.bus(:,3)),48,'AbsTol',1e-7);
                verifyEqual(t,sum(out.gen(:,2)),48,'AbsTol',1e-7);
                verifyFalse(t,logical(black));
                % Insufficient supply even after all configured UFLS steps.
                m.gen(:,[2 8]) = 0; m = sync(m);
                curve = frequencyCharacteristic(m,50,damping);
                [out,~,~,black] = wrapped(m,ac,1,curve,[],struct(),0);
                verifyEqual(t,sum(out.bus(:,3)),0);
                verifyTrue(t,logical(black));
            end
        end
    end
end

function testSaturatedLocalSurplusUsesReduction(t)
    for option = 1:3
        select(t,option);
        for ac = [false true]
            for damping = [0 1e-4 2]
                m = fixture([60;60]); m.bus(:,11) = 1;
                m.gen(:,10) = 50; m = sync(m); m.bus([2 4],3) = [45;45];
                curve = frequencyCharacteristic(m,50,damping);
                [m,~,~,black] = wrapped(m,ac,1,curve,[],struct(),0);
                if option<3, expected = [0;90]; else, expected = [45;45]; end
                verifyEqual(t,m.gen(:,2),expected,'AbsTol',1e-7);
                verifyFalse(t,logical(black));
                m.bus([2 4],3) = [50;50];
                curve = frequencyCharacteristic(m,50,damping);
                [m,~,~,black] = wrapped(m,ac,1,curve,[],struct(),0);
                if option<3, expected = [0;100]; else, expected = [50;50]; end
                verifyEqual(t,m.gen(:,2),expected,'AbsTol',1e-7);
                verifyFalse(t,logical(black));
            end
        end
    end
end

function testUFLSFollowsSynchronousConnectivity(t)
    for option = 1:3
        select(t,option);
        for ac = [false true]
            for method = [2 3]
              for dc = [false true]
                m = fixture([50;50]);
                m = MPTool.ensureBranchColumns(m);
                m.branch(end,MPTool.brch.TYPE) = dc;
                [~,zones,buses] = identifyZones(m,method,.1,2-ac,2,3,14,16,11,11,1);
                m.gen(1,[2 8]) = 0; m.gen(2,9) = 50; m = sync(m);
                curve = frequencyCharacteristic(m,50,0);
                [out,~,~,black] = wrapped(m,ac,method,curve,zones,buses,0);
                % The configured final step leaves 70 MW demand against
                % 50 MW generation with no upward response: both synchronous
                % zones collapse. A zone connected only by HVDC has its own
                % balanced frequency and keeps its 50 MW demand.
                expected = [0;50*dc];
                verifyEqual(t,out.bus([2 4],3),expected,'AbsTol',1e-7);
                verifyEqual(t,out.gen(:,2),expected,'AbsTol',1e-7);
                verifyEqual(t,logical(black),~dc);
              end
            end
        end
    end
end

function select(t,option)
    source = strrep(t.TestData.source,'reduceGenOption = 1;',sprintf('reduceGenOption = %d;',option));
    file = fullfile(t.TestData.scratch,'frequencyControl.m');
    fid = fopen(file,'w'); assert(fid>=0); fprintf(fid,'%s',source); fclose(fid);
    clear frequencyControl
    assert(strcmp(which('frequencyControl'),file));
end

function [out,dns,shift,black] = direct(m,scheduled,FC)
    [out,dns,shift,black] = frequencyControl(m,0,0,0,0,scheduled,FC,3,2,9,10,29,30,31,32,27,28);
end

function [out,dns,shift,black] = wrapped(m,ac,method,FC,zones,buses,scheduled)
    opt = mpoption('verbose',0,'out.all',0,'exp.use_legacy_core',1);
    if ac
        [out,dns,shift,black] = frequencyControlAC(m,buses,1,0,0,scheduled,zones,method,1,opt,opt, ...
            0,0,0.1,0,FC,1,1,3,4,2,3,9,10,8,29,30,31,32,27,28,11,14,16,6,26,11);
    else
        [out,dns,shift,black] = frequencyControlDC(m,buses,0,0,scheduled,zones,method,1,opt, ...
            0,0,0.1,0,FC,1,1,3,2,3,9,10,8,29,30,31,32,27,28,11,14,16,6,26,11);
    end
end

function [out,dns,shift,ok] = corrective(m,ac,imbalance,FC,scheduled)
    opt = mpoption('verbose',0,'out.all',0,'exp.use_legacy_core',1);
    [out,dns,shift,ok] = overloadCorrection(m,[0 0],imbalance,FC,0,0,scheduled,opt,2-ac);
end

function m = fixture(pg)
    n = numel(pg); m.version = '2'; m.baseMVA = 100;
    m.bus = zeros(2*n,13); m.bus(:,1) = (1:2*n)'; m.bus(:,2) = 1;
    m.bus(1:2:end,2) = 2; m.bus(1,2) = 3; m.bus(2:2:end,3) = pg;
    m.bus(:,7:8) = 1; m.bus(:,10) = 110; m.bus(:,11) = repelem((1:n)',2);
    m.bus(:,12) = 1.1; m.bus(:,13) = 0.9;
    m.gen = zeros(n,35); m.gen(:,1) = (1:2:2*n)'; m.gen(:,2) = pg;
    m.gen(:,4) = 1000; m.gen(:,5) = -1000; m.gen(:,6) = 1;
    m.gen(:,7) = 100; m.gen(:,8) = 1; m.gen(:,9) = 100;
    m.gen(:,26) = 1; m.gen(:,27:28) = 1;
    ends = [(1:2:2*n)' (2:2:2*n)';(1:2:2*n-2)' repmat(2*n-1,n-1,1)];
    m.branch = zeros(size(ends,1),17); m.branch(:,1:2) = ends;
    m.branch(:,4) = .02; m.branch(:,6:8) = 1000; m.branch(:,11) = 1;
    m.branch(:,12) = -360; m.branch(:,13) = 360;
    % Exact lossless feeder flows avoid the missing-flow 2% AC fallback.
    m.branch(1:n,14) = pg; m.branch(1:n,16) = -pg;
    m.gencost = repmat([2 0 0 3 .01 1 0],n,1);
    m.UFLStable = [1 1.5 .9;1.5 2 .8;2 2.5 .7];
    m.disMethod = 'AC'; m.adjustedRating = m.branch;
    m = sync(m);
end

function m = sync(m)
    m.genDI = m.gen; m.genND = zeros(0,size(m.gen,2));
end

function restore(oldPath,scratch)
    clear frequencyControl
    path(oldPath); rmdir(scratch,'s');
end
