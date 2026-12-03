function tests = testDNSMode
% Analytical AC/DC consequences and end-to-end DNS/reference contracts.
% 27.11.2026 B.Gjorgiev: isolated fixture DNS units from local settings (assisted by Codex, Astra 6.0)
    tests = functiontests(localfunctions);
end

function setupOnce(t)
    root = fileparts(fileparts(mfilename('fullpath')));
    oldPath = path; oldFolder = pwd; oldRng = rng;
    addTeardown(t,@() path(oldPath)); addTeardown(t,@() rng(oldRng));
    scratch = tempname; mkdir(scratch);
    addTeardown(t,@() cleanup(scratch,oldFolder));
    addpath(genpath(root)); cd(root);
    [workspace,connection] = estabConn([],1);
    model = CascadesModule(workspace,connection,2,1);
    location = setPSpath('Test_Fixture',1);
    model.cp.fPath = location.fPath; model.cp.lfName = location.lfName;
    model.cp.simHours = 1; model.cp.contBranchList = {{93,[],113}};
    model.cp.contGenList = {{[],[],[]}}; model.cp.contGenListDer = {cell(2,3)};
    model.cp.parall = 0; model.cp.dispRe = 0; model.cp.selMethod = 0;
    model.cp.dnsResType = 2;
    model.cp.hidFail = 0; model.cp.branTripType = 0;
    model.cp.saveRef.HC = 0; model.cp.saveRef.DL = 0; model.cp.oltc.enable = 0;
    evalc('model.run();');
    t.TestData.data = model.data; t.TestData.cp = model.cp;
    t.TestData.scratch = scratch; cd(scratch);
end

function testInitialPocketAndPhysicalInvariance(t)
    for ac = [false true]
        [data,cp] = fixture(ac);
        total = simulate(data,cp,ac,{1,2,[],[1;2]},cell(1,4));
        cp.useResidualDNS = true;
        residual = simulate(data,cp,ac,{1,2,[],[1;2]},cell(1,4));
        verifyEqual(t,sum(total.dnsMwBus,1),[30 15 0 30],'AbsTol',1e-6);
        verifyEqual(t,residual.dnsMwBus,zeros(4,4),'AbsTol',1e-6);
        verifyEqual(t,residual.dnsLine,zeros(3,1),'AbsTol',1e-6);
        verifyEqual(t,total.numLineTripped,residual.numLineTripped);
        verifyEqual(t,total.stageTotal.outage,residual.stageTotal.outage);
        verifyEqual(t,total.rvrUsed,residual.rvrUsed,'AbsTol',1e-9);
        for event = [1 2 4]
            verifyEqual(t,residual.stageTotal.dnsBusStage{event}{1},zeros(4,1),'AbsTol',1e-6);
        end
    end
end

function testLaterTripAndMeshSeparationRemainCounted(t)
    for ac = [false true]
        [data,cp] = fixture(ac);
        data.branch = [data.branch;data.branch(1,:)];
        data.branch([1 4],6:8) = 20;
        data.adjustedRating = data.branch;
        cp.useResidualDNS = true;
        result = simulate(data,cp,ac,{1,[1;4]},cell(1,2));
        % Two supply circuits existed initially: losing one overloads the
        % second; losing both initially is mesh separation, not a radial cut.
        verifyEqual(t,sum(result.dnsMwBus,1),[30 30],'AbsTol',1e-6);
        verifyEqual(t,result.stageTotal.outage{1}{1},1);
        verifyTrue(t,ismember(4,result.stageTotal.outage{1}{2}));
    end
end

function testGenerationAndFirstStageSheddingRemainCounted(t)
    for ac = [false true]
        [data,cp] = fixture(ac);
        cp.useResidualDNS = true;
        result = simulate(data,cp,ac,{[]},{1});
        verifyEqual(t,sum(result.dnsMwBus),30,'AbsTol',1e-6);
        % A 5 MW generator in the pocket leaves a 25 MW supply shortage.
        data.gen(2,:) = data.gen(1,:); data.gen(2,[1 2 9]) = [20 5 5];
        data.gen(1,2) = 25; data.bus(2,2) = 2;
        data.gencost(2,:) = data.gencost(1,:);
        data.powerOutputDI = data.gen(:,2);
        result = simulate(data,cp,ac,{1},{[]});
        cp.useResidualDNS = false;
        total = simulate(data,cp,ac,{1},{[]});
        verifyEqual(t,result.dnsMwBus,total.dnsMwBus,'AbsTol',1e-6);
        % At least the 25 MW shortage remains counted; physical controls
        % may also disconnect the surviving generator and the remaining load.
        verifyGreaterThanOrEqual(t,sum(result.dnsMwBus),25-1e-6);
    end
