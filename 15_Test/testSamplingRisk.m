function tests = testSamplingRisk
% Sampling checks with explicit distributions and analytical risk measures.
    tests = functiontests(localfunctions);
end

function setupOnce(testCase)
    root = fileparts(fileparts(mfilename('fullpath')));
    oldPath = path;
    oldRng = rng;
    addTeardown(testCase,@() path(oldPath))
    addTeardown(testCase,@() rng(oldRng))
    for folder = {'08_Data_structures','09_Hours&contingencies', ...
            '11_Post_processing','12_Function_difference','14_Support_functions'}
        addpath(genpath(fullfile(root,folder{1})))
    end
end

function testGeneratorOnlyDeratingCDF(testCase)
    [cp,data] = fixture;
    cp.contBranchSel = 0;
    checkDeratingCDF(testCase,cp,data)
end

function testCombinedDeratingCDF(testCase)
    [cp,data] = fixture;
    checkDeratingCDF(testCase,cp,data)
end

function checkDeratingCDF(testCase,cp,data)
    % Workbook inputs are columns. Two generators, three derating levels.
    cp.contGenSel = 2;
    cp.contGenSelDer = 1;
    cp.failGenParams = struct('genSizes',1000,'failProbBySize',0, ...
        'derProbBySize',1,'derPDF',[0.2;0.7;1],'derStates',[0.25;0.5;0.75]);
    cp.gfp = 0;
    cp.nC = 2000;
    rng(41,'twister')
    [~,g,d] = selectContingencies(cp,data.bus,data.branch,data.gen,cp.bfp);
    verifyTrue(testCase,all(cellfun(@isempty,g{1})))
    for k = 1:cp.nC
        assertEqual(testCase,d{1}{1,k},[1;2])
        assertEqual(testCase,numel(d{1}{2,k}),2)
    end
    levels = cell2mat(d{1}(2,:));
    frequencies = arrayfun(@(v) mean(levels(:)==v),[0.25 0.5 0.75]);
    verifyEqual(testCase,frequencies,[0.2 0.5 0.3],'AbsTol',0.035)
end

function testConditionalBranchDistribution(testCase)
    [cp,data] = fixture;
    cp.nC = 12000;
    cp.contGenSel = 0;
    cp.bfp = 0.5;
    rng(17,'twister')
    [b,~,~] = selectContingencies(cp,data.bus,data.branch,data.gen,cp.bfp);
    % Two independent p=1/2 branches; condition on at least one failure.
    % {1}, {2}, {1,2} each have probability (1/4)/(3/4) = 1/3.
    labels = cellfun(@(x) sum(2.^(x-1)),b{1});
    frequencies = arrayfun(@(v) mean(labels==v),1:3);
    verifyEqual(testCase,frequencies,ones(1,3)/3,'AbsTol',0.02)
end

function testGeneratorStatesAreExclusive(testCase)
    [cp,data] = fixture;
    cp.nC = 10000;
    cp.contBranchSel = 0;
    cp.contGenSelDer = 1;
    cp.gfp = 0.2;
    cp.gfpDer = 0.3;
    data.gen = data.gen(1,:);
    rng(19,'twister')
    [~,g,d] = selectContingencies(cp,data.bus,data.branch,data.gen,cp.bfp);
    failed = ~cellfun(@isempty,g{1});
    derated = ~cellfun(@isempty,d{1}(1,:));
    verifyTrue(testCase,all(xor(failed,derated)))
    % Conditioning on failure or derating: 0.2/(0.2+0.3) = 0.4.
    verifyEqual(testCase,mean(failed),0.4,'AbsTol',0.025)
    levels = cell2mat(d{1}(2,:));
    verifyTrue(testCase,all(levels>=0.05 & levels<=0.95))
end

function testHourlyListsAndSeedRepeatability(testCase)
    [cp,data] = fixture;
    cp.nH = 3;
    cp.nC = 30;
    for selection = [1 2]
        cp.contSel = selection;
        rng(27,'twister')
        [b,g,d] = selectContingencies(cp,data.bus,data.branch,data.gen,cp.bfp);
        rng(27,'twister')
        [b2,g2,d2] = selectContingencies(cp,data.bus,data.branch,data.gen,cp.bfp);
        verifyEqual(testCase,{b,g,d},{b2,g2,d2})
        if selection == 1
            verifyEqual(testCase,b{1},b{3})
            verifyEqual(testCase,g{1},g{3})
        else
            verifyFalse(testCase,isequal({b{1},g{1}},{b{3},g{3}}))
        end
    end
end

function testOfflineComponentsExcluded(testCase)
    [cp,data] = fixture;
    data.branch(2,11) = 0;
    data.gen(2,8) = 0;
    cp.bfp = 1;
    cp.gfp = 1;
    cp.nC = 5;
    [b,g,~] = selectContingencies(cp,data.bus,data.branch,data.gen,cp.bfp);
    verifyEqual(testCase,b{1},repmat({1},1,5))
    verifyEqual(testCase,g{1},repmat({1},1,5))
