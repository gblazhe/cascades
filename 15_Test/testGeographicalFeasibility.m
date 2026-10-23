function tests = testGeographicalFeasibility
% Count-preserving geographical sampling with analytical seed-weight checks.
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

function testSingleInitialOutage(testCase)
    [cp,data] = fixture;
    cp = individualProbabilities(cp,data,[0;0;0;1]);
    for combined = [0 1]
        cp.contGenSel = combined;
        [b,~,~] = sample(cp,data);
        verifyEqual(testCase,b{1}{1},4)
    end
end

function testThreeOutagesAcrossProbabilityOptions(testCase)
    [cp,data] = fixture;
    data.bus(3:4,11) = 2; % Branch 2 interconnects zones.
    data.branch(3,9) = 1; % Branch 3 is a transformer.
    data.branch(4,24) = 1; % Branch 4 is a DC line.
    for mode = 1:4
        cfg = cp;
        switch mode
            case 1 % One probability for all branches.
                cfg.contBranchSel = 1; cfg.bfp = .4; expected = .4*ones(4,1);
            case 2 % Internal, interconnector, transformer, DC.
                cfg.contBranchSel = 1; cfg.bfp = [.2 .4 .6 .8]; expected = cfg.bfp';
            case 3 % Component-specific probabilities.
                expected = [.2;.4;.6;.8]; cfg = individualProbabilities(cfg,data,expected);
            case 4 % Component-specific plus common probabilities.
                expected = [.2;.4;.6;.8]; cfg = individualProbabilities(cfg,data,expected-.1);
                cfg.contBranchSel = 3; cfg.bfp = .1;
        end
        seed = findDraw(expected,true(4,1),3,4);
        for combined = [0 1]
            cfg.contGenSel = combined;
            rng(seed,'twister')
            [b,~,~,p] = sample(cfg,data);
            % The original draw has K=3 and starts at isolated line X (row 4).
            % The only connected three-line answer is A-B-C, rows 1:3.
            verifyEqual(testCase,sort(b{1}{1}),[1;2;3])
            verifyEqual(testCase,p,expected,'AbsTol',1e-12)
        end
    end
end

function testImpossibleCount(testCase)
    [cp,data] = fixture; cp.contBranchSel = 1; cp.bfp = 1;
    for combined = [0 1]
        cp.contGenSel = combined;
        verifyError(testCase,@() sample(cp,data),'Cascades:GeographicalContingencyUnavailable')
    end
end

function testReplacementWeights(testCase)
    [cp,data] = fixture;
    probabilities = [.1;.2;.3;1];
    cp = individualProbabilities(cp,data,probabilities);
    % Given an unsuitable original start at X and K=2 or 3, all three chain
    % lines are feasible. Replacement weights .1:.2:.3 imply 1/6, 1/3, 1/2.
    starts = zeros(2,1000); counts = zeros(1,1000); accepted = 0;
    for seed = 1:15000
        rng(seed,'twister')
        drawn = find(rand(4,1)<=probabilities);
        if numel(drawn)<2 || numel(drawn)>3 || datasample(drawn,1)~=4, continue; end
        accepted = accepted+1; counts(accepted) = numel(drawn);
        for combined = [0 1]
            cp.contGenSel = combined; rng(seed,'twister')
            [b,~,~] = sample(cp,data); selected = b{1}{1};
            assertEqual(testCase,numel(selected),counts(accepted))
            assertTrue(testCase,all(ismember(selected,1:3)))
            starts(combined+1,accepted) = selected(1);
        end
        if accepted==size(starts,2), break; end
    end
    assertEqual(testCase,accepted,1000)
    verifyTrue(testCase,all(ismember([2 3],counts)))
    for route = 1:2
        frequencies = arrayfun(@(row) mean(starts(route,:)==row),1:3);
        verifyEqual(testCase,frequencies,[1/6 1/3 1/2],'AbsTol',.055)
    end
    verifyEqual(testCase,starts(1,:),starts(2,:))
end

