function tests = testCFSCore
% Graphics-free, analytical CFS checks; requires MATPOWER on the path.
% Run independently: results = runtests('15_Test/testCFSCore.m'); assertSuccess(results)
    tests = functiontests(localfunctions);
end

function setupOnce(testCase)
    root = fileparts(fileparts(mfilename('fullpath')));
    originalPath = path;
    addTeardown(testCase,@() path(originalPath))
    for folder = {'02_CFS_model_AC_&_DC','08_Data_structures','14_Support_functions'}
        addpath(genpath(fullfile(root,folder{1})))
    end
end

function testBalancedIslands(testCase)
    for ac = [false true]
        [data,cp] = fixture(testCase,ac,[40;40]);
        output = simulate(data,cp,ac,2,[]);
        verifyEqual(testCase,output.dnsMwBus,zeros(4,1),'AbsTol',1e-6)
        verifyEqual(testCase,output.numLineTripped,[0;1;0])
    end
end

function testIslandMetadata(testCase)
    [data,cp] = fixture(testCase,false,[40;40]);
    data.bus_name = {'north gen';'north load';'south gen';'south load'};
    data.gentype = {'GT';'HY'}; data.genfuel = {'gas';'hydro'};
    for ac = [false true]
        output = simulate(data,cp,ac,2,[]);
        verifyEqual(testCase,output.dnsMwBus,zeros(4,1),'AbsTol',1e-6)
    end
    data.genDI = data.gen; data.genND = zeros(0,35); data.branch(2,11) = 0;
    islands = extractIslands(data);
    assertEqual(testCase,numel(islands),2)
    for i = 1:2
        island = islands{i};
        if island.bus(1,1) == 10, rows = [1;2]; g = 1; else, rows = [3;4]; g = 2; end
        verifyEqual(testCase,island.bus_name,data.bus_name(rows))
        verifyEqual(testCase,island.gentype,data.gentype(g))
        verifyEqual(testCase,island.genfuel,data.genfuel(g))
    end
    % Explicit custom metadata selection keeps its original contract.
    custom.bus{1} = {'bus_name'};
    custom.gen{1} = {'gentype','genfuel'};
    explicit = extractIslands(data,[],custom);
    verifyEqual(testCase,explicit,islands)
end

function testOnlineStandbyIsland(testCase)
    % Splitting the tie leaves 40 MW demand and a 200 MW online generator
    % in each island. The second generator starts at zero output, not offline.
    % Its 200 MW upward reserve covers the 40 MW deficit. The island droop
    % is 200/(0.05*50) = 80 MW/Hz, so 0.5 Hz does not trigger UFLS.
    for ac = [false true]
        [data,cp] = fixture(testCase,ac,[80;0]);
        output = simulate(data,cp,ac,2,[]);
        verifyEqual(testCase,output.dnsMwBus,zeros(4,1),'AbsTol',1e-6,sprintf('AC=%d',ac))
        verifyEqual(testCase,output.numLineTripped,[0;1;0])
    end
end

function testIsolatedLoadAndGeneratorLoss(testCase)
    for ac = [false true]
        [data,cp] = fixture(testCase,ac,[40;40]);
        output = simulate(data,cp,ac,3,[]);
        verifyEqual(testCase,output.dnsMwBus,[0;0;0;40],'AbsTol',1e-6)
        verifyEqual(testCase,output.numLineTripped,[0;0;1])
        output = simulate(data,cp,ac,[],[1;2]);
        verifyEqual(testCase,output.dnsMwBus,[0;40;0;40],'AbsTol',1e-6)
        verifyEqual(testCase,output.numLineTripped,zeros(3,1))
    end
end

function testReferenceGeneratorShutdown(testCase)
    % Disconnecting the last 40 MW load leaves two 40 MW generators with
    % 35 MW minima serving 40 MW. Minimum-output control stops the reference
    % generator and leaves the other supplying 40 MW. No extra load is lost.
    for ac = [false true]
        for legacy = [false true]
            for method = 1:3
                for correction = 1:3
                    [data,cp] = fixture(testCase,ac,[40;40]);
                    data.gen(:,10) = 35; data.bus(:,11) = 1;
                    cp.legacyMatpower = legacy; cp.fcMethod = method;
                    cp.zoneCoeff = 10; cp.ocMethod = correction;
                    output = simulate(data,cp,ac,3,[]);
                    verifyEqual(testCase,output.dnsMwBus,[0;0;0;40],'AbsTol',1e-6)
                    verifyEqual(testCase,output.numLineTripped,[0;0;1])
                end
            end
        end
    end
end

