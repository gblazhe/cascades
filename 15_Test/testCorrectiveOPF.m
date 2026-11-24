function tests = testCorrectiveOPF
% Corrective AC/DC OPF: analytical balances plus real solver checks.
% 26.10.2026 B.Gjorgiev: checked frequency direction and surplus reserve carryover (assisted by Codex, Astra 6.0)
    tests = functiontests(localfunctions);
end

function setupOnce(testCase)
    root = fileparts(fileparts(mfilename('fullpath')));
    oldPath = path;
    addTeardown(testCase,@() path(oldPath))
    % Infeasible OPFs are intentional; retain assertion diagnostics while
    % suppressing repeated linear-solver warnings and restore them afterwards.
    warnings = warning;
    addTeardown(testCase,@() warning(warnings))
    warning('off','MATLAB:nearlySingularMatrix')
    warning('off','MATLAB:singularMatrix')
    for folder = {'02_CFS_model_AC_&_DC','08_Data_structures','14_Support_functions'}
        addpath(genpath(fullfile(root,folder{1})))
    end
end

function testACZonalRedispatch(testCase)
    checkZonal(testCase,true)
end

function testDCZonalRedispatch(testCase)
    checkZonal(testCase,false)
end

function checkZonal(testCase,ac)
    for reserves = [0 1]
        for constrained = [false true]
            m = fixture;
            if constrained, m.branch(3,6:8) = 34; end
            % Zone 2 has 40 MW demand and 20 MW generation. A 34 MW
            % feeder requires two 4 MW shedding steps: 40 -> 36 -> 32.
            [out,dns,rvr,ok] = correct(m,ac,[2 1],20,reserves);
            assertEqual(testCase,ok,1)
            expected = 40 - 8*constrained;
            verifyEqual(testCase,out.bus(:,3),[0;20;0;expected],'AbsTol',1e-5)
            verifyEqual(testCase,out.gen(:,2),[20;expected],'AbsTol',1e-4)
            verifyEqual(testCase,dns,7+8*constrained,'AbsTol',1e-5)
            verifyEqual(testCase,rvr,11+expected-20,'AbsTol',1e-4)
            verifyEqual(testCase,out.gen(:,9:10),m.gen(:,9:10))
            checkElectrical(testCase,out,ac)
        end
    end
end

function testACMixedGenerators(testCase)
    checkMixed(testCase,true)
end

function testDCMixedGenerators(testCase)
    checkMixed(testCase,false)
end

function checkMixed(testCase,ac)
    m = fixture;
    m.gen(3,:) = m.gen(2,:);
    m.gen(3,[1 2 9 26 29]) = [40 5 5 0 0];
    m.gencost(3,:) = m.gencost(2,:);
    [out,dns,rvr,ok] = correct(m,ac,[2 1],15,0);
    assertEqual(testCase,ok,1)
    verifyEqual(testCase,out.gen(:,2),[20;35;5],'AbsTol',1e-4)
    verifyEqual(testCase,out.bus(:,3),m.bus(:,3),'AbsTol',1e-5)
    verifyEqual(testCase,dns,7,'AbsTol',1e-5)
    verifyEqual(testCase,rvr,26,'AbsTol',1e-4)
    verifyEqual(testCase,out.genND(:,2),5,'AbsTol',1e-5)
    checkElectrical(testCase,out,ac)
end

function testProcuredPrimaryReserves(testCase)
    for ac = [false true]
        m = fixture;
        m.gen(:,29) = [0;30]; m.gen(:,31) = [0;10];
        [out,dns,rvr,ok] = correct(m,ac,[0 1],20,1);
        assertEqual(testCase,ok,1)
        % 20 MW dispatched from 30 MW P1, despite 80 MW capacity headroom.
        verifyEqual(testCase,out.gen(:,2),[20;40],'AbsTol',1e-4)
        verifyEqual(testCase,out.gen(:,29),[0;10],'AbsTol',1e-4)
        verifyEqual(testCase,out.gen(:,31),[0;10],'AbsTol',1e-4)
        verifyEqual(testCase,[dns rvr],[7 31],'AbsTol',1e-4)
        checkElectrical(testCase,out,ac)
    end
end

function testProcuredTertiaryReserves(testCase)
    for ac = [false true]
        m = fixture;
        m.gen(:,29) = [0;5]; m.gen(:,31) = [0;30];
        [out,dns,rvr,ok] = correct(m,ac,[0 1],20,1);
        assertEqual(testCase,ok,1)
        % 5 MW P1 plus 15 MW P2 dispatched; 15 MW P2 remains.
        verifyEqual(testCase,out.gen(:,2),[20;40],'AbsTol',2e-3)
        verifyEqual(testCase,out.gen(:,29),[0;0],'AbsTol',2e-3)
        verifyEqual(testCase,out.gen(:,31),[0;15],'AbsTol',2e-3)
        verifyEqual(testCase,[dns rvr],[7 31],'AbsTol',2e-3)
        checkElectrical(testCase,out,ac)
    end
