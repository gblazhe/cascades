function tests = testInterzoneReserves
% Analytical AC/DC checks for assistance and reserve exhaustion.
    tests = functiontests(localfunctions);
end

function setupOnce(testCase)
    root = fileparts(fileparts(mfilename('fullpath')));
    oldPath = path;
    addTeardown(testCase,@() path(oldPath))
    for folder = {'02_CFS_model_AC_&_DC','08_Data_structures','14_Support_functions'}
        addpath(genpath(fullfile(root,folder{1})))
    end
end

function testNationalAndHybridAssistance(testCase)
    for ac = [false true]
        m = fixture([5;30],ac);
        for method = [2 3]
            [out,dns,used,black] = step(m,[20;0],ac,method);
            % National: own 5 MW only. Hybrid: donor covers the other 15.
            help = 15*(method==3);
            checkState(testCase,out,[25;20+help],[25+help;20], ...
                [dns used black],[15-help 5+help 0])
        end
    end
end

function testNoAvailableAssistance(testCase)
    for ac = [false true]
        m = fixture([5;0],ac);
        [out,dns,used,black] = step(m,[20;0],ac,3);
        checkState(testCase,out,[25;20],[25;20],[dns used black],[15 5 0])
    end
end

function testOpposingZonalImbalances(testCase)
    % Net system imbalance is zero, but national restoration must restore
    % scheduled exchanges: one zone needs +10 MW, the other -10 MW.
    for ac = [false true]
        for method = [2 3]
            m = fixture([30;30],ac);
            [out,dns,used,black] = step(m,[10;-10],ac,method);
            checkState(testCase,out,[30;10],[30;10],[dns used black],[0 20 0]);
        end
    end
end

function testOneZoneLosesAllSupply(testCase)
    for ac = [false true]
        m = fixture([0;0],ac);
        [~,zones,buses] = identifyZones(m,2,0.1,2-ac,2,3,14,16,11,11,1);
        m.gen(1,[2 3 8 9 10 29:32]) = 0;
        m.genDI = m.gen;
        [out,dns,used,black] = control(m,buses,zones,ac,2,0,0,1);
        checkState(testCase,out,[0;20],[0;20],[dns used black],[20 0 0]);
    end
end

function testNumericalExchangeDoesNotTransferImbalance(testCase)
    for ac = [false true]
        m = fixture([5;30],ac);
        % AC PF can leave a nominally zero tie flow at this magnitude.
        % It must not transfer a 15 MW shortfall in national mode.
        m.branch(end,[14 16]) = [1e-9 -1e-9];
        [out,dns,used,black] = step(m,[20;0],ac,2);
        checkState(testCase,out,[25;20],[25;20],[dns used black],[15 5 0])
        % The same rule applies to a surplus with a tiny scheduled import.
        m.branch(end,[14 16]) = [-1e-9 1e-9];
        m.gen(1,30) = 0;
        [out,dns,~,black] = step(m,[-10;0],ac,2);
        verifyEqual(testCase,out.gen(:,2),[10;20],'AbsTol',1e-7)
        verifyEqual(testCase,out.bus(2:2:end,3),[10;20],'AbsTol',1e-7)
        verifyEqual(testCase,[dns black],[0 0],'AbsTol',1e-7)
    end
end

function testDeficitNeighbourCannotDonate(testCase)
    for ac = [false true]
        m = fixture([5;5],ac);
        [out,dns,used,black] = step(m,[20;10],ac,3);
        % Both zones need their own 5 MW; neither can supply the other.
        checkState(testCase,out,[25;25],[25;25],[dns used black],[20 10 0])
    end
end

function testDonorLocalDemandCountedOnce(testCase)
    for ac = [false true]
        m = fixture([5;5;40],ac);
        [out,dns,used,black] = step(m,[20;20;10],ac,3);
        % Donor uses 10 MW locally and 15 MW for each recipient: all 40.
        checkState(testCase,out,[25;25;60],[40;40;30],[dns used black],[0 50 0])
        verifyEqual(testCase,out.gen(:,29),zeros(3,1),'AbsTol',1e-7)
    end
end

function testSharedDonorExhaustion(testCase)
    for ac = [false true]
        m = fixture([5;5;20],ac);
        [out,dns,used,black] = step(m,[20;20;0],ac,3);
        % Existing sequential policy: zone 1 gets 15 MW, zone 2 gets 5.
        checkState(testCase,out,[25;25;40],[40;30;20],[dns used black],[10 30 0])
        verifyEqual(testCase,out.gen(:,29),zeros(3,1),'AbsTol',1e-7)
    end
end

