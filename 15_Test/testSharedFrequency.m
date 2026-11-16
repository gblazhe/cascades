function tests = testSharedFrequency
% Analytical checks of common AC-area frequency and separate zonal balances.
% Expected values follow MW balances and the supplied UFLS table.
% 16.11.2026 B.Gjorgiev (assisted by Codex, Astra 6.0)
    tests = functiontests(localfunctions);
end

function setupOnce(t)
    root = fileparts(fileparts(mfilename('fullpath')));
    oldPath = path; addTeardown(t,@() path(oldPath));
    for folder = {'02_CFS_model_AC_&_DC','08_Data_structures','14_Support_functions'}
        addpath(genpath(fullfile(root,folder{1})))
    end
end

function testSharedDeficitAndBalancedZone(t)
    for ac = [false true]
      for method = 1:3
       for labels = {[1;2;3],[3;1;2]}
        m = network([100;100;100]); m.bus(:,11) = repelem(labels{1},2);
        [~,zones,parent] = identifyZones(m,2,.1,2-ac,2,3,14,16,11,11,1);
        m.gen(:,2) = [40;40;100]; m = splitGen(m);
        [out,~,~,black] = control(m,parent,zones,ac,method,1,0,100);
        % 120 MW / 100 MW/Hz = 1.2 Hz everywhere, including the balanced
        % third zone. The unchanged default first step sheds 15% in all zones.
        verifyEqual(t,out.bus(2:2:end,3),[85;85;85],'AbsTol',1e-8);
        verifyEqual(t,out.bus(2:2:end,4),[17;17;17]*ac+[20;20;20]*(~ac),'AbsTol',1e-8);
        verifyEqual(t,sum(out.gen(:,2)),255,'AbsTol',1e-8);
        verifyFalse(t,logical(black));
        verifyEqual(t,out.UFLStable,m.UFLStable);
       end
      end
    end
end

function testOpposingObligationsDoNotAmplifyFrequency(t)
    for ac = [false true]
      for method = 1:3
        m = network([200;200]);
        [~,zones,parent] = identifyZones(m,2,.1,2-ac,2,3,14,16,11,11,1);
        m.gen(:,2) = [100;260]; m = splitGen(m);
        [out,dns,~,black] = control(m,parent,zones,ac,method,1,0,80);
        % +100 and -60 MW leave 40 MW net deficit: 0.5 Hz, not 1.25 Hz.
        verifyEqual(t,out.bus(:,3),m.bus(:,3),'AbsTol',1e-8);
        verifyEqual(t,[dns black],[0 0],'AbsTol',1e-8);
        if method>1, verifyEqual(t,out.gen(:,2),[200;200],'AbsTol',1e-8); end
      end
    end
end

function testEmergencyGateUsesSharedFrequency(t)
    for ac = [false true]
      for method = 1:3
        m = network([100;100]);
        [~,zones,parent] = identifyZones(m,2,.1,2-ac,2,3,14,16,11,11,1);
        m.gen(:,2) = [85;85]; m.gen(:,29:32) = 0; m = splitGen(m);
        [out,dns] = control(m,parent,zones,ac,method,1,1,100);
        % 0.3 Hz permits physical response although each local 15 MW
        % obligation divided by 100 would incorrectly fall below 0.2 Hz.
        verifyEqual(t,out.bus(:,3),m.bus(:,3),'AbsTol',1e-8);
        verifyEqual(t,sum(out.gen(:,2)),200,'AbsTol',1e-8);
        verifyEqual(t,dns,0,'AbsTol',1e-8);
      end
    end
end

function testOpposingObligationsKeepProcurementLimit(t)
    for ac = [false true]
      for method = [2 3]
        m = network([100;100]);
        [~,zones,parent] = identifyZones(m,2,.1,2-ac,2,3,14,16,11,11,1);
        m.gen(:,2) = [70;120]; m.gen(:,29:32) = 0;
        m.gen(:,29:30) = [5 0;0 20]; m = splitGen(m);
        [out,dns] = control(m,parent,zones,ac,method,1,1,100);
        % Net deficit 10 MW gives 0.1 Hz. Zone 1 needs 30 MW, has only
        % 5 MW procured. Hybrid control can also redirect zone 2's existing
        % 20 MW surplus, while national control restores each obligation.
        expectedGen = [75;100]; expectedLoad = [75;100]; expectedDNS = 25;
        if method==3, expectedGen(2)=120; expectedLoad(1)=95; expectedDNS=5; end
        verifyEqual(t,out.gen(:,2),expectedGen,'AbsTol',1e-8);
        verifyEqual(t,out.bus(2:2:end,3),expectedLoad,'AbsTol',1e-8);
        verifyEqual(t,dns,expectedDNS,'AbsTol',1e-8);
      end
    end
end