end

function testTopologySourcesAndParallelCopies(t)
    [data,~] = fixture(false);
    pockets = radialLoadPockets(data,1:3);
    verifyEqual(t,sort(pockets{1}),[2;3;4]);
    verifyEqual(t,pockets{2},3);
    copy = data; copy.branch(end+1,:) = copy.branch(1,:);
    pockets = radialLoadPockets(copy,1:4);
    verifyEmpty(t,pockets{1}); verifyEmpty(t,pockets{4});
    data.gen(2,:) = data.gen(1,:); data.gen(2,[1 2]) = [20 0];
    pockets = radialLoadPockets(data,1);
    verifyEmpty(t,pockets{1}); % online standby generation is a source
    data.gen(2,8) = 0;
    pockets = radialLoadPockets(data,1); verifyEqual(t,pockets{1},[2;3;4]);
    data.bus(4,3) = -5;
    pockets = radialLoadPockets(data,1); verifyEmpty(t,pockets{1});
    data.bus(4,3) = 5; data.dcline = [10 40 1 zeros(1,14)];
    pockets = radialLoadPockets(data,1); verifyEmpty(t,pockets{1});
end

function testPriorSheddingIsNotDeducted(t)
    [data,cp] = fixture(false); cp.useResidualDNS = true;
    data.bus(2:4,3) = [8;12;4]; % 24 MW served after 6 MW prior OPF shedding
    dns = [0;8;12;4]; stages = {[0;10;15;5]};
    [selected,stages] = selectDNS(dns,stages,data,cp,1);
    verifyEqual(t,selected,zeros(4,1));
    verifyEqual(t,stages{1},[0;2;3;1]);
end

function testLegacyReferenceAndModeMismatch(t)
    cp = struct('selMethod',0,'useResidualDNS',false, ...
        'Ref',struct('dnsMw',[0;30],'dnsNo',[0;1],'nlf',[0;1]));
    total = checkDNSReference(cp); verifyEqual(t,total.Ref.dnsMode,'total');
    cp.useResidualDNS = true;
    text = evalc('residual = checkDNSReference(cp);');
    verifyTrue(t,contains(text,'NOTE: Reference comparison omitted'));
    verifyEmpty(t,residual.Ref.dnsMw); verifyEmpty(t,residual.Ref.nlf);
    for method = 1:2
        cp.selMethod = method;
        verifyError(t,@() checkDNSReference(cp),'Cascades:ReferenceDNSModeMismatch');
        residual.selMethod = method;
        verifyError(t,@() checkDNSReference(residual),'Cascades:ReferenceDNSModeMismatch');
    end
    cp.Ref.dnsMode = 'residual'; cp = checkDNSReference(cp);
    verifyEqual(t,cp.Ref.dnsMw,[0;30]);
    cp.useResidualDNS = false;
    verifyError(t,@() checkDNSReference(cp),'Cascades:ReferenceDNSModeMismatch');
end

function testModeValidationAndSavedResults(t)
    verifyEqual(t,dnsMode(struct),'total');
    for value = {[],[0 1],NaN,2,'true'}
        verifyError(t,@() dnsMode(struct('useResidualDNS',value{1})),'Cascades:InvalidDNSMode');
    end
    verifyError(t,@() checkDNSResult(struct('useResidualDNS',true),struct), ...
        'Cascades:ResultDNSModeMismatch');
end