function testNegativeDemandAfterIslanding(testCase)
    % The southern island has a 100 MW injection (negative demand), 40 MW
    % load and a 10 MW generator. Curtail the injection to 40 MW and the
    % generator to zero. The northern generator can serve all its 80 MW.
    for ac = [false true]
        for legacy = [false true]
            for method = 1:3
                [data,cp] = fixture(testCase,ac,[10;10]);
                data.bus(:,3) = [0;80;-100;40];
                data.hourlyDemandBus = data.bus(:,3);
                data.powerOutputDI = [10;10];
                cp.legacyMatpower = legacy; cp.fcMethod = method;
                cp.zoneCoeff = 10;
                output = simulate(data,cp,ac,2,[]);
                verifyEqual(testCase,output.dnsMwBus,zeros(4,1),'AbsTol',1e-6)
                verifyEqual(testCase,output.numLineTripped,[0;1;0])
            end
        end
    end
end

function testParallelLineCascade(testCase)
    % Two identical feeders initially carry 40 MW each (ratings 60).
    % Losing feeder 1 puts 80 MW on feeder 2, which trips next. All 80 MW
    % then becomes isolated; the cascade must terminate after those trips.
    for residual = [false true]
        for ac = [false true]
            [data,cp] = fixture(testCase,ac,[80;0],true);
            cp.useResidualDNS = residual;
            output = simulate(data,cp,ac,1,[]);
            verifyEqual(testCase,output.dnsMwBus,[0;80],'AbsTol',1e-6)
            verifyEqual(testCase,output.numLineTripped,[1;1])
            stages = output.stageTotal.outage{1};
            verifyEqual(testCase,stages{1},1)
            verifyEqual(testCase,stages{2},2)
            verifyLessThanOrEqual(testCase,numel(stages),3)
        end
    end
end

function testParentIslandSurvivesReordering(testCase)
    % The initiating tie loss leaves a six-bus island and a stable four-bus
    % island. A later split puts the stable island first in the ordering.
    % Its parent record must survive for the third cascade stage.
    for ac = [false true]
        [data,cp] = fixture(testCase,ac,[40;40]);
        data.bus = zeros(10,13); data.bus(:,1) = (10:10:100)';
        data.bus(:,2) = 1; data.bus([1 4 7],2) = [3;2;2];
        data.bus([2 5 10],3) = [40;40;30]; data.bus(:,7:8) = 1;
        data.bus(:,10) = 110; data.bus(:,11) = [ones(6,1);2*ones(4,1)];
        data.bus(:,12) = 1.1; data.bus(:,13) = 0.9;
        data.gen = repmat(data.gen(1,:),3,1);
        data.gen(:,1) = [10;40;70]; data.gen(:,2) = [40;20;50];
        data.gen(:,27:28) = repmat([99;1;100],1,2);
        data.branch = zeros(11,13);
        data.branch(:,1:2) = [10 20;20 30;10 30;40 50;50 60;40 60; ...
            30 60;70 80;80 90;90 100;60 70];
        data.branch(:,4) = .02; data.branch(:,6:8) = 1000;
        data.branch(4,6:8) = 25; data.branch(7,6:8) = 15;
        data.branch(:,11) = 1; data.branch(:,12) = -360; data.branch(:,13) = 360;
        data.gencost = repmat([2 0 0 2 1 0],3,1);
        data = MPTool.ensureBranchColumns(data);
        data.hourlyDemandBus = data.bus(:,3); data.hourlyDemandBusQ = data.bus(:,4);
        data.powerOutputDI = data.gen(:,2); data.adjustedRating = data.branch;
        cp.zoneCoeff = 10;
        for legacy = [0 1]
            cp.legacyMatpower = legacy;
            for method = 1:3
                cp.fcMethod = method;
                output = simulate(data,cp,ac,11,[]);
                verifyEqual(testCase,output.dnsMwBus,zeros(10,1),'AbsTol',1e-6)
                expected = zeros(11,1); expected([4 7 11]) = 1;
                verifyEqual(testCase,output.numLineTripped,expected)
                stages = output.stageTotal.outage{1};
                verifyEqual(testCase,cellfun(@(x) x,stages),[11 7 4])
            end
        end
    end
end

function testReserveSaturation(testCase)
    % Equal ramp rates initially allocate 25/25 MW; unit 1 caps at 10,
    % leaving unit 2 to supply 40. A 1:3 ramp ratio splits 40 as 10/30.
    verifyEqual(testCase,distributeReserves([10;90],50,[1;1]),[10;40],'AbsTol',1e-10)
    verifyEqual(testCase,distributeReserves([100;100],40,[1;3]),[10;30],'AbsTol',1e-10)
    verifyEqual(testCase,distributeReserves([10;90],-100,[1;1]),[10;90],'AbsTol',1e-10)