end

function testUnselectedReservesCannotSelectTier(testCase)
    for ac = [false true]
        m = fixture;
        m.gen(:,29) = [80;5]; m.gen(:,31) = [0;30];
        [out,dns,rvr,ok] = correct(m,ac,[2 1],20,1);
        assertEqual(testCase,ok,1)
        verifyEqual(testCase,out.gen(:,2),[20;40],'AbsTol',1e-4)
        verifyEqual(testCase,out.gen(:,29),[80;0],'AbsTol',1e-4)
        verifyEqual(testCase,out.gen(:,31),[0;15],'AbsTol',1e-4)
        verifyEqual(testCase,[dns rvr],[7 31],'AbsTol',1e-4)
        checkElectrical(testCase,out,ac)
    end
end

function testFailedCorrectionKeepsFrequencyControl(testCase)
    for ac = [false true]
        m = fixture;
        m.branch(3,6:8) = 1;
        % Even all five shedding attempts leave >=26.67 MW behind a
        % 1 MW feeder. The caller must keep its ordinary FC result.
        [~,~,~,ok] = correct(m,ac,[0 1],20,0);
        verifyEqual(testCase,ok,0)
        [plain,dns0,rvr0,black0] = control(m,ac,1);
        [fallback,dns1,rvr1,black1] = control(m,ac,3);
        verifyEqual(testCase,fallback,plain)
        verifyEqual(testCase,[dns1 rvr1 black1],[dns0 rvr0 black0])
    end
end

function testReserveThreshold(testCase)
    for ac = [false true]
        for fc = [100.01 100 99.99]
            m = fixture;
            m.gen(:,29) = [0;5]; m.gen(:,31) = [0;5];
            [out,dns,rvr,ok] = correct(m,ac,[2 1],20,1,fc);
            assertEqual(testCase,ok,1)
            if 20/fc < 0.2
                % 10 MW procured: three 4 MW deficit-based shedding
                % steps remove 12 MW, leaving 28 MW generation.
                verifyEqual(testCase,out.gen(:,2),[20;28],'AbsTol',1e-4)
                verifyEqual(testCase,[dns rvr],[19 19],'AbsTol',1e-4)
            else
                % At and above 200 mHz physical headroom is available.
                verifyEqual(testCase,out.gen(:,2),[20;40],'AbsTol',1e-4)
                verifyEqual(testCase,[dns rvr],[7 31],'AbsTol',1e-4)
            end
            checkElectrical(testCase,out,ac)
        end
    end
end

function testFullCascadeCorrection(testCase)
    for ac = [false true]
        m = fixture;
        m.gen(3,:) = m.gen(2,:);
        m.gencost(3,:) = m.gencost(2,:);
        opt = options;
        if ac, m = MPTool.runPF(m,opt); run = @cfsAC;
        else, m = MPTool.runDcPF(m,opt); run = @cfsDC; end
        assertTrue(testCase,logical(m.success))
        m.branch(3,6:8) = 34;
        m.hourlyDemandBus = m.bus(:,3); m.hourlyDemandBusQ = m.bus(:,4);
        m.powerOutputDI = m.gen(:,2); m.powerOutputND = [];
        m.reserves = []; m.disMethod = 'AC'; m.adjustedRating = m.branch;
        m.UFLStable = [1 1.5 0.9;1.5 2 0.8;2 2.5 0.7];
        cp = struct('legacyMatpower',1,'enforceQLims',0,'reservIn',0,'combReservs',0, ...
            'parall',0,'simHours',1,'rateType',6,'fcMethod',1,'f0',50, ...
            'S_area',1000,'D_coeff',0,'zoneCoeff',0,'ocMethod',3, ...
            'hidFail',0,'hidProb',0,'branTripType',0,'branFailMethod',1);
        cp.oltc.enable = 0;
        % Losing the third 20 MW unit leaves the same deficit as the
        % analytical fixture. Final DNS is 12 MW and no feeder trips.
        evalc('out = run(m,cp,{[]},{3},cell(2,1),1);');
        verifyEqual(testCase,out.dnsMwBus,[0;4;0;8],'AbsTol',1e-4)
        verifyEqual(testCase,out.numLineTripped,zeros(3,1))
    end
end