end

function testHourSelection(testCase)
    [cp,data] = fixture;
    data.hourlyDemandBus = [10 20 20 5; -4 -2 -3 -1; 0 0 0 0];
    cp.zones = 1;
    [hours,count] = simulHours(data,cp,2,3);
    verifyEqual(testCase,hours,[2 3 1])
    verifyEqual(testCase,count,3)
    [hours,~] = simulHours(data,cp,3,3);
    verifyEqual(testCase,sum(max(data.hourlyDemandBus(:,hours),0),1),[20 10 5])
    rng(13,'twister')
    [hours,~] = simulHours(data,cp,1,10000);
    verifyEqual(testCase,mean(hours==1),0.25,'AbsTol',0.025)
end

function testDailyHoursPropagateToContingencies(testCase)
    [cp,data] = fixture;
    cp.hourSel = 6;
    cp.nH = 1;
    data.hourlyDemandBus = ones(3,72);
    out = selectHours(testCase,cp,data);
    verifyEqual(testCase,out.nH,3)
    verifyEqual(testCase,floor((out.simHours-1)/24),0:2)
    verifyEqual(testCase,numel(out.contBranchList),3)
    verifyEqual(testCase,numel(out.contGenList),3)
    verifyEqual(testCase,numel(out.contGenListDer),3)
end

function testLoadedHoursPropagateToContingencies(testCase)
    [cp,data] = fixture;
    cp.hourSel = 7;
    out = selectHours(testCase,cp,data,[2 5 8]);
    verifyEqual(testCase,out.simHours,[2 5 8])
    verifyEqual(testCase,out.nH,3)
    verifyEqual(testCase,numel(out.contBranchList),3)
end

function out = selectHours(testCase,cp,data,hours)
    scratch = tempname; mkdir(scratch)
    addTeardown(testCase,@() rmdir(scratch,'s'))
    cp.fPath = scratch;
    cp.selMethod = 0;
    cp.contType = 1;
    cp.symMod = 'DC';
    cp.comRef = [];
    cp.saveRef.HC = 0;
    cp.zones = [];
    cp.Ref = struct;
    if nargin == 4
        simHours = hours;
        contBranchList = {{1}}; contGenList = {{[]}}; contGenListDer = {{[];[]}};
        bfpList = [0.5;0.5]; gfpList = [0.5;0.5]; gdpList = [0;0];
        save(fullfile(scratch,'refHC.mat'),'simHours','contBranchList', ...
            'contGenList','contGenListDer','bfpList','gfpList','gdpList')
    end
    out = selectHC(data,cp);
end