end

function testProcuredReserveShortfall(testCase)
    % Lose one 40 MW generator; the survivor has only 20 MW of contracted
    % reserve. The 20 MW unmet demand is shed equally at the two 40 MW loads.
    for residual = [false true]
        for ac = [false true]
            [data,cp] = fixture(testCase,ac,[40;40]);
            cp.useResidualDNS = residual;
            cp.reservIn = 1;
            data.reserves = struct('Rtwo_pos',[20;20],'Rtwo_neg',[20;20], ...
                'Rthr_pos',[0;0],'Rthr_neg',[0;0]);
            output = simulate(data,cp,ac,[],1);
            verifyEqual(testCase,output.dnsMwBus,[0;10;0;10],'AbsTol',1e-6,sprintf('AC=%d',ac))
            verifyEqual(testCase,output.rvrUsed(:,1),[0;20],'AbsTol',1e-6)
            verifyEqual(testCase,output.numLineTripped,zeros(3,1))
        end
    end
end

function testZonalIslandControl(testCase)
    % Once the tie is cut, each zone must balance its own 40 MW demand.
    % Both zonal policies have sufficient local generation and reserves.
    for ac = [false true]
        for method = [2 3]
            [data,cp] = fixture(testCase,ac,[60;20]);
            cp.fcMethod = method;
            cp.zoneCoeff = 10;
            output = simulate(data,cp,ac,2,[]);
            verifyEqual(testCase,output.dnsMwBus,zeros(4,1),'AbsTol',1e-6)
            verifyEqual(testCase,output.numLineTripped,[0;1;0])
        end
    end
end

function testExportPriorityWhenZoneSplits(testCase)
    % Zone 1 contains buses 10, 20 and 30. Bus 40 represents an external
    % zone. The two-bus zone at 50 and 60 supplies a 10 MW export to bus 10.
    % Tripping 20-30 leaves customer bus 30 connected only to boundary bus 40.
    for ac = [false true]
        [data,cp] = fixture(testCase,ac,[40;40]);
        data.bus(5:6,:) = data.bus([3 2],:);
        data.bus(:,[1 11 3]) = [10 1 0;20 1 20;30 1 600;40 2 4;50 3 0;60 3 10];
        data.gen(3,:) = data.gen(1,:);
        data.gen(:,[1 2 9]) = [10 19 200;30 595 601.5;50 20 200];
        data.gencost(3,:) = data.gencost(1,:);
        data.branch(4:5,:) = data.branch([1 1],:);
        data.branch(4:5,1:2) = [50 60;50 10];
        options = mpoption('verbose',0,'out.all',0,'exp.use_legacy_core',1);
        if ac, data = MPTool.runPF(data,options); else, data = MPTool.runDcPF(data,options); end
        assertTrue(testCase,logical(data.success))
        data.hourlyDemandBus = data.bus(:,3); data.hourlyDemandBusQ = data.bus(:,4);
        data.powerOutputDI = data.gen(:,2); data.adjustedRating = data.branch;
        cp.D_coeff = 2; cp.zoneCoeff = 10;
        for method = 1:3
            cp.fcMethod = method;
            for limit = [601.5 599]
                data.gen(2,9) = limit;
                input = data;
                if method > 1
                    input.genDI = input.gen; input.genND = zeros(0,size(input.gen,2));
                    input = identifyZones(input,method,0.1,0,2,3,14,16,11,11,1);
                    verifyEqual(testCase,input.singleBusZoneBuses,40)
                    verifyEqual(testCase,input.bus(:,11),[1;1;1;1;3;3])
                end
                output = simulate(input,cp,ac,2,[]);
                deficit = 604-limit;
                expected = [0;0;max(deficit-4,0);min(deficit,4);0;0];
                verifyEqual(testCase,output.dnsMwBus,expected,'AbsTol',1e-5, ...
                    sprintf('AC=%d, method=%d, generation limit=%.1f MW',ac,method,limit))
                verifyEqual(testCase,output.numLineTripped,[0;1;0;0;0])
            end
        end
    end
end

function testUnsupportedUnmergedZonalControl(testCase)
    % Zero is valid for regional control (covered by the other fixtures),
    % but zonal control must fail clearly until unmerged zones are supported.
    for ac = [false true]
        for method = [2 3]
            [data,cp] = fixture(testCase,ac,[60;20]);
            cp.fcMethod = method;
            for coefficient = [0 -1]
                cp.zoneCoeff = coefficient;
                try
                    simulate(data,cp,ac,2,[]);
                    verifyFail(testCase,'Expected a descriptive configuration error.')
                catch exception
                    verifyEqual(testCase,exception.identifier,'Cascades:UnmergedZonesUnsupported')
                    verifyEqual(testCase,exception.message, ...
                        'Zonal control requires a positive zoneCoeff (recommended: 10, i.e. 10%).')
                end
            end
        end
    end
