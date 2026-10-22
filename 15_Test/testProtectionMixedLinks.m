function tests = testProtectionMixedLinks
% Seeded protection and mixed AC/HVDC checks using real MATPOWER solves.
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

function setup(testCase)
    originalRng = rng;
    addTeardown(testCase,@() rng(originalRng))
end

function testSeededOverloadSelection(testCase)
    data.branch = zeros(4,50);
    data.branch(:,1:2) = [10 20;20 30;30 40;40 50];
    data.branch(:,11) = 1;
    data.branch(:,6) = 100;
    data.branch(:,14) = [100;110;125;140];
    data.adjustedRating = data.branch;
    for model = [1 2]
        % Independent probabilities at 110%, 125%, 140% loading.
        if model == 1, p = [0.2;0.5;0.8];
        else, p = 0.05*([20^0.2; sqrt(20); 20^0.8]-1); end
        rng(37,'twister'); expected = find(rand(3,1)<p)+1;
        for check = {@overloadCheckAC,@overloadCheckDC}
            rng(37,'twister');
            verifyEqual(testCase,check{1}(data,model,1,0,0,6),expected)
        end
    end
end

function testDisconnectedBranchesCannotTrip(testCase)
    data.branch = zeros(2,50);
    data.branch(:,1:2) = [10 20;20 30];
    data.branch(:,11) = [0;1];
    data.branch(:,6) = 100;
    data.branch(:,14) = [1000;120];
    data.adjustedRating = data.branch;
    for check = {@overloadCheckAC,@overloadCheckDC}
        for method = [1 2]
            verifyEqual(testCase,check{1}(data,0,method,0,0,6),2)
        end
        rng(5,'twister');
        trips = check{1}(data,1,1,0,0,6);
        verifyFalse(testCase,any(trips==1))
    end
end

function testHiddenFailureNeighbours(testCase)
    branch = zeros(4,50);
    branch(:,1:2) = [10 20;20 30;20 40;50 60];
    branch(:,11) = [1;1;0;1];
    verifyEqual(testCase,hidFailMod(1,branch,0),1)
    verifyEqual(testCase,hidFailMod(1,branch,1),[1;2])
    verifyEmpty(testCase,hidFailMod([],branch,1))
end

function testOneProtectionDrawPerStage(testCase)
    % Three parallel feeders supply 80 MW. After feeder 1 is lost the two
    % survivors carry 40 MW each, at 125% of their 32 MVA rating. Compare
    % every outage stage with an independent two-bus calculation and RNG.
    for ac = [false true]
        [data,cp] = fixture(testCase,ac,false);
        cp.branTripType = 1;
        data.branch(:,6:8) = 32;
        data.adjustedRating = data.branch;
        for seed = 0:7
            rng(seed,'twister');
            remaining = [2;3]; expected = {1};
            while ~isempty(remaining)
                p = 80/numel(remaining);
                q = ac*100/0.02*(1-sqrt(1-4*(0.02*p/100)^2))/2;
                probability = (100*hypot(p,q)/32-100)/50;
                trips = remaining(rand(numel(remaining),1)<probability);
                if isempty(trips), break, end
                expected{end+1} = trips;
                remaining = setdiff(remaining,trips);
            end
            rng(seed,'twister');
            output = simulate(data,cp,ac,1);
            actual = output.stageTotal.outage{1};
            verifyEqual(testCase,actual(:),expected(:),sprintf('AC=%d seed=%d',ac,seed))
            verifyEqual(testCase,sum(output.dnsMwBus),80*isempty(remaining),'AbsTol',1e-5)
            % Regardless of the sampled first trip, losing either survivor
            % puts the last feeder above 150%; all load must then be lost.
            if numel(actual)>1
                verifyEqual(testCase,sum(output.dnsMwBus),80,'AbsTol',1e-5)
            end
        end
    end
end