function testEmergencyOPFReserveCarryover(testCase)
    for ac = [false true]
        for procured = [5 30]
            m = fixture;
            m.gen(:,29) = [0;procured]; m.gen(:,31) = [0;5];
            [out,dns,rvr,ok] = correct(m,ac,[2 1],20,1,100);
            assertEqual(testCase,ok,1)
            verifyEqual(testCase,out.gen(:,2),[20;40],'AbsTol',1e-4)
            verifyEqual(testCase,[dns rvr],[7 31],'AbsTol',1e-4)
            % Emergency dispatch uses 20 MW: P1 first, then P2, then
            % unprocured headroom. Only unused procurement survives.
            if procured == 5, remaining = [0 0]; else, remaining = [10 5]; end
            verifyEqual(testCase,out.gen(2,[29 31]),remaining,'AbsTol',1e-4)
            out.bus(4,3) = 48;
            [next,dns,~,ok] = correct(out,ac,[2 1],8,1,100);
            % With every PG fixed, the solver may decline the second OPF.
            % Its caller then retains ordinary frequency control (covered
            % separately). Any accepted result must obey procurement below.
            if procured == 5 && ok == 0, continue, end
            assertEqual(testCase,ok,1)
            % Next deviation is 80 mHz. With no procured reserve left,
            % shed 8 MW despite physical headroom. Otherwise use 8 MW P1.
            if procured == 5, generation = 40; lost = 8;
            else, generation = 48; lost = 0; end
            verifyEqual(testCase,next.gen(2,2),generation,'AbsTol',1e-4)
            verifyEqual(testCase,dns,7+lost,'AbsTol',1e-4)
            checkElectrical(testCase,next,ac)
        end
    end
end

function testFrequencyDirectionAndReserveCarryover(testCase)
    % 100 MW generation and FC=100 MW/Hz: positive deficits mean
    % 49.801, 49.8 and 49.799 Hz; negative deficits mean excess generation.
    deficits = [19.9 20 20.1 -19.9 -20 -20.1];
    expectedGeneration = [110 120 120.1 80.1 80 79.9];
    expectedDNS = [9.9 0 0 0 0 0];
    for k = 1:numel(deficits)
        m = fixture;
        m.bus(4,3) = 80+deficits(k);
        m.gen(:,2) = 50;
        m.gen(:,29) = 2; m.gen(:,31) = 3;
        m.genDI = m.gen; m.genND = zeros(0,35);
        [out,dns,~,black] = frequencyControl(m,0,0,0,0,1,100,3,2,9,10,29,30,31,32,27,28);
        verifyEqual(testCase,sum(out.genDI(:,2)),expectedGeneration(k),'AbsTol',1e-8)
        verifyEqual(testCase,[dns black],[expectedDNS(k) 0],'AbsTol',1e-8)
        if deficits(k) < 0
            % Reducing generation does not procure extra upward reserves.
            verifyEqual(testCase,out.genDI(:,[29 31]),repmat([2 3],2,1),'AbsTol',1e-8)
            out.bus(4,3) = out.bus(4,3)+12;
            [next,dns,~,black] = frequencyControl(out,0,0,dns,0,1,100,3,2,9,10,29,30,31,32,27,28);
            % Withdraw 12 MW of the prior downward response. This does not
            % consume, or add to, the procured upward reserves.
            verifyEqual(testCase,sum(next.genDI(:,2)),expectedGeneration(k)+12,'AbsTol',1e-8)
            verifyEqual(testCase,[dns black],[0 0],'AbsTol',1e-8)
            verifyEqual(testCase,next.genDI(:,[29 31]),repmat([2 3],2,1),'AbsTol',1e-8)
        end
    end
end

function testEmergencyFrequencyControlCarryover(testCase)
    for fc = [100 99.99]
        for procured = [2 20]
            m = fixture;
            m.gen(:,29) = procured; m.gen(:,31) = 5;
            m.genDI = m.gen; m.genND = zeros(0,35);
            [out,dns,shift,black] = frequencyControl(m,0,0,0,0,1,fc,3,2,9,10,29,30,31,32,27,28);
            % Equal physical headroom: each unit provides 10 MW.
            verifyEqual(testCase,out.genDI(:,2),[30;30],'AbsTol',1e-8)
            verifyEqual(testCase,[dns shift black],[0 20 0],'AbsTol',1e-8)
            if procured == 2, remaining = [0 0]; else, remaining = [10 5]; end
            verifyEqual(testCase,out.genDI(:,[29 31]),repmat(remaining,2,1),'AbsTol',1e-8)
            out.bus(4,3) = 50;
            [next,dns,shift,black] = frequencyControl(out,0,0,dns,shift,1,100,3,2,9,10,29,30,31,32,27,28);
            if procured == 2, generation = 30; lost = 10; used = 20;
            else, generation = 35; lost = 0; used = 30; end
            verifyEqual(testCase,next.genDI(:,2),repmat(generation,2,1),'AbsTol',1e-8)
            verifyEqual(testCase,[dns shift black],[lost used 0],'AbsTol',1e-8)
            verifyEqual(testCase,sum(next.genDI(:,2)),sum(next.bus(:,3)),'AbsTol',1e-8)
        end
    end
