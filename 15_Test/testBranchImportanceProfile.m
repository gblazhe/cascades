function tests = testBranchImportanceProfile
% Independent arithmetic for descriptive branch profiles; no simulator needed.
    tests = functiontests(localfunctions);
end

function setupOnce(testCase)
    root = fileparts(fileparts(mfilename('fullpath')));
    oldPath = path; addTeardown(testCase,@() path(oldPath))
    addpath(fullfile(root,'11_Post_processing','Process_functions'))
end

function testHandCalculatedProfile(testCase)
    branch = fixture;
    initial = {{1,1,[1;2],2,[]}};
    stages.outage = {{1},{1,[],3},{[1;2],1},{2,4},{[],3}};
    p = branchImportanceProfile(branch,initial,[60;0;120;20;100],stages, ...
        [1 180;2 140],[3 1;4 1],347,[]);
    % Line 1: (60+0+120)/3. Line 2: (120+20)/2. A joint initiating
    % outage associates the same consequence with both lines. A later-stage
    % trip counts once; repeating an initiating ID is not a further trip.
    verifyEqual(testCase,p.metrics.InitiatingSamples,[3;2;0;0;0])
    verifyEqual(testCase,p.metrics.MeanDNS_MW(1:2),[60;70])
    verifyEqual(testCase,p.metrics.FurtherTripPct(1:2),[100/3;50],'AbsTol',1e-12)
    verifyEqual(testCase,p.metrics.DNSRank(1:2),[1;2])
    verifyEqual(testCase,p.metrics.TripRank(3:4),[1;2])
    verifyEqual(testCase,p.sampleCount,5)
    verifyEqual(testCase,p.branch,branch)
    verifyEqual(testCase,p.metrics.Status,branch(:,11))
end

function testRepeatedHoursAndEmptyInitialSets(testCase)
    branch = fixture;
    stages(1).outage = {{1},{2}};
    stages(2).outage = {{1,3},{[]}};
    p = branchImportanceProfile(branch,{{1,2},{1,[]}},[0;40;80;0], ...
        stages,[1 80;2 40],zeros(0,2),[347 347],[2 3]);
    verifyEqual(testCase,p.metrics.InitiatingSamples,[2;1;0;0;0])
    verifyEqual(testCase,p.metrics.MeanDNS_MW(1:2),[40;40])
    verifyEqual(testCase,p.metrics.FurtherTripPct(1:2),[50;0])
    verifyEqual(testCase,p.simHours,[347 347])
    verifyEqual(testCase,p.zones,[2 3])
end

function testUnobservedBranchesAndListOrder(testCase)
    branch = fixture; stages.outage = {{1}};
    p = branchImportanceProfile(branch,{{1}},0,stages,zeros(0,2), ...
        [4 1;3 1],1,[]);
    verifyEqual(testCase,p.metrics.MeanDNS_MW(1),0)
    verifyEqual(testCase,p.metrics.FurtherTripPct(1),0)
    verifyTrue(testCase,all(isnan(p.metrics.MeanDNS_MW(2:end))))
    verifyTrue(testCase,all(isnan(p.metrics.FurtherTripPct(2:end))))
    verifyTrue(testCase,all(isnan(p.metrics.DNSRank)))
    verifyEqual(testCase,p.metrics.TripRank([4 3]),[1;2])
    % Parallel circuits remain distinct rows, including an offline circuit.
    verifyEqual(testCase,p.metrics.BranchRow,(1:5)')
    verifyEqual(testCase,p.metrics.FromBus(1:2),[10;10])
end

function testAlignment(testCase)
    branch = fixture; stages.outage = {{1}};
    verifyError(testCase,@() branchImportanceProfile(branch,{{1}},[1;2], ...
        stages,zeros(0,2),zeros(0,2),1,[]),'Cascades:BranchProfileAlignment')
    stages.outage = {{1},{2}};
    verifyError(testCase,@() branchImportanceProfile(branch,{{1}},1, ...
        stages,zeros(0,2),zeros(0,2),1,[]),'Cascades:BranchProfileAlignment')
end

function testSavedProfileRoundTrip(testCase)
    folder = tempname; mkdir(folder)
    addTeardown(testCase,@() rmdir(folder,'s'))
    branch = fixture; stages.outage = {{1}};
    profile = branchImportanceProfile(branch,{{1}},20,stages,[1 20],zeros(0,2),1,[]);
    save(fullfile(folder,'profile.mat'),'profile')
    restored = load(fullfile(folder,'profile.mat'));
    verifyEqual(testCase,restored.profile,profile)
end

function branch = fixture
    branch = zeros(5,13);
    branch(:,1:2) = [10 20;10 20;20 30;30 40;40 50];
    branch(:,11) = [1;1;1;1;0];
end