function testEndToEndSelectedResultsAndSavedReference(t)
    data = t.TestData.data; cp = t.TestData.cp;
    radial = find(all(sort(data.branch(:,1:2),2) == [12 117],2),1);
    assertNotEmpty(t,radial);
    cp.contBranchList = {{radial,[],93}};
    cp.Ref = struct('dnsMw',[],'dnsNo',[],'nlf',[]);
    for mode = [false true]
        cp.useResidualDNS = mode;
        evalc('result = runCFS(data,cp,[]);');
        verifyEqual(t,result.dnsMode,dnsMode(cp));
        verifyEqual(t,numel(result.dnsMw),3);
        verifyEqual(t,result.dnsMetrics.mean.simulation,mean(result.dnsMw),'AbsTol',1e-9);
        if mode
            pocket = data.bus(:,1) == 117;
            verifyEqual(t,result.dnsBusConMw(pocket,1),baseline.dnsBusConMw(pocket,2),'AbsTol',1e-6);
            verifyEqual(t,result.dnsBusConMw(~pocket,1),baseline.dnsBusConMw(~pocket,1),'AbsTol',1e-6);
            verifyLessThan(t,result.dnsMw(1),baseline.dnsMw(1));
        else
            verifyGreaterThan(t,result.dnsMw(1),0);
            baseline = result;
        end
        saveCp = cp; saveCp.fPath = t.TestData.scratch; saveCp.saveRef.DL = 1;
        evalc('savedResult = runCFS(data,saveCp,[]);');
        loaded = load(fullfile(saveCp.fPath,['refDL_' cp.symMod '.mat']));
        verifyEqual(t,loaded.Ref.dnsMode,dnsMode(cp));
        verifyEqual(t,loaded.Ref.dnsMw,result.dnsMw);
        verifyEqual(t,loaded.Ref.numC,3); verifyFalse(t,loaded.Ref.zeroDNSOmitted);
        compareCp = cp; compareCp.Ref = loaded.Ref;
        compareCp = rmfield(compareCp,'assignSR');
        evalc('compared = runCFS(data,compareCp,[]);');
        verifyEqual(t,compared.disDiff(:),[0;0],'AbsTol',1e-8);
        verifyTrue(t,compared.dnsMetrics.comparisonValid);
    end
end

function testCFSContinuesWithoutMismatchedComparisons(t)
    cp = t.TestData.cp; data = t.TestData.data;
    cp = rmfield(cp,'assignSR'); cp.useResidualDNS = true;
    cp.Ref = struct('dnsMw',[0;10;20],'dnsNo',[0;.01;.02],'nlf',[0;1;2], ...
        'Risk',struct('totalRisk',123),'numC',3);
    text = evalc('result = runCFS(data,cp,[]);');
    verifyTrue(t,contains(text,'NOTE: Reference comparison omitted'));
    verifyFalse(t,result.dnsMetrics.hasReference);
    verifyEmpty(t,result.riskDiff);
    verifyEqual(t,numel(result.dnsMw),3);
    for method = 1:2
        cp.selMethod = method;
        verifyError(t,@() runCFS(data,cp,[]),'Cascades:ReferenceDNSModeMismatch');
        verifyError(t,@() runMethod(data,cp,[]),'Cascades:ReferenceDNSModeMismatch');
    end
end

function testResidualFiguresHaveOneDefinition(t)
    data = t.TestData.data; cp = t.TestData.cp; cp.useResidualDNS = true;
    cp.Ref = struct('dnsMw',[],'dnsNo',[],'nlf',[]);
    evalc('result = runCFS(data,cp,[]);');
    old = get(groot,'DefaultFigureVisible');
    figs = findall(groot,'Type','figure');
    finish = onCleanup(@() restoreFigures(old,figs));
    set(groot,'DefaultFigureVisible','off');
    cp.Ref = struct('dnsMw',[1;2],'dnsNo',[.1;.2],'nlf',[1;2]);
    evalc('printFigures(result,cp,902);');
    ax = get(figure(901),'CurrentAxes');
    verifyTrue(t,contains(ax.XLabel.String,'residual'));
    verifyEqual(t,ax.YLabel.String,'Exceedance probability');
    verifyEqual(t,numel(findobj(ax,'Type','line')),1);
    result.disDiff = [1 1];
    result.riskDiff = struct('totalRisk',1,'singleRisk',1,'doubleRisk',0,'tripleRisk',0);
    cp.dispRe = 1;
    output = evalc('PRINT(result,data,cp,0,902);');
    verifyFalse(t,contains(output,'The risk difference is:'));
    verifyFalse(t,contains(output,'The distribution difference is:'));
    verifyTrue(t,contains(output,'DNS basis: Residual'));
    clear finish
end

function testParallelUpgradeUsesSelectedPlanningConsequence(t)
    [data,cp] = dnsStudyFixture;
    cp.nH = 1; cp.nC = 1; cp.simHours = 1; cp.rateType = 6;
    cp.contBranchList = {{10}}; cp.contGenList = {{[]}}; cp.contGenListDer = {cell(2,1)};
    cp.popsize = 2; cp.selMethod = 1; cp.SOA = 'NSGAII';
    cp.epRiskPolicy = 'mean-cvar';
    pop = zeros(2,10); pop(2,10) = 1;
    initial = [];
    for mode = [false true]
        cp.useResidualDNS = mode;
        cp.Ref = struct('dnsMw',[],'dnsNo',[],'nlf',[]);
        evalc('initial = runCFS(data,cp,[]);');
        cp.Ref = setRef(cp,initial);
        evalc('[objective,~,candidates] = fitFunEP(data,pop,cp);');
        % The first loading condition supplies 16 MW at the radial load.
        verifyEqual(t,objective(:,1),[16*(~mode);0],'AbsTol',1e-6);
        verifyEqual(t,objective(:,2),[0;1]);
        verifyEqual(t,{candidates.dnsMode},repmat({dnsMode(cp)},1,2));
    end
