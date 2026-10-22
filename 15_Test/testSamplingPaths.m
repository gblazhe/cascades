function tests = testSamplingPaths
% Analytical checks for geographical, seasonal and probability-table paths.
    tests = functiontests(localfunctions);
end

function setupOnce(testCase)
    root = fileparts(fileparts(mfilename('fullpath')));
    oldPath = path; oldRng = rng;
    addTeardown(testCase,@() path(oldPath))
    addTeardown(testCase,@() rng(oldRng))
    for folder = {'08_Data_structures','09_Hours&contingencies'}
        addpath(genpath(fullfile(root,folder{1})))
    end
end

function testGeneratorSizeBounds(testCase)
    [~,data] = fixture;
    data.gen = repmat(data.gen(1,:),4,1);
    data.gen(:,9) = [100;101;300;301];
    [f,d] = setGeneratorProbabilityList(data.gen,0.7,0.07, ...
        [0.1;0.3],[0.01;0.03],[],[],[100;300],2,[]);
    verifyEqual(testCase,f,[0.1;0.3;0.3;0.7])
    verifyEqual(testCase,d,[0.01;0.03;0.03;0.07])
end

function testGeneratorSizeRowInputs(testCase)
    [~,data] = fixture;
    [f,d] = setGeneratorProbabilityList(data.gen,0.7,0.07, ...
        [0.1 0.3],[0.01 0.03],[],[],[100 300],2,[]);
    verifyEqual(testCase,f,[0.1;0.3])
    verifyEqual(testCase,d,[0.01;0.03])
end

function testGeneratorTypeFallback(testCase)
    [~,data] = fixture;
    data.gen = repmat(data.gen(1,:),4,1);
    data.gen(:,9) = [100;200;100;400];
    data.gen(:,35) = [11;15;3;11];
    [f,d] = setGeneratorProbabilityList(data.gen,0.7,0.07, ...
        [],[],[0.1 0.2;0.4 0.5;0.3 0.6], ...
        [0.01 0.02;0.04 0.05;0.03 0.06],[100;300],3,[1;11;2]);
    % Exact type 11, generic type 1, absent type, size outside table.
    verifyEqual(testCase,f,[0.4;0.2;0.7;0.7])
    verifyEqual(testCase,d,[0.04;0.02;0.07;0.07])
end

function testAmbiguousGeneratorFamily(testCase)
    [~,data] = fixture;
    data.gen = data.gen(1,:); data.gen(35) = 15;
    [f,d] = setGeneratorProbabilityList(data.gen,0.7,0.07, ...
        [],[],[0.1;0.2],[0.01;0.02],100,3,[11;12]);
    % No generic type 1 and no unique family match: configured averages.
    verifyEqual(testCase,[f d],[0.7 0.07])
end