function testHVDCDoesNotSynchronizeAreas(t)
    m = network([200;200]);
    m.branch(end,24) = 1; m.branch(end,[14 16]) = [40 36];
    m.gen(:,2) = [140;224]; m = splitGen(m);
    for mode = [1 2]
        [f,areas] = islandFrequency(m,100,mode,0);
        % A: 200+40-140=100 MW deficit. B: 200-36-224=-60 MW.
        verifyEqual(t,f(:,2),[1;1;-.6;-.6],'AbsTol',1e-10);
        verifyEqual(t,[areas.losses],[40 -36],'AbsTol',1e-10);
        % Reverse the power transfer: PF/PT keep MATPOWER converter signs.
        reverse = m; reverse.branch(end,[14 16]) = [-36 -40];
        f = islandFrequency(reverse,100,mode,0);
        verifyEqual(t,f(:,2),[.24;.24;.16;.16],'AbsTol',1e-10);
        % An offline converter contributes neither transfer nor loss.
        off = m; off.branch(end,11) = 0;
        f = islandFrequency(off,100,mode,0);
        verifyEqual(t,f(:,2),[.6;.6;-.24;-.24],'AbsTol',1e-10);
    end
end

function testHVDCProtectionAndPermutation(t)
    m = network([200;200]); m.branch(end,24) = 1;
    m.branch(end,[14 16]) = [40 36]; m.gen(:,2) = [120;164]; m = splitGen(m);
    for ac = [false true]
      for order = {[1 2 3 4],[4 2 3 1]}
        input = m; input.bus = m.bus(order{1},:);
        if ac
            [out,black,f] = performUFLS(input,0,100,1,0,2,3,3,26,11, ...
                input.bus(:,3),input.bus(:,4),4,14,16,0);
        else
            [out,black,f] = performUFLS(input,0,100,1,0,2,3,3,26,11);
        end
        % Only the first synchronous area has a 1.2 Hz drop; the second
        % receives 36 MW and is balanced. Its load must remain connected.
        expected = [0;170;0;200]; verifyEqual(t,out.bus(:,3),expected(order{1}),'AbsTol',1e-8);
        verifyEqual(t,sortrows(f),[10 .9;20 .9;30 0;40 0],'AbsTol',1e-8);
        verifyFalse(t,logical(black)); verifyEqual(t,out.branch,m.branch);
      end
    end
end

function testBoundedCurveReassessedAfterCombinedStep(t)
    m = network([100;100]); m.gen(:,2) = [20;20]; m.gen(:,9) = 100;
    curve = frequencyCharacteristic(m,50,0);
    [out,black,f] = performUFLS(m,0,curve,1,0,2,3,3,26,11);
    % Initial 160 MW deficit saturates at 2 Hz. Step 1 leaves 130 MW
    % (1.625 Hz); step 2 leaves 110 MW (1.375 Hz), below step 3 at 1.6 Hz.
    verifyEqual(t,out.bus(2:2:end,3),[75;75],'AbsTol',1e-8);
    verifyEqual(t,f(:,2),1.375*ones(4,1),'AbsTol',1e-8);
    verifyFalse(t,logical(black));
end

function testStorageOrderingIndependentOfZoneLabels(t)
    m = network([100;100]);
    m.gen(3:4,:) = m.gen; m.gen(3:4,2:3) = [-20 -2;-30 -3];
    m.gen(3:4,10) = -100; m = splitGen(m);
    for labels = {[1;1;2;2],[2;2;1;1]}
        m.bus(:,11) = labels{1};
        [out,~,f] = performUFLS(m,0,100,1,0,2,3,3,26,11);
        % 0.5 Hz: remove 20 MW, then 30 MW; no load is reconnected or shed.
        verifyEqual(t,out.gen(:,2),[100;100;0;0]);
        verifyEqual(t,out.bus(:,3),m.bus(:,3));
        verifyEqual(t,f(:,2),zeros(4,1));
    end
end

function testCorrectiveOPFUsesSharedEmergencyGate(t)
    opt = mpoption('verbose',0,'out.all',0,'exp.use_legacy_core',1);
    for ac = [false true]
      for drop = [.199 .2 -.2]
        m = network([100;100]); m.gen(:,2) = 85; m.gen(:,29:32) = 0;
        m.gen(:,[29 31]) = 5; m = splitGen(m);
        f = [m.bus(:,1) repmat(drop,4,1)];
        % Supply a curve implying a small *local* drop to ensure the explicit
        % common signal determines OPF limits rather than local MW/FC.
        if ac
            [out,~,~,ok] = overloadCorrectionAC(m,[0 1],30,1000,0,0,1,opt, ...
                1,1,11,3,2,3,9,10,26,29,30,31,32,f);
        else
            [out,~,~,ok] = overloadCorrectionDC(m,[0 1],30,1000,0,0,1,opt, ...
                1,1,11,3,2,9,10,26,29,30,31,32,f);
        end
        verifyEqual(t,ok,1);
        % Scheduled response is 20 MW. With 10 MW compulsory secondary,
        % recovery sheds in (30-10)/5=4 MW steps: three steps leave 188 MW.
        expected = 200; if abs(drop)<.2, expected = 188; end
        verifyEqual(t,sum(out.bus(:,3)),expected,'AbsTol',1e-4);
        verifyLessThanOrEqual(t,out.bus(:,3),m.bus(:,3)+1e-8);
      end
    end