function testIneligibleBridges(testCase)
    [cp,data] = fixture;
    data.branch(5,:) = data.branch(1,:); data.branch(5,1:2) = [40 60];
    for exclusion = 1:3
        cfg = cp; network = data; probabilities = .5*ones(5,1);
        switch exclusion
            case 1, probabilities(5) = 0;
            case 2, network.branch(5,11) = 0;
            case 3
                cfg.contZone = 2;
                network.bus(ismember(network.bus(:,1),[10 30 70]),11) = 2;
                % Every original line touches zone 2; bridge 40--60 does not.
        end
        cfg = individualProbabilities(cfg,network,probabilities);
        seed = findDraw(probabilities,[true(4,1);false],3,4);
        for combined = [0 1]
            cfg.contGenSel = combined; rng(seed,'twister')
            [b,~,~] = sample(cfg,network);
            verifyEqual(testCase,sort(b{1}{1}),[1;2;3])
        end
    end
end

function testGeneratorRemainsEligible(testCase)
    [cp,data] = fixture; cp.contBranchSel = 1; cp.bfp = 0; cp.contGenSel = 1;
    [b,g,~] = sample(cp,data);
    verifyEmpty(testCase,b{1}{1})
    verifyEqual(testCase,g{1}{1},1)
end

function testCase118ZoneRuns(testCase)
    [cp,~] = fixture; cp.contBranchSel = 1; cp.bfp = .03; cp.nC = 60;
    data = loadcase('case118'); data.branch(:,24) = 0;
    data.bus(:,11) = 1+(data.bus(:,1)>60); cp.contZone = 2;
    zoneBuses = data.bus(data.bus(:,11)==2,1);
    eligible = find(data.branch(:,11)~=0 & ...
        (ismember(data.branch(:,1),zoneBuses) | ismember(data.branch(:,2),zoneBuses)));
    for combined = [0 1]
        cp.contGenSel = combined;
        for seed = 1:20
            rng(seed,'twister')
            [b,~,~] = sample(cp,data);
            assertEqual(testCase,numel(b{1}),60)
            for k = 1:60
                selected = b{1}{k};
                assertEqual(testCase,numel(unique(selected)),numel(selected))
                assertTrue(testCase,all(ismember(selected,eligible)))
                assertTrue(testCase,connected(data.branch(selected,1:2)))
            end
        end
    end
end

function yes = connected(edges)
    if isempty(edges), yes = true; return; end
    reached = false(size(edges,1),1); reached(1) = true;
    while true
        buses = unique(edges(reached,:));
        next = ismember(edges(:,1),buses) | ismember(edges(:,2),buses);
        if isequal(reached,next), break; end
        reached = next;
    end
    yes = all(reached);
end

function seed = findDraw(p,eligible,count,start)
    for seed = 0:10000
        rng(seed,'twister')
        drawn = find(rand(numel(p),1)<=p & eligible);
        if numel(drawn)==count && datasample(drawn,1)==start, return; end
    end
    error('Test:SeedNotFound','Could not construct the requested initial draw.')
end

function cp = individualProbabilities(cp,data,p)
    cp.contBranchSel = 2; cp.bfp = 0;
    cp.failBranchParams = [data.branch(:,1:2) p];
end

function [b,g,d,p] = sample(cp,data)
    [b,g,d,p] = selectContingencies(cp,data.bus,data.branch,data.gen,cp.bfp);
end

function [cp,data] = fixture
    data.bus = zeros(7,13); data.bus(:,1) = (10:10:70)'; data.bus(:,11) = 1;
    data.branch = zeros(4,24); data.branch(:,1:2) = [10 20;20 30;30 40;60 70];
    data.branch(:,11) = 1;
    data.gen = zeros(1,35); data.gen([1 8 9]) = [10 1 100];
    cp = struct('nC',1,'nH',1,'contSel',1,'contBranchSel',1,'contGenSel',0, ...
        'contGenSelDer',0,'contZone',[],'zones',1,'contGeog',1, ...
        'failBranchParams',[],'failGenParams',[],'bfp',.5,'gfp',1,'gfpDer',0);
end