end

function testACFailedPowerFlowPolicy(testCase)
    data = MPTool.ensureBranchColumns(loadcase('case9'));
    options = mpoption('verbose',0,'out.all',0,'pf.nr.max_it',0,'exp.use_legacy_core',1);
    initial = MPTool.runPF(data,options);
    assertFalse(testCase,logical(initial.success))
    for policy = [1 2]
        [corrected,last] = corrACPF(data,initial,3,policy,options,options,1,[],0,3,4,2,3,9,10);
        % With zero Newton iterations, case9's charging mismatch remains
        % even after all load is shed. Neither policy may claim convergence.
        verifyFalse(testCase,logical(last.success))
        if policy == 1
            verifyEqual(testCase,corrected,last)
        else
            verifyEqual(testCase,corrected.bus(:,3:4),zeros(9,2))
            verifyEqual(testCase,corrected.branch(:,14:17),zeros(9,4))
        end
    end
end

function testACPowerFlowRecovery(testCase)
    data = MPTool.ensureBranchColumns(loadcase('case9'));
    data.bus(:,3:4) = 5*data.bus(:,3:4);
    data.gen(:,2) = 5*data.gen(:,2);
    options = mpoption('verbose',0,'out.all',0,'exp.use_legacy_core',1);
    initial = MPTool.runPF(data,options);
    assertFalse(testCase,logical(initial.success))
    [corrected,last] = corrACPF(data,initial,3,2,options,options,1,[],0,3,4,2,3,9,10);
    verifyTrue(testCase,logical(last.success))
    ratio = corrected.bus(5,3)/data.bus(5,3);
    verifyGreaterThan(testCase,ratio,0)
    verifyLessThan(testCase,ratio,1)
    verifyEqual(testCase,corrected.bus(:,3:4),ratio*data.bus(:,3:4),'AbsTol',1e-8)
    % Independently form nodal complex-power residuals from Ybus and V.
    internal = ext2int(corrected);
    Y = makeYbus(internal);
    V = internal.bus(:,8).*exp(1i*pi/180*internal.bus(:,9));
    injection = accumarray(internal.gen(:,1),internal.gen(:,2)+1i*internal.gen(:,3), ...
        [size(internal.bus,1) 1]) - internal.bus(:,3)-1i*internal.bus(:,4);
    verifyLessThan(testCase,max(abs(internal.baseMVA*V.*conj(Y*V)-injection)),1e-4)
end

function testOverloadThresholds(testCase)
    [data,~] = fixture(testCase,false,[40;40]);
    data.branch(:,6) = 100;
    data.branch(:,14:17) = [100 0 -100 0;100.002 0 -100.002 0;150 0 -150 0];
    data.adjustedRating = data.branch;
    for check = {@overloadCheckAC,@overloadCheckDC}
        verifyEqual(testCase,check{1}(data,0,1,0,0,6),[2;3])
        verifyEqual(testCase,check{1}(data,0,2,0,0,6),3)
    end
end

function testACUndervoltageShedding(testCase)
    % For a lossless two-bus feeder, source V=1 and load Q=0:
    % Vload^2 = (1 + sqrt(1 - 4*(X*Ppu)^2))/2.
    % With one X=0.4 feeder, 80 and 60 MW are below 0.97 pu;
    % 40 MW is above it. The 25% UVLS steps therefore shed exactly 40 MW.
    voltage = @(p) sqrt((1+sqrt(1-4*(0.4*p/100).^2))/2);
    assertLessThan(testCase,voltage(80),0.97)
    assertLessThan(testCase,voltage(60),0.97)
    assertGreaterThan(testCase,voltage(40),0.97)
    for residual = [false true]
        for ac = [false true]
            [data,cp] = fixture(testCase,ac,[80;0],true);
            cp.useResidualDNS = residual;
            data.branch(:,4) = 0.4; data.branch(:,6:8) = 1000;
            data.bus(2,13) = 0.97;
            options = mpoption('verbose',0,'out.all',0,'exp.use_legacy_core',1);
            if ac, data = MPTool.runPF(data,options); else, data = MPTool.runDcPF(data,options); end
            assertTrue(testCase,logical(data.success))
            data.powerOutputDI = data.gen(:,2); data.adjustedRating = data.branch;
            output = simulate(data,cp,ac,1,[]);
            verifyEqual(testCase,output.dnsMwBus,[0;40*ac],'AbsTol',1e-6)
            verifyEqual(testCase,output.numLineTripped,[1;0])
            if ac, verifyEqual(testCase,output.underVoltage,[0;1]), end
        end
    end
