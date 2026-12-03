function tests = testDNSCutoff
% Total-event reporting resolution: aggregation, references and AC/DC flows.
% 30.11.2026 B.Gjorgiev: added cutoff regressions (assisted by Codex, Astra 6.0)
    tests = functiontests(localfunctions);
end

function setupOnce(t)
    root = fileparts(fileparts(mfilename('fullpath')));
    oldPath = path; oldFolder = pwd; oldRng = rng;
    addTeardown(t,@() path(oldPath)); addTeardown(t,@() rng(oldRng));
    scratch = tempname; mkdir(scratch);
    addTeardown(t,@() cleanup(scratch,oldFolder));
    addpath(genpath(root)); cd(scratch);
    t.TestData.scratch = scratch;
end

function testEventTotalsAndSelectedArea(t)
    for nHours = [1 2]
        [data,cp,raw] = analyticalFixture(nHours);
        original = raw;
        evalc('baseline = processCFSresults(data,cp,raw);');
        cp.dnsCutoffMW = 0;
        evalc('disabled = processCFSresults(data,cp,raw);');
        verifyEqual(t,disabled,baseline)

        cp.dnsCutoffMW = .05;
        evalc('filtered = processCFSresults(data,cp,raw);');
        % The 0.05 MW boundary stays; four 0.02 MW bus losses total 0.08 MW.
        expected = repmat([0;.05;.08;0;.08],nHours,1);
        expectedZone = repmat([0;.05;0;0;0],nHours,1);
        verifyEqual(t,filtered.dnsMw,expected,'AbsTol',1e-12)
        verifyEqual(t,filtered.extra.dnsMwZ,expectedZone,'AbsTol',1e-12)
        verifyEqual(t,sum(filtered.dnsBusConMw,1)',expected,'AbsTol',1e-12)
        demand = repelem(sum(data.hourlyDemandBus(:,cp.simHours),1)',cp.nC);
        verifyEqual(t,filtered.dnsNo,expected./demand(:),'AbsTol',1e-12)
        verifyEqual(t,filtered.ensMwh,2*expected,'AbsTol',1e-12)
        verifyEqual(t,filtered.dnsMetrics.mean.simulation,.21/5,'AbsTol',1e-12)
        verifyEqual(t,filtered.Risk.singleEvents,5*nHours)
        verifyEqual(t,filtered.Risk.singleEvDNS,3*nHours)
        verifyEqual(t,filtered.Risk.totalRisk,.001*.21*nHours,'AbsTol',1e-12)
        verifyEqual(t,filtered.RiskENS.totalRisk,2*filtered.Risk.totalRisk,'AbsTol',1e-12)
        verifyEqual(t,filtered.lineDNSOccur(1:5,:),repmat(expected(1:5),1,nHours))
        verifyEqual(t,filtered.branchProfile.metrics.MeanDNS_MW(1:5),expected(1:5),'AbsTol',1e-12)
        verifyFalse(t,ismember(1,filtered.lineDNSList(:,1)))
        verifyEqual(t,filtered.lineFreList,baseline.lineFreList)
        verifyEqual(t,filtered.lineTripped,baseline.lineTripped)
        verifyEqual(t,filtered.stageTotal,baseline.stageTotal)
        verifyEqual(t,filtered.reserveResults,baseline.reserveResults)
        verifyEqual(t,raw,original)

        cp.zoneRes = 2;
        evalc('selected = processCFSresults(data,cp,raw);');
        verifyEqual(t,selected.dnsMw,expectedZone,'AbsTol',1e-12)
        verifyEqual(t,selected.extra.dnsMw,expected,'AbsTol',1e-12)
        verifyEqual(t,selected.branchProfile,filtered.branchProfile)
    end
    for invalid = [-1 NaN]
        cp.dnsCutoffMW = invalid;
        verifyError(t,@() processCFSresults(data,cp,raw),'Cascades:InvalidDNSCutoff')
    end
end

function testReferenceAndBlackoutComparison(t)
    [data,cp,raw] = analyticalFixture(1);
    cp.zones = unique(data.bus(:,11)); cp.dnsCutoffMW = .05;
    cp.Ref = struct('dnsMw',[.05;.08;.08],'dnsNo',[],'nlf',[]);
    reference = cp.Ref;
    for logDNS = [false true]
        cp.logDNS = logDNS;
        evalc('result = processCFSresults(data,cp,raw);');
        verifyEqual(t,result.disDiff,0,'AbsTol',1e-12)
        verifyTrue(t,result.dnsMetrics.distance.blackoutOnly)
        verifyEqual(t,result.dnsMw,[0;.05;.08;0;.08],'AbsTol',1e-12)
        verifyEqual(t,cp.Ref,reference)
    end
    cp.logDNS = false; cp.Ref = struct('dnsMw',[],'dnsNo',[],'nlf',[]);
    cp.saveRef.DL = 1; cp.fPath = t.TestData.scratch;
    evalc('result = processCFSresults(data,cp,raw);');
    saved = load(fullfile(cp.fPath,'refDL_DC.mat'));
    verifyEqual(t,saved.Ref.dnsCutoffMW,.05)
    verifyEqual(t,saved.Ref.numC,5)
    verifyEqual(t,saved.Ref.dnsMw,result.dnsMw)
    generated = setRef(cp,result);
    verifyEqual(t,generated,saved.Ref)
    cp.Ref = saved.Ref; cp.saveRef.DL = 0;
    evalc('replay = processCFSresults(data,cp,raw);');
    verifyEqual(t,replay.disDiff,zeros(size(replay.disDiff)),'AbsTol',1e-12)
    verifyEqual(t,replay.riskDiff.totalRisk,0,'AbsTol',1e-12)
end

function testPhysicalACDCWorkflow(t)
    [data,cp] = dnsStudyFixture;
    cp.nH = 1; cp.simHours = 1; cp.nC = 2; cp.rateType = 6;
    cp.contBranchList = {{[],10}}; cp.contGenList = {{[],[]}};
    cp.contGenListDer = {cell(2,2)};
    data.hourlyDemandBus(10,1) = .02; data.hourlyDemandBusQ(10,1) = 0;
    mpc = data; mpc.bus(:,3:4) = [data.hourlyDemandBus(:,1) data.hourlyDemandBusQ(:,1)];
    mpc.gen(:,2) = data.powerOutputDI(:,1);
    mpc = MPTool.runDcPF(mpc,mpoption('verbose',0,'out.all',0,'exp.use_legacy_core',1));
    assert(mpc.success)
    data.powerOutputDI(:,1) = mpc.gen(:,2); cp.convDCAC = 1;
    for model = {'DC','AC'}
        cp.symMod = model{1}; cp.dnsCutoffMW = 0;
        evalc('baseline = runCFS(data,cp);');
        verifyEqual(t,baseline.dnsMw,[0;.02],'AbsTol',1e-6)
        cp.dnsCutoffMW = .05;
        evalc('filtered = runCFS(data,cp);');
        verifyEqual(t,filtered.dnsMw,[0;0],'AbsTol',1e-12)
        verifyEqual(t,filtered.dnsCutoffMW,.05)
        verifyEqual(t,filtered.stageTotal,baseline.stageTotal)
        verifyEqual(t,filtered.lineTripped,baseline.lineTripped)
        verifyEqual(t,filtered.reserveResults,baseline.reserveResults)
        verifyEmpty(t,filtered.lineDNSList)
    end
end

function [data,cp,raw] = analyticalFixture(nHours)
% Use the real raw-result schema with controlled final DNS for exact checks.
    [data,cp] = dnsStudyFixture;
    cp.nH = nHours; cp.simHours = 1:nHours; cp.nC = 5;
    cp.rateType = 6*ones(1,nHours); cp.zones = 1; cp.zoneRes = 1;
    cp.contBranchList = repmat({num2cell(1:5)},1,nHours);
    cp.contGenList = repmat({cell(1,5)},1,nHours);
    cp.contGenListDer = repmat({cell(2,5)},1,nHours);
    data.bus(:,11) = 2; data.bus([5 10],11) = 1;
    data.restorationTime = [0 Inf 2];
    busDNS = zeros(size(data.bus,1),5);
    busDNS(5,1:2) = [.049 .05];
    busDNS([5 7 9 10],3) = .02;
    busDNS(5,5) = .02; busDNS(7,5) = .06;
    raw = cell(1,nHours);
    for hour = 1:nHours
        evalc('raw{hour} = cfsDC(data,cp,cp.contBranchList{hour},cp.contGenList{hour},cp.contGenListDer{hour},hour);');
        raw{hour}.dnsMwBus = busDNS;
        raw{hour}.dnsLine = zeros(size(data.branch,1),1);
        raw{hour}.dnsLine(1:5) = [.049;.05;.08;0;.08];
    end
end

function cleanup(scratch,oldFolder)
    cd(oldFolder)
    if isfolder(scratch), rmdir(scratch,'s'); end
end