function testTieCapacityLimitsAssistance(testCase)
    for ac = [false true]
        m = fixture([5;40],ac);
        m.branch(end,6:8) = 6;
        [out,dns,used,black] = step(m,[20;0],ac,3);
        % Only 6 MW can cross the tie; the recipient sheds the remaining 9.
        checkState(testCase,out,[25;26],[31;20],[dns used black],[9 11 0])
    end
end

function testSuccessiveStageExhaustion(testCase)
    for ac = [false true]
        m = fixture([5;10],ac);
        m.gen(2,31) = 10; % Donor also has 10 MW tertiary reserve.
        [m,dns,used,black] = step(m,[20;0],ac,3);
        checkState(testCase,m,[25;35],[40;20],[dns used black],[0 20 0])
        verifyEqual(testCase,m.gen(:,[29 31]),[0 0;0 5],'AbsTol',1e-7)
        % Refresh actual flows and scheduled exchanges as the cascade does.
        m = solve(m,ac);
        [m,dns,used,black] = step(m,[10;0],ac,3,dns,used);
        checkState(testCase,m,[25;40],[45;20],[dns used black],[5 25 0])
        verifyEqual(testCase,m.gen(:,[29 31]),zeros(2),'AbsTol',1e-7)
        m = solve(m,ac);
        [m,dns,used,black] = step(m,[10;0],ac,3,dns,used);
        checkState(testCase,m,[25;40],[45;20],[dns used black],[15 25 0])
        verifyEqual(testCase,m.gen(:,[29 31]),zeros(2),'AbsTol',1e-7)
    end
end

function testWithoutProcuredReserves(testCase)
    for ac = [false true]
        m = fixture([10;80],ac);
        m.gen(1,9) = 30;
        % Without procurement, reserve columns contain physical headroom.
        [out,dns,used,black] = step(m,[20;0],ac,3,0,0,0);
        checkState(testCase,out,[30;30],[40;20],[dns used black],[0 20 0])
    end
end

function testLargerNetworkAssistance(testCase)
    for name = {'case39','case118'}
        for ac = [false true]
            m = MPTool.ensureBranchColumns(loadcase(name{1}));
            % Synthetic high ratings isolate reserve accounting from
            % congestion. These runs are not resilience estimates.
            m.branch(:,6:8) = 10000;
            opt = mpoption('verbose',0,'out.all',0,'exp.use_legacy_core',1, ...
                'opf.ac.solver','MIPS','opf.dc.solver','MIPS');
            if ac, m = MPTool.runOPF(m,opt); else, m = MPTool.runDcOPF(m,opt); end
            assertTrue(testCase,logical(m.success))
            % Two connected zones: nearest of two distant graph vertices.
            g = graph(m.branch(:,1),m.branch(:,2));
            d1 = distances(g,1); [~,far] = max(d1);
            m.bus(:,11) = 1+(distances(g,far)<d1)';
            m.gen(:,35) = 0; m.gen(:,26) = 1; m.gen(:,27:28) = 100;
            m.gen(:,29) = max(m.gen(:,9)-m.gen(:,2),0);
            m.gen(:,30) = max(m.gen(:,2),0);
            recipient = m.bus(:,11)==1;
            recipientGen = ismember(m.gen(:,1),m.bus(recipient,1));
            m.gen(recipientGen,29) = 0;
            m.genDI = m.gen; m.genND = zeros(0,35);
            m.disMethod = 'AC'; m.adjustedRating = m.branch;
            m.UFLStable = [1 1.5 0.9;1.5 2 0.8;2 2.5 0.7];
            [~,zones,buses] = identifyZones(m,3,0.1,2-ac,2,3,14,16,11,11,1);
            assertEqual(testCase,size(zones,1),2)
            assertGreaterThan(testCase,sum(m.gen(:,29)),20)
            before = m;
            % Zone 1 has no procured upward reserves. Zone 2 must cover 20 MW.
            loads = recipient & m.bus(:,3)>0;
            m.bus(loads,3) = m.bus(loads,3)+20*m.bus(loads,3)/sum(m.bus(loads,3));
            [out,dns,used,black] = control(m,buses,zones,ac,3,0,0,1);
            verifyEqual(testCase,[dns used black],[0 20 0],'AbsTol',1e-5)
            verifyEqual(testCase,out.gen(recipientGen,2),before.gen(recipientGen,2),'AbsTol',1e-5)
            dispatched = out.gen(:,2)-before.gen(:,2);
            verifyEqual(testCase,sum(dispatched),20,'AbsTol',1e-5)
            verifyEqual(testCase,before.gen(:,29)-out.gen(:,29),dispatched,'AbsTol',1e-5)
            verifyGreaterThanOrEqual(testCase,out.gen(:,29),-1e-5)
            verifyLessThanOrEqual(testCase,out.gen(:,2),out.gen(:,9)+1e-5)
            % The corrected dispatch must also admit a converged power flow.
            solve(out,ac);
        end
    end