function testRiskConsequenceOrientation(testCase)
    b = {{1,[1;2],2},{[1;2],[],1}};
    g = {{[],[],1},{1,[],[]}};
    d = {cell(2,3),cell(2,3)};
    values = [10 20 30 40 0 0];
    a = computeRisk(values',b,g,d,[0.1;0.2],0.3,0);
    actual = computeRisk(values,b,g,d,[0.1;0.2],0.3,0);
    verifyEqual(testCase,actual,a,'AbsTol',1e-12)
end

function testRiskProbabilityOrientation(testCase)
    b = {{[1;2],1}}; g = {{1,[]}}; d = {cell(2,2)};
    a = computeRisk([40;10],b,g,d,[0.1;0.2],0.3,0);
    actual = computeRisk([40;10],b,g,d,[0.1 0.2],0.3,0);
    verifyEqual(testCase,actual,a,'AbsTol',1e-12)
end

function testEmpiricalMeanAndFractionalTail(testCase)
    % Worst 1.5 of four outcomes: (30 + 0.5*10)/1.5 = 70/3.
    metrics = dnsDistributionMetrics([0 0 10 30],[0;0;5;15],0.625);
    verifyEqual(testCase,metrics.mean.reference,10)
    verifyEqual(testCase,metrics.mean.simulation,5)
    verifyEqual(testCase,metrics.cvar.reference,70/3,'AbsTol',1e-12)
    verifyEqual(testCase,metrics.cvar.simulation,35/3,'AbsTol',1e-12)
    verifyEqual(testCase,metrics.wasserstein.raw,5,'AbsTol',1e-12)
    verifyEqual(testCase,metrics.wasserstein.adverse,0,'AbsTol',1e-12)
end

function testDistinctScenarioRiskSum(testCase)
    b = {{1,[1;2],2},{[1;2],[],1}};
    g = {{[],[],1},{1,[],[]}};
    d = {cell(2,3),cell(2,3)};
    r = computeRisk([10 20 30 40 0 0],b,g,d,[0.1;0.2],0.3,0,[7 8]);
    % 10*.1 + 20*.1*.2 + 30*.2*.3 + 40*.1*.2*.3 = 3.44.
    verifyEqual(testCase,[r.totalRisk r.singleRisk r.doubleRisk r.tripleRisk], ...
        [3.44 1 2.2 0.24],'AbsTol',1e-12)
    verifyEqual(testCase,[r.singleEvents r.doubleEvents r.tripleEvents],[2 2 1])
    verifyEqual(testCase,[r.singleEvDNS r.doubleEvDNS r.tripleEvDNS],[1 2 1])
    verifyEqual(testCase,r.scenarioCount,6)
end

function testRepeatedScenariosAverageConsequences(testCase)
    b = {{1,1,1,1}}; g = {cell(1,4)}; d = {cell(2,4)};
    r = computeRisk([0 100 100 0],b,g,d,0.1,[],[],7);
    % Zero outcomes participate: .1 * mean([0 100 100 0]) = 5.
    verifyEqual(testCase,r.totalRisk,5,'AbsTol',1e-12)
    verifyEqual(testCase,r.singleRisk,5,'AbsTol',1e-12)
    verifyEqual(testCase,r.scenarioCount,1)
    verifyEqual(testCase,[r.singleEvents r.singleEvDNS],[4 2])
    duplicate = computeRisk(repmat([0 100 100 0],1,2), ...
        {repmat(b{1},1,2)},{cell(1,8)},{cell(2,8)},0.1,[],[],7);
    verifyEqual(testCase,duplicate.totalRisk,r.totalRisk)
end

function testScenarioIdentityIncludesOperatingHour(testCase)
    b = {{1},{1}}; g = {{[]},{[]}}; d = {cell(2,1),cell(2,1)};
    sameHour = computeRisk([100 200],b,g,d,0.1,[],[],[7 7]);
    differentHours = computeRisk([100 200],b,g,d,0.1,[],[],[7 8]);
    verifyEqual(testCase,sameHour.totalRisk,15,'AbsTol',1e-12)
    verifyEqual(testCase,sameHour.scenarioCount,1)
    verifyEqual(testCase,differentHours.totalRisk,30,'AbsTol',1e-12)
    verifyEqual(testCase,differentHours.scenarioCount,2)
end

function testScenarioOrderAndDeratingSeverity(testCase)
    b = {{[2;1],[1 2]}}; g = {{1,1}};
    d = {{2,2;0.25,0.75}};
    r = computeRisk([100 200],b,g,d,[0.1 0.2],[0.3 0],[0 0.4],7);
    % One failure/derating set. Severity is averaged under its sampled CDF.
    verifyEqual(testCase,r.totalRisk,0.1*0.2*0.3*0.4*150,'AbsTol',1e-12)
    verifyEqual(testCase,r.tripleRisk,r.totalRisk)
    verifyEqual(testCase,r.scenarioCount,1)
end

function testLegacyRiskReferenceNotCompared(testCase)
    r = computeRisk(100,{{1}},{{[]}},{cell(2,1)},0.1,[],[],7);
    ref = struct('Risk',r,'numC',1);
    delta = riskDifference(r,ref,1,1);
    verifyEqual(testCase,delta.totalRisk,0)
    if isfield(ref.Risk,'accounting'), ref.Risk = rmfield(ref.Risk,'accounting'); end
    verifyEmpty(testCase,riskDifference(r,ref,1,1))
end

function testLargerNetworkSampling(testCase)
    [cp,~] = fixture;
    cp.contGenSel = 2;
    cp.contGenSelDer = 1;
    cp.failGenParams = struct('genSizes',1e6,'failProbBySize',0.1, ...
        'derProbBySize',0.9,'derPDF',[0;0;1],'derStates',[0.25;0.5;0.75]);
    cp.nC = 50;
    for name = {'case39','case118'}
        data = loadcase(name{1});
        rng(91,'twister')
        for branchSelection = [0 1]
            cp.contBranchSel = branchSelection;
            [b,g,d] = selectContingencies(cp,data.bus,data.branch,data.gen,cp.bfp);
            verifyEqual(testCase,numel(b{1}),cp.nC)
            for k = 1:cp.nC
                verifyEmpty(testCase,intersect(g{1}{k},d{1}{1,k}))
                verifyEqual(testCase,sort([g{1}{k};d{1}{1,k}]),(1:size(data.gen,1))')
                verifyEqual(testCase,d{1}{2,k}(:),0.75*ones(size(d{1}{1,k})))
            end
        end
    end
end

function [cp,data] = fixture
    data.bus = zeros(3,13);
    data.bus(:,1) = [10;20;30];
    data.bus(:,11) = 1;
    data.branch = zeros(2,13);
    data.branch(:,1:2) = [10 20;20 30];
    data.branch(:,11) = 1;
    data.gen = zeros(2,35);
    data.gen(:,1) = [10;30];
    data.gen(:,8:9) = [1 100;1 200];
    cp = struct('nC',10,'nH',1,'contSel',1,'contBranchSel',1, ...
        'contGenSel',1,'contGenSelDer',0,'contZone',[], ...
        'contGeog',0,'failBranchParams',[],'failGenParams',[], ...
        'bfp',0.5,'gfp',0.5,'gfpDer',0);
end