function testMixedPowerFlowAndLosses(testCase)
    % Converter transfers 40 MW with losses 2 + 0.05*40 = 4 MW.
    % The lossless AC feeder supplies 44 MW, the generator supplies 84 MW.
    for ac = [false true]
        [data,~] = fixture(testCase,ac,true);
        dc = data.branch(:,24)==1;
        verifyEqual(testCase,data.branch(dc,[14 16]),[40 36],'AbsTol',1e-6)
        verifyEqual(testCase,data.branch(~dc,14),44,'AbsTol',1e-6)
        verifyEqual(testCase,data.gen(:,2),84,'AbsTol',1e-6)
        if ac
            verifyEqual(testCase,calLoss(data,3,14,16,0),4,'AbsTol',1e-6)
            verifyEqual(testCase,calLoss(data,3,14,16,1),0)
            [slack,ignoreLosses] = fixSlack(data,2,3,14,16,9,1,2,1,26);
            verifyEqual(testCase,ignoreLosses,0)
            verifyEqual(testCase,slack.gen(:,2),84,'AbsTol',1e-6)
        end
        again = solve(data,ac);
        verifyTrue(testCase,logical(again.success))
        verifyEqual(testCase,again.branch(:,[1 2 11 14 16 22:24]), ...
            data.branch(:,[1 2 11 14 16 22:24]),'AbsTol',1e-6)
        % The converter can be disconnected without adding/removing generators.
        data.branch(dc,11) = 0;
        off = solve(data,ac);
        verifyTrue(testCase,logical(off.success))
        verifyEqual(testCase,off.branch(dc,14:17),zeros(1,4),'AbsTol',1e-6)
        verifyEqual(testCase,off.gen(:,2),80,'AbsTol',1e-6)
    end
end

function testACIslandAfterConverterRemoval(testCase)
    % A separated AC island inherits the parent's fields but no DC branch.
    for ac = [false true]
        [data,~] = fixture(testCase,ac,true);
        data.branch = data.branch(data.branch(:,24)==0,:);
        result = solve(data,ac);
        verifyTrue(testCase,logical(result.success))
        verifyEqual(testCase,result.gen(:,2),80,'AbsTol',1e-6)
    end
end

function testHiddenFailureCascade(testCase)
    % An overloaded survivor trips its healthy parallel neighbour with p=1.
    % The initiating outage must not be reported a second time.
    for ac = [false true]
        [data,cp] = fixture(testCase,ac,false);
        cp.hidFail = 1; cp.hidProb = 1;
        data.branch(2,6:8) = 30;
        data.adjustedRating = data.branch;
        output = simulate(data,cp,ac,1);
        verifyEqual(testCase,output.stageTotal.outage{1}(:),{1;[2;3]})
        verifyEqual(testCase,sum(output.dnsMwBus),80,'AbsTol',1e-6)
    end
end

function testMixedOptimalPowerFlow(testCase)
    % Fix converter transfer so the OPF has the same analytical solution as PF.
    for ac = [false true]
        [data,~] = fixture(testCase,ac,true);
        dc = data.branch(:,24)==1;
        data.branch(dc,27:28) = 40;
        options = mpoption('verbose',0,'out.all',0,'exp.use_legacy_core',1, ...
            'opf.ac.solver','MIPS','opf.dc.solver','MIPS');
        if ac, result = MPTool.runOPF(data,options);
        else, result = MPTool.runDcOPF(data,options); end
        verifyTrue(testCase,logical(result.success))
        verifyEqual(testCase,result.gen(:,2),84,'AbsTol',1e-4)
        verifyEqual(testCase,result.branch(dc,[14 16]),[40 36],'AbsTol',1e-4)
        verifyEqual(testCase,result.branch(dc,22:24),[7 123 1])
    end
end

function testLosslessConverterHasNoEstimatedLoss(testCase)
    data.branch = zeros(1,50);
    data.branch([11 14 16 24]) = [1 40 40 1];
    data.bus = [1 1 80]; data.disMethod = 'AC';
    verifyEqual(testCase,calLoss(data,3,14,16,0),0)
end

function testConverterLossReserveAccounting(testCase)
    [data,~] = fixture(testCase,false,true);
    data.gen(:,2) = 80; data.gen(:,29:32) = [10 20 0 0];
    data.genDI = data.gen; data.genND = zeros(0,35);
    opt = mpoption('verbose',0,'out.all',0,'exp.use_legacy_core',1);
    [out,dns,used] = frequencyControlDC(data,[],0,0,1,[],1,1,opt, ...
        0,0,0.1,0,100,1,1,3,2,3,9,10,8,29,30,31,32,27,28,11,14,16,6,26,11);
    % Demand 80 + converter loss 4 requires exactly 4 MW procured reserve.
    verifyEqual(testCase,out.gen(:,2),84,'AbsTol',1e-7)
    verifyEqual(testCase,out.gen(:,29),6,'AbsTol',1e-7)
    verifyEqual(testCase,used,4,'AbsTol',1e-7)
    verifyEqual(testCase,dns,0)
    % Converter losses alone can cross the UFLS boundary: 4/3 > 1 Hz.
    [shed,black] = performUFLS(data,0,3,1,0,2,3,3,26,11);
    verifyEqual(testCase,shed.bus(:,3),[0;72],'AbsTol',1e-7)
    verifyEqual(testCase,black,0)
    % After the converter trips its stale setpoints must not count as losses.
    data.branch(data.branch(:,24)==1,11) = 0;
    [out,~,used] = frequencyControlDC(data,[],0,0,1,[],1,1,opt, ...
        0,0,0.1,0,100,1,1,3,2,3,9,10,8,29,30,31,32,27,28,11,14,16,6,26,11);
    verifyEqual(testCase,out.gen(:,2),80,'AbsTol',1e-7)
    verifyEqual(testCase,used,0)