end

function testCorrectionReplacesFrequencyControlAccounting(testCase)
    for ac = [false true]
        m = fixture;
        m.branch(3,6:8) = 34;
        [out,dns,rvr,black] = control(m,ac,3);
        % All-zone shedding steps are 4 MW, allocated 1:2 to the loads.
        % Three steps reduce the constrained load to 32 MW: DNS=12.
        verifyEqual(testCase,out.bus(:,3),[0;16;0;32],'AbsTol',1e-4)
        verifyEqual(testCase,[dns rvr black],[19 19 0],'AbsTol',1e-4)
        checkElectrical(testCase,out,ac)
    end
end

function testCorrectionCanUndoEarlierResponse(testCase)
    for ac = [false true]
        for scheduled = [0 1]
            m = fixture;
            m.bus(4,3) = 80; m.gen(:,2) = [60;20];
            m.branch(1,6:8) = 50;
            m.gen(:,29:32) = [20 0 0 0;40 0 0 0];
            m.gen = updateReserveState(m.gen);
            [ACTIVE,~] = idxControlState;
            m.gen(1,ACTIVE(1)) = 20; % earlier upward response can be withdrawn
            target = m; target.gen(:,2) = [70;30];
            [out,dns,rvr,ok] = correct(m,ac,[0 1],20,scheduled,1000,target);
            assertEqual(testCase,ok,1)
            % The generator-only feeder forces G1 <=50. G2 supplies the rest.
            verifyEqual(testCase,out.gen(:,2),[50;50],'AbsTol',2e-3)
            verifyEqual(testCase,[dns rvr],[7 51],'AbsTol',2e-3)
            verifyEqual(testCase,out.branch(:,6:8),m.branch(:,6:8))
            verifyEqual(testCase,out.gencost,m.gencost)
            if scheduled
                verifyEqual(testCase,out.gen(:,29),[30;10],'AbsTol',2e-3)
                verifyEqual(testCase,out.gen(:,30),[0;0],'AbsTol',2e-3)
                verifyEqual(testCase,out.gen(:,ACTIVE(1)),[10;30],'AbsTol',2e-3)
            end
            checkElectrical(testCase,out,ac)
        end
    end
end

function testCorrectionRetainsEquipmentMaximum(testCase)
    for ac = [false true]
        m = fixture; m.bus(4,3) = 80; m.gen(:,2) = [60;20];
        m.gen(1,9) = 50;
        target = m; target.gen(:,2) = [60;40];
        [out,dns,~,ok] = correct(m,ac,[0 1],20,0,1000,target);
        assertEqual(testCase,ok,1)
        verifyEqual(testCase,out.gen(:,2),[50;50],'AbsTol',2e-3)
        verifyEqual(testCase,dns,7,'AbsTol',1e-6)
        verifyEqual(testCase,out.gen(:,9),m.gen(:,9))
        checkElectrical(testCase,out,ac)

        % An unselected unit stays fixed, but its equipment maximum still
        % applies. An incompatible fixed output must retain the fallback.
        m = fixture; m.gen(:,2) = [10;50]; m.gen(2,9) = 40;
        [out,dns,rvr,ok] = correct(m,ac,[1 1;2 0],0,0,1000,m);
        assertEqual(testCase,ok,0)
        verifyEqual(testCase,out.gen(:,2),m.gen(:,2))
        verifyEqual(testCase,[dns rvr],[7 11])

        % Numerical rounding at a fixed unit's maximum is still admissible.
        m.gen(2,9) = 50-1e-8;
        [out,dns,~,ok] = correct(m,ac,[1 1;2 0],0,0,1000,m);
        assertEqual(testCase,ok,1)
        verifyEqual(testCase,out.gen(:,2),m.gen(:,2),'AbsTol',2e-3)
        verifyEqual(testCase,dns,7,'AbsTol',1e-6)
        checkElectrical(testCase,out,ac)
    end
end