end

function testLoadedReferenceCompatibility(t)
    data = t.TestData.data; cp = t.TestData.cp;
    cp = rmfield(cp,{'assignSR','Ref'});
    cp.fPath = t.TestData.scratch; cp.comRef = {'modeReference',''};
    Ref = struct('dnsMw',[0;10],'dnsNo',[0;.1],'nlf',[0;1]);
    save(fullfile(cp.fPath,'modeReference.mat'),'Ref');
    cp.useResidualDNS = false;
    evalc('loaded = selectHC(data,cp);');
    verifyEqual(t,loaded.Ref.dnsMode,'total');
    cp.useResidualDNS = true;
    note = evalc('loaded = selectHC(data,cp);');
    verifyTrue(t,contains(note,'Reference comparison omitted'));
    verifyEmpty(t,loaded.Ref.dnsMw);
    for method = 1:2
        cp.selMethod = method;
        verifyError(t,@() selectHC(data,cp),'Cascades:ReferenceDNSModeMismatch');
    end
    % Vulnerability ignores comRef and may continue without a comparison.
    save(fullfile(cp.fPath,['refDL_' cp.symMod '.mat']),'Ref');
    cp.selMethod = 3;
    note = evalc('loaded = selectHC(data,cp);');
    verifyTrue(t,contains(note,'Reference comparison omitted'));
    verifyEmpty(t,loaded.Ref.dnsMw);
    verifyEmpty(t,runCFS(data,loaded,[]));
end

function testCompleteReferenceKeepsZeroOutcomes(t)
    cp = struct('dnsResType',2,'useResidualDNS',true, ...
        'Ref',struct('dnsMode','residual','dnsMw',[5;10],'dnsNo',[.05;.1], ...
        'nlf',[1;2],'numC',2,'zeroDNSOmitted',false));
    dns = [0;10]; lines = [0;2];
    old = get(groot,'DefaultFigureVisible'); figs = findall(groot,'Type','figure');
    finish = onCleanup(@() restoreFigures(old,figs));
    set(groot,'DefaultFigureVisible','off');
    result = struct('dnsMode','residual','dnsMw',dns,'dnsNo',dns/100,'lineTripped',lines);
    printFigures(result,cp,912);
    ax = get(figure(911),'CurrentAxes'); plotted = findobj(ax,'Type','line');
    simulation = plotted(arrayfun(@(line) any(line.XData == 0),plotted));
    assertEqual(t,numel(simulation),1);
    verifyEqual(t,simulation.YData(end),.5,'AbsTol',1e-12);
    % Historical blackout records use positive-only comparison copies;
    % saved simulation results retain safe outcomes. Reusing the figure
    % must not leave its earlier unconditional curves behind.
    cp.Ref = rmfield(cp.Ref,'numC');
    printFigures(result,cp,912);
    ax = get(figure(911),'CurrentAxes'); plotted = findobj(ax,'Type','line');
    assertEqual(t,numel(plotted),2);
    verifyTrue(t,contains(ax.YLabel.String,'blackout events only'));
    simulation = plotted(arrayfun(@(line) numel(line.XData)==1,plotted));
    verifyEqual(t,simulation.XData,10); verifyEqual(t,simulation.YData,1);
    verifyEqual(t,result.dnsMw,[0;10]);
    % Stored and reconstructed references describe the same ten events.
    % Their distances must agree for every method and both DNS modes.
    sim = [0;0;0;5;10;20]; counts = [0;0;0;1;2;3];
    stored = struct('dnsMw',[5;10;20;40],'dnsNo',[.05;.1;.2;.4], ...
        'nlf',[1;2;3;4],'numC',10,'zeroDNSOmitted',true,'zeroNLFOmitted',true);
    complete = stored;
    complete.dnsMw = [zeros(6,1);stored.dnsMw];
    complete.dnsNo = complete.dnsMw/100;
    complete.nlf = [zeros(6,1);stored.nlf];
    complete.zeroDNSOmitted = false; complete.zeroNLFOmitted = false;
    for residual = [false true]
        cp.useResidualDNS = residual; cp.selMethod = 0;
        for units = [1 2]
            cp.dnsResType = units;
            for metric = 4:7
                cp.distM = metric;
                cp.Ref = complete; cp.Ref.dnsMode = dnsMode(cp);
                [expected,metrics] = diffEstimation(sim/100,sim,counts,cp);
                cp.Ref = stored; cp.Ref.dnsMode = dnsMode(cp);
                verifyEqual(t,diffEstimation(sim/100,sim,counts,cp),expected,'AbsTol',1e-10);
                verifyEqual(t,metrics.mean.simulation,mean(sim)/(100^(units==1)),'AbsTol',1e-12);
            end
        end
        cp.dnsResType = 2; cp.distM = 4;
        cp.Ref = rmfield(stored,{'numC','zeroDNSOmitted','zeroNLFOmitted'});
        cp.Ref.dnsMode = dnsMode(cp);
        [conditional,metrics] = diffEstimation(sim/100,sim,counts,cp);
        verifyEqual(t,conditional,[10.758394679339521;10.016653078221566],'AbsTol',1e-10);
        verifyTrue(t,metrics.distance.blackoutOnly);
        verifyFalse(t,metrics.comparisonValid);
        verifyEqual(t,metrics.mean.simulation,mean(sim),'AbsTol',1e-12);
        % An omitted-zero marker without an original count still describes
        % blackout-only records. Do not invent zero line-outage events from
        % the number of positive DNS entries.
        cp.Ref.zeroDNSOmitted = true; cp.Ref.zeroNLFOmitted = true;
        cp.Ref.nlf = [1;2;3];
        verifyEqual(t,diffEstimation(sim/100,sim,counts,cp), ...
            [conditional(1);0],'AbsTol',1e-10);
    end
    clear finish