function testBranchTypesAndReversedMapping(testCase)
    [~,data] = fixture;
    data.bus(:,11) = [1;1;2;2;2];
    data.branch(:,1:2) = [10 20;20 30;30 40;40 50];
    data.branch(:,MPTool.brch.TYPE) = 0;
    data.branch(3,9) = 1;
    data.branch(4,MPTool.brch.TYPE) = 1;
    probabilities = [0.1 0.2 0.3 0.4];
    p = setBranchProbabilityList(data.bus,data.branch,probabilities,[],1,11);
    verifyEqual(testCase,p,probabilities')
    specific = [20 10 0.05;40 30 0.08];
    p = setBranchProbabilityList(data.bus,data.branch,probabilities,specific,2,11);
    verifyEqual(testCase,p,[0.05;0.2;0.08;0.4])
    p = setBranchProbabilityList(data.bus,data.branch,probabilities,specific,3,11);
    verifyEqual(testCase,p,[0.15;0.2;0.38;0.4],'AbsTol',1e-12)
end

function testNoEligibleBranch(testCase)
    [cp,data] = fixture; cp.contGenSel = 0;
    cp.bfp = 0;
    verifyError(testCase,@() sample(cp,data),'Cascades:NoEligibleContingency')
    cp.bfp = 1; data.branch(:,11) = 0;
    verifyError(testCase,@() sample(cp,data),'Cascades:NoEligibleContingency')
end

function testNoEligibleGenerator(testCase)
    [cp,data] = fixture; cp.contBranchSel = 0;
    cp.gfp = 0; cp.gfpDer = 1; cp.contGenSelDer = 0;
    verifyError(testCase,@() sample(cp,data),'Cascades:NoEligibleContingency')
    cp.gfp = 1; data.gen(:,8) = 0;
    verifyError(testCase,@() sample(cp,data),'Cascades:NoEligibleContingency')
end

function testNoEligibleCombined(testCase)
    [cp,data] = fixture; cp.bfp = 0; cp.gfp = 0;
    verifyError(testCase,@() sample(cp,data),'Cascades:NoEligibleContingency')
end

function testCombinedGeneratorRemainsEligible(testCase)
    [cp,data] = fixture; cp.bfp = 0; cp.gfp = 1;
    [b,g,~] = sample(cp,data);
    verifyTrue(testCase,all(cellfun(@isempty,b{1})))
    verifyEqual(testCase,g{1},repmat({[1;2]},1,cp.nC))
end

function testDeratingOnlyRemainsEligible(testCase)
    [cp,data] = fixture; cp.bfp = 0; cp.gfp = 0;
    cp.gfpDer = 1; cp.contGenSelDer = 1;
    [b,g,d] = sample(cp,data);
    verifyTrue(testCase,all(cellfun(@isempty,[b{1} g{1}])))
    verifyEqual(testCase,d{1}(1,:),repmat({[1;2]},1,cp.nC))
end

function testGeographicalOfflineBranches(testCase)
    [cp,data] = fixture; cp.contGeog = 1; cp.bfp = 1; cp.nC = 40;
    data.branch(4,11) = 0;
    for genSelection = [0 1]
        cp.contGenSel = genSelection;
        rng(12,'twister')
        [b,~,~] = sample(cp,data);
        for k = 1:cp.nC
            verifyEqual(testCase,sort(b{1}{k}),[1;2;3])
        end
    end
end

function testGeographicalZoneFilter(testCase)
    [cp,data] = fixture; cp.contGeog = 1; cp.bfp = 1; cp.nC = 30;
    data.bus(:,11) = [1;2;2;1;1]; cp.contZone = 2;
    for genSelection = [0 1]
        cp.contGenSel = genSelection;
        rng(15,'twister')
        [b,~,~] = sample(cp,data);
        for k = 1:cp.nC
            verifyEqual(testCase,sort(b{1}{k}),[1;2])
        end
    end
end

function testGeographicalExhaustion(testCase)
    [cp,data] = fixture; cp.contGeog = 1; cp.bfp = 1; cp.nC = 1;
    data.branch = data.branch(1:2,:);
    data.branch(:,1:2) = [10 20;30 40];
    for genSelection = [0 1]
        cp.contGenSel = genSelection;
        verifyError(testCase,@() sample(cp,data),'Cascades:GeographicalContingencyUnavailable')
    end
end

function testSeasonalCalendarDayPeaks(testCase)
    [cp,data] = fixture; data.hourlyDemandBus = 1:8760;
    [h,n] = simulHours(data,cp,4,8);
    % Increasing demand: last and penultimate actual calendar-day maxima.
    verifyEqual(testCase,h,[8760 8736 3612 3600 5820 5808 8004 7992])
    verifyEqual(testCase,n,8)
    verifyEqual(testCase,numel(unique(ceil(h/24))),8)
end

function testSeasonalMixedSelection(testCase)
    [cp,data] = fixture; data.hourlyDemandBus = 1:8760;
    rng(31,'twister')
    [h,n] = simulHours(data,cp,5,16);
    verifyEqual(testCase,n,16)
    verifyEqual(testCase,numel(unique(h)),16)
    expected = [8760 8736 3612 3600 5820 5808 8004 7992];
    verifyTrue(testCase,all(ismember(expected,h)))
    verifyEqual(testCase,[sum(h>=8005|h<=1404),sum(h>=1405&h<=3612), ...
        sum(h>=3613&h<=5820),sum(h>=5821&h<=8004)],[4 4 4 4])
end

function testInsufficientDistinctSeasonalLoads(testCase)
    [cp,data] = fixture; data.hourlyDemandBus = ones(1,8760);
    for method = [4 5]
        verifyError(testCase,@() simulHours(data,cp,method,16), ...
            'Cascades:InsufficientSeasonalLoads')
    end
end

function testSeasonalRemainderAndRepeatability(testCase)
    [cp,data] = fixture; data.hourlyDemandBus = 1:8760;
    for method = [4 5]
        rng(11,'twister'); [h,n] = simulHours(data,cp,method,11);
        rng(11,'twister'); [h2,n2] = simulHours(data,cp,method,11);
        verifyEqual(testCase,{h,n},{h2,n2})
        verifyEqual(testCase,numel(h),11)
        verifyEqual(testCase,numel(unique(h)),11)
        verifyTrue(testCase,all(h>=1 & h<=8760))
    end
end

function testSeasonalRandomDrawsStayInSeason(testCase)
    [cp,data] = fixture; data.hourlyDemandBus = 1:8760;
    for seed = 1:10
        rng(seed,'twister')
        h = simulHours(data,cp,5,160);
        verifyEqual(testCase,numel(unique(h)),160)
        verifyEqual(testCase,[sum(h>=8005|h<=1404),sum(h>=1405&h<=3612), ...
            sum(h>=3613&h<=5820),sum(h>=5821&h<=8004)],[40 40 40 40])
    end
end

function testLargerGeographicalNetworks(testCase)
    [cp,~] = fixture; cp.contGenSel = 0; cp.contGeog = 1; cp.nC = 40;
    cp.bfp = 0.04;
    for name = {'case39','case118'}
        data = loadcase(name{1});
        pmax = data.gen(:,9);
        expected = 0.07*ones(size(pmax));
        expected(pmax<=1000) = 0.03;
        expected(pmax<=300) = 0.02;
        expected(pmax<=100) = 0.01;
        [f,d] = setGeneratorProbabilityList(data.gen,0.07,0.007, ...
            [0.01;0.02;0.03],[0.001;0.002;0.003],[],[],[100;300;1000],2,[]);
        verifyEqual(testCase,f,expected)
        verifyEqual(testCase,d,expected/10,'AbsTol',1e-12)
        rng(33,'twister')
        [b,~,~] = sample(cp,data);
        for k = 1:cp.nC
            rows = b{1}{k};
            verifyEqual(testCase,numel(unique(rows)),numel(rows))
            verifyTrue(testCase,all(data.branch(rows,11)==1))
            % Connectivity from independent graph traversal of selected edges.
            endpoints = data.branch(rows,1:2);
            [~,~,mapped] = unique(endpoints);
            mapped = reshape(mapped,size(endpoints));
            groups = conncomp(graph(mapped(:,1),mapped(:,2)));
            verifyEqual(testCase,numel(unique(groups)),1)
        end
    end
end

function [b,g,d] = sample(cp,data)
    [b,g,d] = selectContingencies(cp,data.bus,data.branch,data.gen,cp.bfp);
end

function [cp,data] = fixture
    data.bus = zeros(5,13); data.bus(:,1) = (10:10:50)';
    data.bus(:,11) = 1;
    data.branch = zeros(4,13);
    data.branch(:,1:2) = [10 20;10 30;10 40;10 50];
    data.branch(:,11) = 1;
    data.gen = zeros(2,35); data.gen(:,1) = [10;30];
    data.gen(:,8:9) = [1 100;1 200];
    cp = struct('nC',10,'nH',1,'contSel',1,'contBranchSel',1, ...
        'contGenSel',1,'contGenSelDer',0,'contZone',[],'zones',1, ...
        'contGeog',0,'failBranchParams',[],'failGenParams',[], ...
        'bfp',0.5,'gfp',0.5,'gfpDer',0);
end