function testCorrectionPrefersOrdinaryDispatch(testCase)
    for ac = [false true]
        m = fixture; m.bus(4,3) = 80; m.gen(:,2) = [60;20];
        m.gencost(:,5) = [1;100];
        target = m; target.gen(:,2) = [70;30];
        [out,dns,~,ok] = correct(m,ac,[0 1],20,0,1000,target);
        assertEqual(testCase,ok,1)
        verifyEqual(testCase,out.gen(:,2),target.gen(:,2),'AbsTol',2e-3)
        verifyEqual(testCase,dns,7,'AbsTol',1e-6)
        verifyEqual(testCase,out.gencost,m.gencost)
        checkElectrical(testCase,out,ac)
    end
end

function testSurplusCorrectionIsCalled(testCase)
    for ac = [false true]
        m = fixture; m.bus(4,3) = 80; m.gen(:,2) = [80;40];
        m.branch(1,6:8) = 65;
        [plain,~,~,~] = control(m,ac,1);
        verifyEqual(testCase,plain.gen(:,2),[70;30],'AbsTol',1e-5)
        [out,dns,rvr,black] = control(m,ac,2);
        % Downward FC overloads G1's feeder. Move 5 MW from G1 to G2.
        verifyEqual(testCase,out.gen(:,2),[65;35],'AbsTol',2e-3)
        verifyEqual(testCase,[dns rvr black],[7 31 0],'AbsTol',2e-3)
        verifyEqual(testCase,out.bus(:,3),m.bus(:,3))
        checkElectrical(testCase,out,ac)
    end
end

function testTertiaryCanBypassCongestedSecondary(testCase)
    for ac = [false true]
        m = fixture; m.bus(4,3) = 80; m.gen(:,2) = [50;30];
        m.branch(1,6:8) = 50;
        m.gen(:,29:32) = [30 0 0 0;0 0 30 0];
        target = m; target.gen(:,2) = [70;30];
        [out,dns,~,ok] = correct(m,ac,[0 1],20,1,1000,target);
        assertEqual(testCase,ok,1)
        verifyEqual(testCase,out.gen(:,2),[50;50],'AbsTol',2e-3)
        verifyEqual(testCase,out.gen(:,29),[30;0],'AbsTol',2e-3)
        verifyEqual(testCase,out.gen(:,31),[0;10],'AbsTol',2e-3)
        verifyEqual(testCase,dns,7,'AbsTol',1e-6)
        checkElectrical(testCase,out,ac)
    end
end

function testInsufficientDownwardReserveKeepsFallback(testCase)
    for ac = [false true]
        m = fixture; m.bus(4,3) = 80; m.gen(:,2) = [60;20];
        m.branch(1,6:8) = 50;
        m.gen(:,29:32) = [20 5 0 0;40 0 0 0];
        target = m; target.gen(:,2) = [70;30];
        % Without an earlier activation, 5 MW downward procurement cannot
        % reduce G1's 60 MW below the 50 MW feeder limit. Shedding cannot help.
        [out,dns,rvr,ok] = correct(m,ac,[0 1],20,1,1000,target);
        verifyEqual(testCase,ok,0)
        verifyEqual(testCase,out.gen(:,2),m.gen(:,2))
        verifyEqual(testCase,[dns rvr],[7 11])
    end
end

function testCorrectionRetainsShutdownAndReactiveLoadRatio(testCase)
    for ac = [false true]
        m = fixture; m.gen(1,2) = 0;
        target = m; target.gen(1,8) = 0; target.gen(2,2) = 60;
        m.branch(3,6:8) = 34; m.bus(:,4) = .2*m.bus(:,3);
        [out,~,~,ok] = correct(m,ac,[0 1],40,0,1000,target);
        assertEqual(testCase,ok,1)
        verifyEqual(testCase,out.gen(1,[2 8]),[0 0],'AbsTol',1e-8)
        verifyTrue(testCase,all(ismember(out.bus(out.bus(:,2)==3,1),out.gen(out.gen(:,8)>0,1))))
        % The next cascade power flow must accept the updated reference bus.
        for legacy = [0 1]
            opt = mpoption(options,'exp.use_legacy_core',legacy);
            if ac, replay = MPTool.runPF(out,opt); else, replay = MPTool.runDcPF(out,opt); end
            verifyTrue(testCase,logical(replay.success))
        end
        verifyEqual(testCase,out.bus(:,4),.2*out.bus(:,3),'AbsTol',1e-8)
        checkElectrical(testCase,out,ac)
    end
end