end

function testConverterTieLossAccounting(testCase)
    % Two two-bus zones: A exports 40, B receives 36. Attribute the 4 MW
    % converter loss to B, using the existing importing-zone convention.
    [data,~] = fixture(testCase,false,true);
    data.bus = [data.bus;data.bus];
    data.bus(:,1) = [10;20;30;40]; data.bus(:,11) = [1;1;2;2];
    data.gen = [data.gen;data.gen];
    data.gencost = [data.gencost;data.gencost];
    data.gen(:,1:2) = [10 120;30 44];
    data.genDI = data.gen; data.genND = zeros(0,35);
    ac = data.branch(data.branch(:,24)==0,:);
    dc = data.branch(data.branch(:,24)==1,:);
    data.branch = [ac;ac;dc];
    data.branch(:,1:2) = [10 20;30 40;10 30];
    data.branch(1:2,14:17) = repmat([80 0 -80 0],2,1);
    for mode = [1 2]
        [out,zones,buses,~,losses] = identifyZones(data,2,0.1,mode,2,3,14,16,11,11,1);
        verifyEqual(testCase,zones(:,2),[-40;40],'AbsTol',1e-7)
        verifyEqual(testCase,losses(:,2),[0;4],'AbsTol',1e-7)
        verifyEqual(testCase,buses.tieLines(3,[14 16 end]),[40 -36 4],'AbsTol',1e-7)
        verifyEqual(testCase,out.branch,data.branch)
        if mode == 2
            % Retain the scheduled transfer while B covers 10 MW extra load.
            data.gen(:,29:32) = repmat([20 20 0 0],2,1);
            data.genDI = data.gen;
            increased = data; increased.bus(4,3) = increased.bus(4,3)+10;
            opt = mpoption('verbose',0,'out.all',0,'exp.use_legacy_core',1);
            for method = [2 3]
                [balanced,dns,used] = frequencyControlDC(increased,buses,0,0,1,zones,method,1,opt, ...
                    0,0,0.1,0,100,1,1,3,2,3,9,10,8,29,30,31,32,27,28,11,14,16,6,26,11);
                verifyEqual(testCase,balanced.gen(:,2),[120;54],'AbsTol',1e-7)
                verifyEqual(testCase,balanced.gen(:,29),[20;10],'AbsTol',1e-7)
                verifyEqual(testCase,used,10,'AbsTol',1e-7)
                verifyEqual(testCase,dns,0)
            end
        end
    end
end

function testConverterLimitDirections(testCase)
    [data,~] = fixture(testCase,false,true);
    dc = find(data.branch(:,24)==1);
    data.branch(dc,[27:32]) = [-60 60 -20 20 -30 30];
    data.adjustedRating = data.branch;
    % Each active/reactive converter bound must independently cause a trip.
    for violation = [14 -61;14 61;15 -21;15 21;17 -31;17 31]'
        trial = data;
        trial.branch(dc,[14:17]) = 0;
        trial.branch(dc,violation(1)) = violation(2);
        for check = {@overloadCheckAC,@overloadCheckDC}
            verifyEqual(testCase,check{1}(trial,0,1,0,0,6),dc)
        end
    end
    data.branch(dc,14:17) = [-60 -20 -60 30];
    verifyEmpty(testCase,overloadCheckAC(data,0,1,0,0,6))
end

function testMixedCascadeOutageIdentity(testCase)
    % Losing the DC link shifts its delivered 36 MW onto the AC feeder.
    % An AC rating of 60 MVA then trips it; all 80 MW demand is isolated.
    for ac = [false true]
        [data,cp] = fixture(testCase,ac,true);
        data.branch(data.branch(:,24)==0,6:8) = 60;
        data.adjustedRating = data.branch;
        dc = find(data.branch(:,24)==1);
        output = simulate(data,cp,ac,dc);
        verifyEqual(testCase,output.numLineTripped,ones(2,1))
        verifyEqual(testCase,sum(output.dnsMwBus),80,'AbsTol',1e-6)
        verifyEqual(testCase,output.stageTotal.outage{1}{1},dc)
        verifyEqual(testCase,output.stageTotal.outage{1}{2},find(data.branch(:,24)==0))
    end