end

function [data,cp] = fixture(ac)
    data.version = '2'; data.baseMVA = 100;
    data.bus = zeros(4,13); data.bus(:,1) = [10;20;30;40];
    data.bus(:,2) = [3;1;1;1]; data.bus(:,3) = [0;10;15;5];
    data.bus(:,7:8) = 1; data.bus(:,10) = 110; data.bus(:,11) = 1;
    data.bus(:,12) = 1.1; data.bus(:,13) = .9;
    data.gen = zeros(1,35); data.gen([1 2 4 5 6 7 8 9 26 27 28]) = ...
        [10 30 1000 -1000 1 100 1 200 1 100 100];
    data.branch = zeros(3,13); data.branch(:,1:2) = [10 20;20 30;20 40];
    data.branch(:,4) = .02; data.branch(:,6:8) = 1000;
    data.branch(:,11) = 1; data.branch(:,12) = -360; data.branch(:,13) = 360;
    data.gencost = [2 0 0 2 1 0]; data = MPTool.ensureBranchColumns(data);
    options = mpoption('verbose',0,'out.all',0,'exp.use_legacy_core',1);
    if ac, data = MPTool.runPF(data,options); else, data = MPTool.runDcPF(data,options); end
    assert(data.success);
    data.hourlyDemandBus = data.bus(:,3); data.hourlyDemandBusQ = data.bus(:,4);
    data.powerOutputDI = data.gen(:,2); data.powerOutputND = [];
    data.reserves = []; data.disMethod = 'AC'; data.adjustedRating = data.branch;
    data.UFLStable = [1 1.5 .9;1.5 2 .8;2 2.5 .7];
    cp = struct('legacyMatpower',1,'enforceQLims',0,'reservIn',0,'combReservs',0, ...
        'parall',0,'simHours',1,'rateType',6,'fcMethod',1,'f0',50, ...
        'S_area',1000,'D_coeff',0,'zoneCoeff',0,'ocMethod',1, ...
        'hidFail',0,'hidProb',0,'branTripType',0,'branFailMethod',1);
    cp.oltc.enable = 0;
end

function result = simulate(data,cp,ac,branches,generators)
    if ac, cfs = @cfsAC; else, cfs = @cfsDC; end
    evalc('result = cfs(data,cp,branches,generators,cell(2,numel(branches)),1);');
end

function restoreFigures(visibility,figs)
    delete(setdiff(findall(groot,'Type','figure'),figs));
    set(groot,'DefaultFigureVisible',visibility);
end

function cleanup(folder,original)
    cd(original); rmdir(folder,'s');
end