end

function checkState(testCase,m,generation,demand,actual,expected)
    verifyEqual(testCase,m.gen(:,2),generation,'AbsTol',1e-7)
    verifyEqual(testCase,m.bus(2:2:end,3),demand,'AbsTol',1e-7)
    verifyEqual(testCase,actual,expected,'AbsTol',1e-7)
    verifyEqual(testCase,sum(m.gen(:,2)),sum(m.bus(:,3)),'AbsTol',1e-7)
    verifyGreaterThanOrEqual(testCase,m.gen(:,[29 31]),-1e-7)
    verifyLessThanOrEqual(testCase,m.gen(:,2),m.gen(:,9)+1e-7)
end

function [out,dns,used,black] = step(m,increase,ac,method,dns,used,reservIn)
    if nargin < 5, dns = 0; used = 0; end
    if nargin < 7, reservIn = 1; end
    m.genDI = m.gen; m.genND = zeros(0,35);
    [~,zones,buses] = identifyZones(m,method,0.1,2-ac,2,3,14,16,11,11,1);
    m.bus(2:2:end,3) = m.bus(2:2:end,3)+increase;
    [out,dns,used,black] = control(m,buses,zones,ac,method,dns,used,reservIn);
end

function [out,dns,used,black] = control(m,buses,zones,ac,method,dns,used,reservIn)
    opt = mpoption('verbose',0,'out.all',0,'exp.use_legacy_core',1);
    if ac
        [out,dns,used,black] = frequencyControlAC(m,buses,1,dns,used,reservIn,zones,method,1,opt,opt, ...
            0,0,0.1,0,500,1,1,3,4,2,3,9,10,8,29,30,31,32,27,28,11,14,16,6,26,11);
    else
        [out,dns,used,black] = frequencyControlDC(m,buses,dns,used,reservIn,zones,method,1,opt, ...
            0,0,0.1,0,500,1,1,3,2,3,9,10,8,29,30,31,32,27,28,11,14,16,6,26,11);
    end
end

function m = solve(m,ac)
    opt = mpoption('verbose',0,'out.all',0,'exp.use_legacy_core',1);
    if ac, m = MPTool.runPF(m,opt); else, m = MPTool.runDcPF(m,opt); end
    assert(m.success==1)
end

function m = fixture(reserves,ac)
    n = numel(reserves);
    m.version = '2'; m.baseMVA = 100;
    m.bus = zeros(2*n,13);
    m.bus(:,1) = (10:10:20*n)'; m.bus(:,2) = 1;
    m.bus(1:2:end,2) = 2; m.bus(1,2) = 3;
    m.bus(2:2:end,3) = 20; m.bus(:,7:8) = 1;
    m.bus(:,10) = 110; m.bus(:,11) = repelem((1:n)',2);
    m.bus(:,12) = 1.1; m.bus(:,13) = 0.9;
    m.gen = zeros(n,35);
    m.gen(:,1) = m.bus(1:2:end,1); m.gen(:,2) = 20;
    m.gen(:,4) = 1000; m.gen(:,5) = -1000;
    m.gen(:,6) = 1; m.gen(:,7) = 100;
    m.gen(:,8) = 1; m.gen(:,9) = 100;
    m.gen(:,26) = 1; m.gen(:,27:28) = 100;
    m.gen(:,29) = reserves; m.gen(:,30) = 20;
    % Each zone has an internal feeder; the last zone connects to all others.
    ends = [m.bus(1:2:end,1) m.bus(2:2:end,1); ...
        m.bus(1:2:end-2,1) repmat(m.bus(end-1,1),n-1,1)];
    m.branch = zeros(size(ends,1),13); m.branch(:,1:2) = ends;
    m.branch(:,4) = 0.02; m.branch(:,6:8) = 1000;
    m.branch(:,11) = 1; m.branch(:,12) = -360; m.branch(:,13) = 360;
    m.gencost = repmat([2 0 0 2 1 0],n,1);
    m = MPTool.ensureBranchColumns(m);
    m = solve(m,ac);
    % Balanced zones have exactly zero scheduled exchanges. Remove solver
    % round-off so export correction is not triggered by a numerical flow.
    m.gen(:,2) = 20;
    flows = m.branch(:,14:17); flows(abs(flows)<1e-7) = 0;
    m.branch(:,14:17) = flows;
    m.genDI = m.gen; m.genND = zeros(0,35);
    m.disMethod = 'AC'; m.adjustedRating = m.branch;
    m.UFLStable = [1 1.5 0.9;1.5 2 0.8;2 2.5 0.7];
end