function testInconsistentProcurementBoundsKeepFallback(testCase)
    solvers = {'MIPS'};
    if have_feature('ipopt'), solvers{end+1} = 'IPOPT'; end
    for ac = [false true]
        for solver = solvers
            m = fixture; m.bus(4,3) = 80; m.gen(:,2) = [60;20];
            m.gen(1,9) = 50; m.gen(:,29:32) = [20 5 0 0;40 0 0 0];
            target = m; target.gen(:,2) = [60;40];
            opt = mpoption(options,'opf.ac.solver',solver{1},'opf.dc.solver',solver{1});
            % Procurement permits G1 >=55 MW, but its equipment allows <=50.
            % There is no admissible correction, regardless of load shedding.
            [out,dns,rvr,ok] = correct(m,ac,[0 1],20,1,1000,target,opt);
            verifyEqual(testCase,ok,0)
            verifyEqual(testCase,out.gen(:,2),m.gen(:,2))
            verifyEqual(testCase,[dns rvr],[7 11])

            % Roundoff at a limit must not reject a feasible dispatch.
            m.gen(1,9) = 60-1e-8; m.gen(1,30) = 0;
            [out,dns,~,ok] = correct(m,ac,[0 1],20,1,1000,target,opt);
            assertEqual(testCase,ok,1)
            verifyEqual(testCase,dns,7,'AbsTol',1e-6)
            checkElectrical(testCase,out,ac)
        end
    end
end

function testLargerNetworkDispatch(testCase)
    for name = {'case39','case118'}
        for ac = [false true]
            m = MPTool.ensureBranchColumns(loadcase(name{1}));
            % case118 lacks ratings. Explicit synthetic limits are used only
            % for numerical regression, not real-network resilience claims.
            m.branch(m.branch(:,6)==0,6:8) = 1000;
            opt = options;
            if ac, m = MPTool.runOPF(m,opt); else, m = MPTool.runDcOPF(m,opt); end
            assertTrue(testCase,logical(m.success))
            m.gen(:,35) = 0; m.gen(:,26) = 1;
            removed = 0.05*max(m.gen(:,2)-max(m.gen(:,10),0),0);
            m.gen(:,2) = m.gen(:,2)-removed;
            m.gen(:,29) = m.gen(:,9)-m.gen(:,2);
            [out,dns,~,ok] = correct(m,ac,[0 1],sum(removed),0);
            assertEqual(testCase,ok,1)
            verifyEqual(testCase,dns,7,'AbsTol',1e-5)
            verifyGreaterThanOrEqual(testCase,out.gen(:,2),m.gen(:,10)-1e-4)
            verifyEqual(testCase,out.gen(:,9:10),m.gen(:,9:10))
            checkElectrical(testCase,out,ac)
        end
    end
end

function testDCDispatchConversion(testCase)
    for legacy = [0 1]
        opt = mpoption(options,'exp.use_legacy_core',legacy);
        m = MPTool.runDcOPF(loadcase('case9'),opt);
        m.gen(:,35) = 0; m.gen(:,26) = 1;
        m.gen(:,6) = .95; m.bus(:,12) = 1.05; m.bus(:,13) = .95;
        m.gen(2,35) = 202; % preserve the pumped-storage schedule
        m.gen(3,26) = 0;   % preserve non-dispatchable output
        m.gen(3,9) = m.gen(3,2)-0.001126; % hourly dispatch rounded above the equipment limit
        m.powerOutputDI = m.gen(1:2,2); m.powerOutputND = m.gen(3,2);
        m.disMethod = 'DC';
        original = m;
        out = convert(m,0,opt);
        verifyEqual(testCase,m,original)
        verifyEqual(testCase,out.powerOutputDI,m.powerOutputDI)
        verifyEqual(testCase,out.powerOutputND,m.powerOutputND)
        verifyEqual(testCase,out.gen(:,[8 9 10 26 35]),m.gen(:,[8 9 10 26 35]))
        verifyEqual(testCase,out.bus(:,[3 4 12 13]),m.bus(:,[3 4 12 13]))
        verifyEqual(testCase,out.gencost,m.gencost)
        verifyEqual(testCase,out.gen(2:3,2),[m.gen(2,2);m.gen(3,9)],'AbsTol',1e-5)
        verifyGreaterThan(testCase,sum(out.gen(:,2)),sum(m.gen(:,2)))
        verifyGreaterThan(testCase,max(abs(out.gen(:,6)-m.gen(:,6))),1e-3)
        verifyEqual(testCase,out.disMethod,'AC')
        verifyEqual(testCase,out.genDI,out.gen(1:2,:))
        verifyEqual(testCase,out.genND,out.gen(3,:))
        checkElectrical(testCase,out,true)
        replay = MPTool.runPFBase(out,opt);
        verifyTrue(testCase,logical(replay.success))
        verifyEqual(testCase,replay.gen(:,2),out.gen(:,2),'AbsTol',2e-3)
        verifyGreaterThanOrEqual(testCase,replay.bus(:,8),out.bus(:,13)-1e-6)
        verifyLessThanOrEqual(testCase,replay.bus(:,8),out.bus(:,12)+1e-6)
    end