end

function output = simulate(data,cp,ac,branches,generators)
    if ac, run = @cfsAC; else, run = @cfsDC; end
    evalc('output = run(data,cp,{branches},{generators},cell(2,1),1);');
end

function testDemandRecordingPreservesPhysics(testCase)
    for ac = [false true]
        for method = 1:3
            [data,cp] = fixture(testCase,ac,[40;40]);
            cp.fcMethod=method; cp.zoneCoeff=10; cp.reservIn=1;
            data.reserves=struct('Rtwo_pos',[20;20],'Rtwo_neg',[20;20], ...
                'Rthr_pos',[0;0],'Rthr_neg',[0;0]);
            a=simulate(data,cp,ac,[],1);
            cp.recordReserveDemand=false;
            b=simulate(data,cp,ac,[],1);
            verifyEqual(testCase,rmfield(a,'reserveDemand'),rmfield(b,'reserveDemand'));
            if method==1
                verifyEqual(testCase,a.reserveDemand{1}.peakMW,[40 0 20 0 20 0],'AbsTol',1e-6);
                % UFLS reduces demand before the controller sees it. The
                % original 40 MW requirement must still be observed.
                cp.recordReserveDemand=true; cp.S_area=25;
                shed=simulate(data,cp,ac,[],1);
                verifyEqual(testCase,shed.reserveDemand{1}.peakMW(1),40,'AbsTol',1e-6);
                verifyGreaterThan(testCase,sum(shed.dnsMwBus),0);
            end
        end
    end
end

function [data,cp] = fixture(testCase,ac,generation,parallel)
    if nargin < 4, parallel = false; end
    data.version = '2'; data.baseMVA = 100;
    data.bus = zeros(4,13);
    data.bus(:,1) = [10;20;30;40];
    data.bus(:,2) = [3;1;2;1];
    data.bus(:,3) = [0;40;0;40];
    data.bus(:,7) = 1; data.bus(:,8) = 1;
    data.bus(:,10) = 110; data.bus(:,11) = [1;1;2;2];
    data.bus(:,12) = 1.1; data.bus(:,13) = 0.9;
    data.gen = zeros(2,35);
    data.gen(:,1) = [10;30]; data.gen(:,2) = generation;
    data.gen(:,4:5) = repmat([1000 -1000],2,1);
    data.gen(:,6) = 1; data.gen(:,7) = 100;
    data.gen(:,8:9) = repmat([1 200],2,1);
    data.gen(:,26) = 1; data.gen(:,27:28) = 100;
    data.branch = zeros(3,13);
    data.branch(:,1:2) = [10 20;20 30;30 40];
    data.branch(:,4) = 0.02; data.branch(:,6:8) = 1000;
    data.branch(:,11) = 1; data.branch(:,12) = -360; data.branch(:,13) = 360;
    if parallel
        data.bus = data.bus(1:2,:); data.bus(2,3) = 80;
        data.gen = data.gen(1,:);
        data.branch = repmat(data.branch(1,:),2,1);
        data.branch(:,6:8) = 60;
    end
    data.gencost = repmat([2 0 0 2 1 0],size(data.gen,1),1);
    data = MPTool.ensureBranchColumns(data);
    options = mpoption('verbose',0,'out.all',0,'exp.use_legacy_core',1);
    if ac, data = MPTool.runPF(data,options); else, data = MPTool.runDcPF(data,options); end
    assertTrue(testCase,logical(data.success))
    data.hourlyDemandBus = data.bus(:,3); data.hourlyDemandBusQ = data.bus(:,4);
    data.powerOutputDI = data.gen(:,2); data.powerOutputND = [];
    data.reserves = []; data.disMethod = 'AC'; data.adjustedRating = data.branch;
    data.UFLStable = [1 1.5 0.9;1.5 2 0.8;2 2.5 0.7];
    cp = struct('legacyMatpower',1,'enforceQLims',0,'reservIn',0,'combReservs',0, ...
        'parall',0,'simHours',1,'rateType',6,'fcMethod',1,'f0',50, ...
        'S_area',1000,'D_coeff',0,'zoneCoeff',0,'ocMethod',1, ...
        'hidFail',0,'hidProb',0,'branTripType',0,'branFailMethod',1);
    cp.oltc.enable = 0;
end
