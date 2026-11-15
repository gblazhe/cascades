function tests = testCFSBenchmarks
% Larger-network AC/DC checks. Requires MATPOWER; no figures or saved outputs.
% These test bounds and event independence, not agreement with observed cascades.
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

function testCase39(testCase)
    checkNetwork(testCase,'case39')
end

function testCase118(testCase)
    checkNetwork(testCase,'case118')
end

function checkNetwork(testCase,name)
    for ac = [false true]
        data = MPTool.ensureBranchColumns(loadcase(name));
        options = mpoption('verbose',0,'out.all',0,'exp.use_legacy_core',1);
        if ac, data = MPTool.runPF(data,options); run = @cfsAC;
        else, data = MPTool.runDcPF(data,options); run = @cfsDC; end
        assertTrue(testCase,logical(data.success))
        % case118 has no thermal ratings. Supply explicit test-only limits;
        % zero means zero capacity in Cascades, not MATPOWER's unlimited.
        % These synthetic limits do not validate real network resilience.
        unrated = data.branch(:,6) == 0;
        flow = max(abs(data.branch(:,14)+1i*data.branch(:,15)), ...
            abs(data.branch(:,16)+1i*data.branch(:,17)));
        data.branch(unrated,6:8) = repmat(max(100,1.5*flow(unrated)),1,3);
        data.gen(:,35) = 0; data.gen(:,26) = 1; data.gen(:,27:28) = 100;
        data.hourlyDemandBus = data.bus(:,3); data.hourlyDemandBusQ = data.bus(:,4);
        data.powerOutputDI = data.gen(:,2); data.powerOutputND = [];
        data.reserves = []; data.disMethod = 'AC'; data.adjustedRating = data.branch;
        data.UFLStable = [1 1.5 0.9;1.5 2 0.8;2 2.5 0.7];
        cp = struct('legacyMatpower',1,'enforceQLims',0,'reservIn',0,'combReservs',0, ...
            'parall',0,'simHours',1,'rateType',6,'fcMethod',1,'f0',50, ...
            'S_area',0,'D_coeff',1,'zoneCoeff',10,'ocMethod',1, ...
            'hidFail',0,'hidProb',0,'branTripType',0,'branFailMethod',1);
        cp.oltc.enable = 0;
        nb = size(data.bus,1); nl = size(data.branch,1); ng = size(data.gen,1);
        % Fixed spread across the topology: N-1 lines, N-2 lines, a unit loss,
        % and complete generation loss. No random scenario selection.
        branches = {[],1,ceil(nl/2),nl,[1;ceil(nl/2)],[],[]};
        generators = {[],[],[],[],[],ceil(ng/2),(1:ng)'};
        evalc('result = run(data,cp,branches,generators,cell(2,7),1);');
        cp.recordReserveDemand=false;
        evalc('withoutRecording = run(data,cp,branches,generators,cell(2,7),1);');
        verifyEqual(testCase,rmfield(result,'reserveDemand'),rmfield(withoutRecording,'reserveDemand'));
        cp.recordReserveDemand=true;
        verifySize(testCase,result.dnsMwBus,[nb 7])
        verifyTrue(testCase,all(isfinite(result.dnsMwBus),'all'))
        verifyGreaterThanOrEqual(testCase,result.dnsMwBus,-1e-7)
        verifyLessThanOrEqual(testCase,result.dnsMwBus,repmat(data.bus(:,3),1,7)+1e-6)
        verifyEqual(testCase,result.dnsMwBus(:,1),zeros(nb,1),'AbsTol',1e-7)
        % All online generation is removed: all demand must be unserved.
        verifyEqual(testCase,result.dnsMwBus(:,7),data.bus(:,3),'AbsTol',1e-6)
        verifyTrue(testCase,all(ismember(result.numLineTripped,[0 1]),'all'))
        for event = 1:7
            verifyEqual(testCase,result.numLineTripped(branches{event},event),ones(numel(branches{event}),1))
            verifyLessThanOrEqual(testCase,numel(result.stageTotal.outage{event}),nl+1)
        end
        % Event ordering must not leak state into another cascade.
        evalc('reversed = run(data,cp,fliplr(branches),fliplr(generators),cell(2,7),1);');
        verifyEqual(testCase,result.dnsMwBus,fliplr(reversed.dnsMwBus),'AbsTol',1e-7)
        verifyEqual(testCase,result.numLineTripped,fliplr(reversed.numLineTripped))
        verifyEqual(testCase,result.rvrUsed,flip(reversed.rvrUsed,3),'AbsTol',1e-7)
        fprintf('%s AC=%d: %d synthetic ratings; 7 events plus reversed replay; DNS totals %s MW\n', ...
            name,ac,nnz(unrated),mat2str(sum(result.dnsMwBus,1),8))
    end
end