end

function testLargerMixedNetworks(testCase)
    % Synthetic converter and ratings exercise integration, not calibration.
    for name = {'case39','case118'}
        for ac = [false true]
            [~,cp] = fixture(testCase,ac,false);
            data = MPTool.ensureBranchColumns(loadcase(name{1}));
            dc = zeros(1,50);
            dc([1 2 11 14 16 22:34]) = ...
                [data.bus(1,1) data.bus(end,1) 1 10 9 7 123 1 1 1 0 50 -1000 1000 -1000 1000 1 0];
            data.branch = [data.branch;dc];
            data = solve(data,ac);
            assertTrue(testCase,logical(data.success))
            if ac
                % Nodal power balance supplies an independent total-loss oracle.
                verifyEqual(testCase,calLoss(data,3,14,16,0), ...
                    sum(data.gen(:,2))-sum(data.bus(:,3)),'AbsTol',1e-4)
            end
            isDc = data.branch(:,24)==1;
            flow = max(hypot(data.branch(:,14),data.branch(:,15)), ...
                hypot(data.branch(:,16),data.branch(:,17)));
            data.branch(~isDc,6:8) = repmat(max(100,1.2*flow(~isDc)),1,3);
            data.gen(:,35) = 0; data.gen(:,26) = 1; data.gen(:,27:28) = 100;
            data.hourlyDemandBus = data.bus(:,3); data.hourlyDemandBusQ = data.bus(:,4);
            data.powerOutputDI = data.gen(:,2); data.powerOutputND = [];
            data.reserves = []; data.disMethod = 'AC'; data.adjustedRating = data.branch;
            data.UFLStable = [1 1.5 0.9;1.5 2 0.8;2 2.5 0.7];
            cp.zoneCoeff = 10; cp.hidFail = 1; cp.hidProb = 0.2;
            for model = [1 2]
                cp.branTripType = model;
                rng(81,'twister'); first = simulate(data,cp,ac,[1;find(isDc)]);
                rng(81,'twister'); again = simulate(data,cp,ac,[1;find(isDc)]);
                verifyEqual(testCase,again.dnsMwBus,first.dnsMwBus)
                verifyEqual(testCase,again.stageTotal.outage,first.stageTotal.outage)
                verifyTrue(testCase,all(isfinite(first.dnsMwBus(:))))
                verifyGreaterThanOrEqual(testCase,min(first.dnsMwBus(:)),-1e-6)
                verifyLessThanOrEqual(testCase,sum(first.dnsMwBus),sum(data.bus(:,3))+1e-5)
                stages = first.stageTotal.outage{1};
                tripped = vertcat(stages{:});
                verifyEqual(testCase,numel(tripped),numel(unique(tripped)))
                verifyLessThanOrEqual(testCase,numel(stages),size(data.branch,1)+1)
            end
        end
    end
end

function [data,cp] = fixture(testCase,ac,mixed)
    data.version = '2'; data.baseMVA = 100;
    data.bus = [10 3 0 0 0 0 1 1 0 110 1 1.1 0.9; ...
                20 1 80 0 0 0 1 1 0 110 1 1.1 0.9];
    data.gen = zeros(1,35);
    data.gen(1,1:10) = [10 80 0 1000 -1000 1 100 1 200 0];
    data.gen(26:28) = [1 100 100];
    data.gencost = [2 0 0 2 1 0];
    data.branch = zeros(3,50);
    data.branch(:,1:2) = repmat([10 20],3,1);
    data.branch(:,4) = 0.02; data.branch(:,6:8) = 1000;
    data.branch(:,11) = 1; data.branch(:,12) = -360; data.branch(:,13) = 360;
    if mixed
        data.branch = data.branch(1:2,:);
        data.branch(2,:) = 0;
        data.branch(2,[1 2 11 14 16 22:34]) = ...
            [10 20 1 40 36 7 123 1 1 1 0 60 -100 100 -100 100 2 0.05];
    end
    data = solve(data,ac);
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

function output = simulate(data,cp,ac,branches)
    if ac, run = @cfsAC; else, run = @cfsDC; end
    evalc('output = run(data,cp,{branches},{[]},cell(2,1),1);');
end

function data = solve(data,ac)
    options = mpoption('verbose',0,'out.all',0,'exp.use_legacy_core',1);
    if ac, data = MPTool.runPF(data,options); else, data = MPTool.runDcPF(data,options); end
end