end

function testConversionPreservesAvailableProcurement(testCase)
    m = fixture;
    m.gen(:,29:32) = repmat([10 5 5 3],2,1);
    out = convert(m,1,options);
    verifyEqual(testCase,out.gen(:,2),[30;30],'AbsTol',1e-4)
    verifyEqual(testCase,out.gen(:,29:32),m.gen(:,29:32),'AbsTol',1e-4)
    checkElectrical(testCase,out,true)
end

function testConversionCapsProcurementWithoutInventingIt(testCase)
    m = fixture;
    m.gen(:,29:32) = repmat([70 8 10 12],2,1);
    out = convert(m,1,options);
    verifyEqual(testCase,out.gen(:,2),[30;30],'AbsTol',1e-4)
    verifyEqual(testCase,out.gen(:,29:32),repmat([70 8 0 12],2,1),'AbsTol',1e-4)
    m.bus(:,3) = [0;10;0;10];
    out = convert(m,1,options);
    verifyEqual(testCase,out.gen(:,2),[10;10],'AbsTol',1e-4)
    verifyEqual(testCase,out.gen(:,29:32),repmat([70 8 10 2],2,1),'AbsTol',1e-4)
    verifyLessThanOrEqual(testCase,out.gen(:,29:32),m.gen(:,29:32)+1e-6)
    checkElectrical(testCase,out,true)
end

function testConversionCurtailmentAndScheduleCeiling(testCase)
    m = fixture;
    % At the 5 kW rounding boundary the fixed-schedule attempt clips to
    % 50 MW. Beyond it, bounded redispatch shares the 10 MW surplus.
    m.gen(2,26) = 0; m.gen(2,9) = 50; m.gen(2,2) = 50.005;
    out = convert(m,0,options);
    verifyEqual(testCase,out.gen(:,2),[10;50],'AbsTol',1e-5)
    m.gen(2,2) = 50.006;
    out = convert(m,0,options);
    verifyEqual(testCase,out.gen(:,2),[14.997;45.003],'AbsTol',2e-3)

    m.gen(2,9) = 100; m.gen(1,10) = 20; m.gen(2,2) = 55;
    % Demand is 60 MW. At least 20 MW comes from the dispatchable unit.
    out = convert(m,0,options);
    verifyEqual(testCase,out.gen(:,2),[20;40],'AbsTol',2e-3)
    verifyEqual(testCase,out.gen(:,9:10),m.gen(:,9:10))
    checkElectrical(testCase,out,true)

    % With the same 55 MW scheduled on a battery, the 15 MW cut is unavailable.
    battery = m; battery.gen(2,35) = 204;
    verifyError(testCase,@() convert(battery,0,options),'Cascades:DCToACConversionFailed')

    % The 20 MW ND schedule and 30 MW dispatchable maximum cannot serve 60 MW.
    m.gen(1,9) = 30; m.gen(2,2) = 20;
    verifyError(testCase,@() convert(m,0,options),'Cascades:DCToACConversionFailed')

    % The PF assigns residual losses to the reference bus. Its ND unit
    % must still respect its scheduled output.
    m = fixture; m.gen(:,2) = 30; m.gen(1,26) = 0; m.branch(:,3) = 0.01;
    out = convert(m,0,options);
    verifyLessThanOrEqual(testCase,out.gen(1,2),30+1e-6)
    verifyGreaterThan(testCase,out.gen(2,2),30)
    checkElectrical(testCase,out,true)
end

function testConversionRejectsUnsolvedOperatingPoint(testCase)
    m = fixture;
    m.gen(:,9) = 5;
    verifyError(testCase,@() convert(m,0,options),'Cascades:DCToACConversionFailed')
    m = fixture;
    m.gen(1,35) = 202; m.gen(1,2) = m.gen(1,9)+10;
    verifyError(testCase,@() convert(m,0,options),'Cascades:DCToACConversionFailed')
end

function out = convert(m,scheduled,opt)
    out = dc2acLosses(m,'mips','NR',opt,2,3,9,10,29,31,8,scheduled);
end