end

function testCorrectiveRedispatchPreservesUFLS(t)
    for ac = [false true]
      for method = 1:3
       for oc = [2 3]
        m = network([20;20]);
        m.bus(5,:) = m.bus(3,:); m.bus(5,1) = 50;
        m.gen(1:2,9) = 100;
        m.gen(3,:) = m.gen(2,:); m.gen(3,[1 2 9]) = [50 0 100];
        m.gen(:,27) = [0;0;1];
        m.gencost(3,:) = m.gencost(2,:);
        m.branch(4,:) = m.branch(3,:); m.branch(4,1:2) = [50 40];
        m.branch(4,6:8) = 5; m = splitGen(m);
        [~,zones,parent] = identifyZones(m,2,.1,2-ac,2,3,14,16,11,11,1);
        m.bus(4,3) = 60; m.bus(:,4) = 0;
        % Initial 40/30 Hz drop selects the 25% cumulative step.
        % Ramp weights send the response through bus 50's 5 MW feeder.
        % OPF can instead use the other units and serve all retained demand.
        protectedLoad = m.bus(:,3)*.75;
        [out,~,~,black] = control(m,parent,zones,ac,method,oc,0,30);
        verifyFalse(t,logical(black));
        verifyEqual(t,out.bus(:,3),protectedLoad,'AbsTol',1e-6);
        opt = mpoption('verbose',0,'out.all',0,'exp.use_legacy_core',1);
        if ac, solved = MPTool.runPF(out,opt); else, solved = MPTool.runDcPF(out,opt); end
        verifyTrue(t,logical(solved.success));
        verifyLessThanOrEqual(t,abs(solved.branch(end,14)),5+1e-4);
        verifyEqual(t,sum(out.gen(:,2)),sum(out.bus(:,3)),'AbsTol',1e-5);
       end
      end
    end
end

function [out,dns,used,black] = control(m,parent,zones,ac,method,oc,scheduled,FC)
    opt = mpoption('verbose',0,'out.all',0,'exp.use_legacy_core',1);
    if ac
        [out,dns,used,black] = frequencyControlAC(m,parent,1,0,0,scheduled,zones,method,oc,opt,opt, ...
            0,0,.1,0,FC,1,1,3,4,2,3,9,10,8,29,30,31,32,27,28,11,14,16,6,26,11);
    else
        [out,dns,used,black] = frequencyControlDC(m,parent,0,0,scheduled,zones,method,oc,opt, ...
            0,0,.1,0,FC,1,1,3,2,3,9,10,8,29,30,31,32,27,28,11,14,16,6,26,11);
    end
end

function m = network(load)
    n = numel(load); m.version = '2'; m.baseMVA = 100; m.disMethod = 'DC';
    m.bus = zeros(2*n,13); m.bus(:,1) = (10:10:20*n)';
    m.bus(:,2) = repmat([2;1],n,1); m.bus(1,2) = 3;
    m.bus(2:2:end,3:4) = [load .2*load];
    m.bus(:,7:8) = 1; m.bus(:,10) = 110; m.bus(:,11) = repelem((1:n)',2);
    m.bus(:,12:13) = repmat([1.1 .9],2*n,1);
    m.gen = zeros(n,35); m.gen(:,1:2) = [m.bus(1:2:end,1) load];
    m.gen(:,4:5) = repmat([1000 -1000],n,1); m.gen(:,6:9) = repmat([1 100 1 500],n,1);
    m.gen(:,26:28) = 1; m.gen(:,29:32) = 200;
    ends = [m.bus(1:2:end,1) m.bus(2:2:end,1);m.bus(1:2:end-2,1) m.bus(3:2:end,1)];
    m.branch = zeros(size(ends,1),50); m.branch(:,1:2) = ends;
    m.branch(:,4) = .02; m.branch(:,6:8) = 1000; m.branch(:,11) = 1;
    m.branch(:,12:13) = repmat([-360 360],size(ends,1),1);
    m.branch(1:n,[14 16]) = [load -load];
    m.gencost = repmat([2 0 0 2 1 0],n,1);
    m.UFLStable = typicalValues.uflsValues(); m = splitGen(m);
end

function m = splitGen(m)
    m.genDI = m.gen(m.gen(:,26)==1,:); m.genND = m.gen(m.gen(:,26)==0,:);
    m.adjustedRating = m.branch;
end