function checkElectrical(testCase,m,ac)
    verifyGreaterThanOrEqual(testCase,m.gen(:,2),m.gen(:,10)-1e-4)
    verifyLessThanOrEqual(testCase,m.gen(:,2),m.gen(:,9)+1e-4)
    verifyLessThanOrEqual(testCase,abs(m.branch(:,14)),m.branch(:,6)+1e-3)
    verifyLessThanOrEqual(testCase,abs(m.branch(:,16)),m.branch(:,6)+1e-3)
    % An independent nodal residual, not just the solver success flag.
    n = ext2int(m);
    if ac
        Y = makeYbus(n);
        V = n.bus(:,8).*exp(1i*pi/180*n.bus(:,9));
        injection = accumarray(n.gen(:,1),n.gen(:,2)+1i*n.gen(:,3), ...
            [size(n.bus,1) 1])-n.bus(:,3)-1i*n.bus(:,4);
        residual = n.baseMVA*V.*conj(Y*V)-injection;
        verifyGreaterThanOrEqual(testCase,n.bus(:,8),n.bus(:,13)-1e-4)
        verifyLessThanOrEqual(testCase,n.bus(:,8),n.bus(:,12)+1e-4)
        verifyGreaterThanOrEqual(testCase,n.gen(:,3),n.gen(:,5)-1e-4)
        verifyLessThanOrEqual(testCase,n.gen(:,3),n.gen(:,4)+1e-4)
    else
        [B,~,Pbusinj] = makeBdc(n);
        injection = accumarray(n.gen(:,1),n.gen(:,2),[size(n.bus,1) 1])-n.bus(:,3)-n.bus(:,5);
        residual = n.baseMVA*(B*n.bus(:,9)*pi/180+Pbusinj)-injection;
    end
    verifyLessThan(testCase,max(abs(residual)),2e-3)
end

function [out,dns,rvr,ok] = correct(m,ac,zones,delta,reserves,fc,target,opt)
    if nargin < 8, opt = options; end
    if nargin < 7, target = []; end
    if nargin < 6, fc = 1000; end
    m.genDI = m.gen(m.gen(:,26)==1,:); m.genND = m.gen(m.gen(:,26)==0,:);
    [out,dns,rvr,ok] = overloadCorrection(m,zones,delta,fc,7,11,reserves,opt, ...
        2-ac,[],target);
end

function [out,dns,rvr,black] = control(m,ac,ocMethod)
    m.genDI = m.gen; m.genND = zeros(0,35);
    m.adjustedRating = m.branch;
    m.disMethod = 'AC';
    m.UFLStable = [1 1.5 0.9;1.5 2 0.8;2 2.5 0.7];
    opt = options;
    if ac
        % Lossless analytical fixture: disable the no-flow loss estimate.
        [out,dns,rvr,black] = frequencyControlAC(m,[],1,7,11,0,[],1,ocMethod,opt,opt, ...
            0,0,0,0,1000,1,1,3,4,2,3,9,10,8,29,30,31,32,27,28,11,14,16,6,26,11);
    else
        [out,dns,rvr,black] = frequencyControlDC(m,[],7,11,0,[],1,ocMethod,opt, ...
            0,0,0,0,1000,1,1,3,2,3,9,10,8,29,30,31,32,27,28,11,14,16,6,26,11);
    end
end

function opt = options
    opt = mpoption('verbose',0,'out.all',0,'exp.use_legacy_core',1, ...
        'opf.ac.solver','MIPS','opf.dc.solver','MIPS','opf.flow_lim','P');
end

function m = fixture
    m.version = '2'; m.baseMVA = 100;
    m.bus = zeros(4,13);
    m.bus(:,1) = [10;20;30;40]; m.bus(:,2) = [3;1;2;1];
    m.bus(:,3) = [0;20;0;40]; m.bus(:,7:8) = 1;
    m.bus(:,10) = 110; m.bus(:,11) = [1;1;2;2];
    m.bus(:,12) = 1.1; m.bus(:,13) = 0.9;
    m.gen = zeros(2,35);
    m.gen(:,1) = [10;30]; m.gen(:,2) = 20;
    m.gen(:,4) = 1000; m.gen(:,5) = -1000;
    m.gen(:,6) = 1; m.gen(:,7) = 100;
    m.gen(:,8) = 1; m.gen(:,9) = 100;
    m.gen(:,26) = 1; m.gen(:,27:28) = 100;
    m.gen(:,29) = 80; m.gen(:,30) = 20;
    m.branch = zeros(3,13);
    m.branch(:,1:2) = [10 20;20 30;30 40];
    m.branch(:,4) = 0.02; m.branch(:,6:8) = 1000;
    m.branch(:,11) = 1; m.branch(:,12) = -360; m.branch(:,13) = 360;
    m.gencost = repmat([2 0 0 2 1 0],2,1);
    m = MPTool.ensureBranchColumns(m);
end
