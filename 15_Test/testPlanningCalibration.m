function tests = testPlanningCalibration
% Analytical optimizer/calibration checks and larger-network plan replay.
% 27.11.2026 B.Gjorgiev: exercised historical DNS-only calibration, including absent blackouts (assisted by Codex, Astra 6.0)
% 30.11.2026 B.Gjorgiev: verified log DNS distances and calibration scores (assisted by Codex, Astra 6.0)
    tests = functiontests(localfunctions);
end

function setupOnce(testCase)
    root = fileparts(fileparts(mfilename('fullpath')));
    oldPath = path; oldRng = rng; oldFolder = pwd;
    addTeardown(testCase,@() path(oldPath))
    addTeardown(testCase,@() rng(oldRng))
    scratch = tempname; mkdir(scratch);
    addTeardown(testCase,@() cleanup(scratch,oldFolder))
    addpath(root)
    for folder = {'01_Run_models_&_methods','02_CFS_model_AC_&_DC', ...
            '04_Expansion_methods','06_Calibration_method','07_Optimizers', ...
            '08_Data_structures','09_Hours&contingencies','11_Post_processing', ...
            '12_Function_difference','13_Display_results','14_Support_functions'}
        addpath(genpath(fullfile(root,folder{1})))
    end
    cd(scratch)
end

function setup(testCase)
    figures = findall(groot,'Type','figure');
    addTeardown(testCase,@() close(setdiff(findall(groot,'Type','figure'),figures)))
end

function testLogDNSDistances(testCase)
    cp = struct('dnsResType',2,'selMethod',2,'distM',7, ...
        'Ref',struct('dnsMw',[1;10],'dnsNo',[],'nlf',[0;1],'numC',2));
    [linear,linearMetrics] = diffEstimation([], [10;100], [0;2], cp);
    verifyEqual(testCase,linear,[49.5;0.5],'AbsTol',1e-12)
    verifyFalse(testCase,linearMetrics.distance.logDNS)

    % Multiplying every size by ten moves every quantile by one decade.
    cp.logDNS = true;
    [logged,logMetrics] = diffEstimation([], [10;100], [0;2], cp);
    verifyEqual(testCase,logged,[1;0.5],'AbsTol',1e-12)
    verifyTrue(testCase,logMetrics.distance.logDNS)
    verifyEqual(testCase,rmfield(logMetrics,'distance'),rmfield(linearMetrics,'distance'))
    cp.selMethod = 0;
    verifyEqual(testCase,diffEstimation([], [10;100], [0;2], cp),[-1;-0.5],'AbsTol',1e-12)

    % Changing a common unit only translates both logarithmic axes.
    cp.selMethod = 2;
    cp.Ref.dnsMw = [1;10]*1e-8;
    verifyEqual(testCase,diffEstimation([], [10;100]*1e-8, [0;2], cp),logged,'AbsTol',1e-12)

    % Unequal sample sizes: quantiles differ by one decade over two
    % intervals of probability 1/6 each. Their geometric means are equal.
    cp.Ref.dnsMw = [1;100];
    difference = diffEstimation([], [1;10;100], zeros(3,1), cp);
    verifyEqual(testCase,difference(1),1/3,'AbsTol',1e-12)
    cp.distM = 6;
    difference = diffEstimation([], [1;10;100], zeros(3,1), cp);
    verifyEqual(testCase,difference(1),0,'AbsTol',1e-12)
    cp.Ref.dnsMw = [1;10];
    difference = diffEstimation([], [10;100], [0;2], cp);
    verifyEqual(testCase,difference(1),1,'AbsTol',1e-12)
    cp.selMethod = 0;
    difference = diffEstimation([], [10;100], [0;2], cp);
    verifyEqual(testCase,difference(1),-1,'AbsTol',1e-12)

    % On x = log10(DNS) in [0,2], these interpolated CCDFs differ by
    % x/12. Sum the squared arithmetic sequence independently.
    cp.distM = 4; cp.selMethod = 2;
    cp.Ref.dnsMw = [1;100];
    pointCount = 10000;
    expected = sqrt(pointCount*(2*pointCount-1)/(216*(pointCount-1)));
    difference = diffEstimation([], [1;10;100], zeros(3,1), cp);
    verifyEqual(testCase,difference(1),expected,'AbsTol',1e-10)
    cp.Ref.dnsMw = [1;100]*1e-8;
    difference = diffEstimation([], [1;10;100]*1e-8, zeros(3,1), cp);
    verifyEqual(testCase,difference(1),expected,'AbsTol',1e-10)

    % Repeated outcomes and log10(DNS) = 0 must remain interpolable.
    probabilities = [1;0.75;0.5;0.25];
    repeatedReference = [1e-4;1e-4;1;1];
    repeatedSimulation = [1e-4;1e-2;1e-2;1];
    value = euclidean(repeatedReference,probabilities,repeatedSimulation,probabilities,true);
    verifyTrue(testCase,isfinite(value))
    verifyEqual(testCase,euclidean(repeatedReference,probabilities, ...
        repeatedReference,probabilities,true),0,'AbsTol',1e-12)
    verifyEqual(testCase,euclidean(repeatedReference*1e6,probabilities, ...
        repeatedSimulation*1e6,probabilities,true),value,'AbsTol',1e-10)
    verifyEqual(testCase,euclidean(1,1,1,1,true),0)
end

function testLogDNSZeroSupport(testCase)
    cp = struct('dnsResType',2,'selMethod',2,'logDNS',true, ...
        'Ref',struct('dnsMw',[1;10],'dnsNo',[],'nlf',[]));
    historicalReference = cp.Ref;
    for method = [4 6 7]
        cp.distM = method;
        [difference,metrics] = diffEstimation([], [0;10;100], zeros(3,1), cp);
        verifyEqual(testCase,difference,diffEstimation([], [10;100], zeros(2,1), cp))
        verifyTrue(testCase,metrics.distance.blackoutOnly)
        verifyEqual(testCase,metrics.mean.simulation,110/3,'AbsTol',1e-12)
        verifyEqual(testCase,diffEstimation([], zeros(3,1), zeros(3,1), cp),Inf)

        % Complete samples retain safe events, including reconstructed ones.
        cp.Ref.numC = 2;
        verifyError(testCase,@() diffEstimation([], [0;10], zeros(2,1), cp), ...
            'Cascades:NonpositiveLogDNS')
        cp.Ref.dnsMw = [0;10];
        verifyError(testCase,@() diffEstimation([], [1;10], zeros(2,1), cp), ...
            'Cascades:NonpositiveLogDNS')
        cp.Ref = historicalReference;
        cp.Ref.numC = 3; cp.Ref.zeroDNSOmitted = true;
        verifyError(testCase,@() diffEstimation([], [1;10], zeros(2,1), cp), ...
            'Cascades:NonpositiveLogDNS')
        cp.Ref = historicalReference;
    end

    cp.distM = 5;
    verifyError(testCase,@() diffEstimation([], [1;10], zeros(2,1), cp), ...
        'Cascades:UnsupportedLogDNSMethod')
    cp.distM = 7; cp.Ref = [];
    [difference,metrics] = diffEstimation([], [0;10], zeros(2,1), cp);
    verifyEmpty(testCase,difference)
    verifyEqual(testCase,metrics.mean.simulation,5)
end

function testSingleObjectiveTournamentWinner(testCase)
    % Both candidates enter every tournament: only chromosome 1 can win.
    [a,b] = tuSelectionSO([0;100],2,2);
    verifyEqual(testCase,[a b],[1 1])
end

function testMultiObjectiveTournamentWinner(testCase)
    % Fitness rows deliberately differ from population indices.
    f = [2 0 0 0 0 1 Inf;1 100 100 0 0 2 Inf];
    [a,b] = tuSelectionMO(f,2,2);
    verifyEqual(testCase,[a b],[2 2])
end

function testSingleObjectiveParentIndices(testCase)
    % With distinct tournament candidates the strictly worst chromosome
    % cannot win. This checks pool values, independently of random draws.
    for seed = 1:10
        rng(seed,'twister')
        [a,b] = tuSelectionSO((1:16)',16,2);
        verifyTrue(testCase,all([a b] < 16))
    end
end

function testMultiObjectiveParentIndices(testCase)
    % Worst rank belongs to population index 7, not the final fitness row.
    ids = [1:6 8:16 7]';
    f = [ids zeros(16,4) (1:16)' ones(16,1)];
    for seed = 1:10
        rng(seed,'twister')
        [a,b] = tuSelectionMO(f,16,2);
        verifyFalse(testCase,any([a b] == 7))
    end
end

function testInfiniteCalibrationScores(testCase)
    % Inf means no simulated blackouts are available for comparison.
    % Test equal penalties and mixed populations in different row orders.
    objectiveSets = {Inf(4,1), [1;2;Inf(6,1)], [Inf;1;Inf;2;Inf(4,1)]};
    for i = 1:numel(objectiveSets)
        objectives = objectiveSets{i};
        populationSize = numel(objectives);
        [fitness,fronts] = ndSort(populationSize,objectives,zeros(populationSize,2));
        fitness = crdDist(fitness,fronts);
        verifyFalse(testCase,any(isnan(fitness(:,end))))
        verifyEqual(testCase,fitness(:,2),objectives(fitness(:,1)))
        for seed = 1:20
            rng(seed,'twister')
            [a,b] = tuSelectionMO(fitness,populationSize,2);
            verifyTrue(testCase,all(ismember([a b],1:populationSize)))
        end
        % With every candidate in the tournament, the best finite score
        % must win; an Inf penalty must never outrank a finite score.
        if any(isfinite(objectives))
            [~,best] = min(objectives);
            [a,b] = tuSelectionMO(fitness,populationSize,populationSize);
            verifyEqual(testCase,[a b],repmat(best,1,populationSize))
        end
    end
end

function testCrossoverUsesAllParentPairs(testCase)
    cp = struct('niter',10,'selMethod',2,'bounds',[0 100]);
    % Identical parents within each pair make the children exact, regardless
    % of the random blend. Each selected pair must be used once.
    children = cmReproCl([10;20;30],6,[1 2 3],[1 2 3],1,1, ...
        0,0,0,2,1,1,2,@randPopMC,struct(),cp);
    verifyEqual(testCase,children,[10;10;20;20;30;30])
end

function testProbabilityOnlyCalibration(testCase)
    [data,cp] = fixture;
    cp.calPar = 2;
    pop = [0.1 0.2 0.3 0.4;0.4 0.3 0.2 0.1];
    for i = 1:2
        [adapted,settings] = updateDataPop(data,cp,pop,i);
        verifyEqual(testCase,settings.bfpList,pop(i,:)')
        verifyEqual(testCase,adapted,data)
    end
end

function testCombinedCalibration(testCase)
    [data,cp] = fixture;
    cp.calPar = 3; cp.btrOPF = 1;
    [adapted,settings] = updateDataPop(data,cp,[1.5 0.1 0.2 0.3 0.4],1);
    verifyEqual(testCase,settings.bfpList,[0.1;0.2;0.3;0.4])
    verifyEqual(testCase,adapted.branch(:,6:8),1.5*data.branch(:,6:8))
    verifyEqual(testCase,adapted.branch(:,MPTool.brch.PMIN:MPTool.brch.QMAXT), ...
        data.branch(:,MPTool.brch.PMIN:MPTool.brch.QMAXT))
end

function testFourProbabilityBounds(testCase)
    [data,cp] = fixture;
    cp.calPar = 2; cp.bfp = [0.1 0.2 0.3 0.4]; cp.bfpb = [0.01 0.8];
    evalc('[~,settings] = updateStructs(data,cp);');
    verifyEqual(testCase,settings.bounds,repmat([0.01 0.8],4,1))
end

function testVoltageGroupCalibration(testCase)
    [data,cp] = fixture;
    cp.calPar = 1; cp.bv = [110;220;110;Inf]; cp.bvNR = [110;220;Inf];
    for opf = [0 1]
        cp.btrOPF = opf;
        adapted = updateDataPop(data,cp,[1.1 1.2 1.3],1);
        verifyEqual(testCase,adapted.adjustedRating(:,6:8), ...
            data.adjustedRating(:,6:8).*[1.1;1.2;1.1;1.3],'AbsTol',1e-12)
        if opf
            verifyEqual(testCase,adapted.branch(:,6:8), ...
                data.branch(:,6:8).*[1.1;1.2;1.1;1.3],'AbsTol',1e-12)
        else
            verifyEqual(testCase,adapted.branch,data.branch)
        end
    end
end

function testCalibrationSingleObjectiveSavedData(testCase)
    [data,cp,r] = fixture;
    cp.calPar = 3; cp.btrOPF = 1;
    pop = [1.5 0.1 0.2 0.3 0.4];
    before = rng;
    result = outMCgj(data,cp,pop,0,0,r,struct());
    verifyEqual(testCase,rng,before) % Reporting must not redraw contingencies.
    verifyEqual(testCase,result.data.branch(:,6:8),1.5*data.branch(:,6:8))
    verifyEqual(testCase,result.data.adjustedRating(:,6:8),1.5*data.adjustedRating(:,6:8))
    verifyEqual(testCase,result.dnsMw,r.dnsMw)
    verifyEqual(testCase,result.bestSolution,pop)
end

function testCalibrationMultiObjectiveSavedData(testCase)
    [data,cp,r] = fixture;
    cp.calPar = 1; cp.btrOPF = 0;
    pop = [1;1.5;2]; obj = [0 10;4 4;10 0];
    [f,fronts] = ndSort(3,obj,zeros(3,2)); f = crdDist(f,fronts);
    r = repmat(r,3,1); r(2).dnsMw = [30;40];
    before = rng;
    result = outMCnsga(data,cp,pop,f,obj,r,struct());
    verifyEqual(testCase,rng,before)
    verifyEqual(testCase,result.BCS,1.5)
    verifyEqual(testCase,result.data.branch,data.branch)
    verifyEqual(testCase,result.data.adjustedRating(:,6:8),1.5*data.adjustedRating(:,6:8))
    verifyEqual(testCase,result.dnsMw,[30;40])
end

function testCalibrationProbabilityReportingDoesNotResample(testCase)
    [data,cp,r] = fixture; cp.calPar = 2;
    before = rng;
    result = outMCgj(data,cp,[0.1 0.2 0.3 0.4],0,0,r,struct());
    verifyEqual(testCase,rng,before)
    verifyEqual(testCase,result.data,data)
end

function testPlanningSingleObjectiveSavedRatings(testCase)
    [data,cp,r] = fixture;
    cp.selMethod = 1; cp.expType = 1;
    pop = [1 0 0 1];
    expanded = data.branch([1 1 2 3 4 4],:);
    stages.outage = {{1},{[]}};
    r.branchProfile = branchImportanceProfile(expanded,{{1,[]}},r.dnsMw, ...
        stages,[1 10],zeros(0,2),1,[]);
    result = outEPgj(data,cp,pop,0,0,r,struct());
    verifyEqual(testCase,result.data.adjustedRating,data.adjustedRating([1 1 2 3 4 4],:))
    verifyEqual(testCase,result.costEP,100+400)
    verifyEqual(testCase,result.branchProfile,r.branchProfile)
    verifyEqual(testCase,result.branchProfile.branch,result.branch)
end

function testPlanningMultiObjectiveSavedRatings(testCase)
    [data,cp,r] = fixture;
    cp.selMethod = 1; cp.expType = 1;
    pop = [0 1 0 0]; obj = [0 200];
    expanded = data.branch([1 2 2 3 4],:);
    stages.outage = {{1},{[]}};
    r.branchProfile = branchImportanceProfile(expanded,{{1,[]}},r.dnsMw, ...
        stages,[1 10],zeros(0,2),1,[]);
    [f,fronts] = ndSort(1,obj,[0 0]); f = crdDist(f,fronts);
    result = outEPnsga(data,cp,pop,f,obj,r,struct());
    verifyEqual(testCase,result.data.adjustedRating,data.adjustedRating([1 2 2 3 4],:))
    verifyEqual(testCase,result.costEP,200)
    verifyEqual(testCase,result.branchProfileND,{r.branchProfile})
    verifyEqual(testCase,result.branchProfile.branch,result.branch)
end

function testCandidateOnlyPlanningOutputMapping(testCase)
    [data,cp,r] = fixture;
    cp.selMethod = 1; cp.expType = 2; cp.popsize = 1;
    data.branchCand = data.branch([1 3],:);
    % Concatenated order is [existing 2,4; candidates 1,3].
    cp.idxCand = [3 1 4 2];
    result = outEPgj(data,cp,[1 2],0,0,r,struct());
    verifyEqual(testCase,result.bestSolution,[1 0 2 0])
    verifyEqual(testCase,result.data.adjustedRating, ...
        data.adjustedRating([1 1 2 3 3 3 4],:))
    verifyEqual(testCase,result.costEP,700)
end

function testPhysicalCalibrationWorkflow(testCase)
    [data,cp] = physicalFixture;
    cp.dnsCutoffMW = .05;
    cp.selMethod = 2; cp.calPar = 1; cp.btrOPF = 0;
    cp.bounds = [1.1 1.5]; cp.btrb = cp.bounds; cp.popsize = 4; cp.niter = 1;
    cp.axTitle = {'DNS discrepancy','Line-outage discrepancy'};
    for method = {'GA','Jaya','NSGAII'}
        cp.SOA = method{1}; rng(51,'twister');
        evalc('r = runMC(data,cp,[],@fitFunMC,@randPopMC);');
        verifyEqual(testCase,r.obj,zeros(size(r.obj)),'AbsTol',1e-8)
        verifyEqual(testCase,r.dnsMw(:),[0;315],'AbsTol',1e-8)
        verifyEqual(testCase,r.dnsCutoffMW,.05)
        if strcmp(cp.SOA,'NSGAII'), alpha = r.BCS(1); else, alpha = r.bestSolution(1); end
        verifyEqual(testCase,r.data.adjustedRating(:,6:8), ...
            data.adjustedRating(:,6:8)*alpha,'AbsTol',1e-10)
        verifyEqual(testCase,r.data.branch,data.branch)
    end

    % A historical record supplies blackout sizes and a line-count PMF,
    % just like WECC. The default method has only one calibration objective.
    cp.Ref = struct('dnsNo',1,'dnsMw',315,'nlf',[],'pdfL',[0.5;0.5]);
    originalReference = cp.Ref;
    evalc('[~,checked] = updateStructs(data,cp);');
    verifyEqual(testCase,checked.SOA,'NSGAII')
    verifyEqual(testCase,checked.Ref,originalReference)
    for method = {'GA','Jaya','NSGAII'}
        cp.SOA = method{1}; rng(51,'twister');
        evalc('r = runMC(data,cp,[],@fitFunMC,@randPopMC);');
        verifySize(testCase,r.obj,[cp.popsize 1])
        verifyEqual(testCase,r.obj,zeros(cp.popsize,1),'AbsTol',1e-8)
        verifyEqual(testCase,r.dnsMw(:),[0;315],'AbsTol',1e-8)
        verifyEqual(testCase,r.dnsMetrics.mean.simulation,157.5,'AbsTol',1e-8)
        verifyTrue(testCase,r.dnsMetrics.distance.blackoutOnly)
        verifyEqual(testCase,cp.Ref,originalReference)
    end

    % Exercise NSGA-II's displayed progress and final result, too.
    previousVisibility = get(groot,'DefaultFigureVisible');
    addTeardown(testCase,@() set(groot,'DefaultFigureVisible',previousVisibility))
    set(groot,'DefaultFigureVisible','off')
    cp.fPath = pwd;
    cp.dispRe = 1;
    output = evalc('r = runMC(data,cp,[],@fitFunMC,@randPopMC);');
    verifyTrue(testCase,contains(output,'blackout events only'))
    verifySize(testCase,r.progres.storeobjBCS,[cp.niter 1])
    verifyFalse(testCase,isfield(r.progres,'storeBestObj2'))

    % Remove the generator outage: all candidates now retain demand and
    % have Inf DNS scores. NSGA-II must complete without inventing a fit.
    cp.contGenList = {{[],[]}};
    cp.niter = 2;
    rng(51,'twister')
    output = evalc('r = runMC(data,cp,[],@fitFunMC,@randPopMC);');
    verifyEqual(testCase,r.obj,Inf(cp.popsize,1))
    verifyEqual(testCase,r.dnsMw(:),[0;0],'AbsTol',1e-8)
    verifyEqual(testCase,r.dnsMetrics.mean.simulation,0,'AbsTol',1e-8)
    verifyEqual(testCase,r.progres.storeobjBCS,Inf(cp.niter,1))
    verifyFalse(testCase,any(isnan(r.fitness),'all'))
    verifyTrue(testCase,contains(output,'No simulated blackouts'))
    verifyEqual(testCase,cp.Ref,originalReference)

    % Full DC calibration must use the log score and retain the safe event.
    cp.SOA = 'GA'; cp.niter = 1; cp.logDNS = true;
    cp.contGenList = {{[],(1:3)'}};
    cp.Ref = struct('dnsNo',0.1,'dnsMw',31.5,'nlf',[]);
    for method = [4 6 7]
        cp.distM = method;
        output = evalc('r = runMC(data,cp,[],@fitFunMC,@randPopMC);');
        if method == 4
            expected = 100; % separated Euclidean supports
        else
            expected = 1; % one decade between the blackout sizes
        end
        verifyEqual(testCase,r.obj,expected*ones(cp.popsize,1),'AbsTol',1e-8)
        verifyEqual(testCase,r.dnsMw(:),[0;315],'AbsTol',1e-8)
        verifyEqual(testCase,r.dnsMetrics.mean.simulation,157.5,'AbsTol',1e-8)
        verifyTrue(testCase,r.dnsMetrics.distance.logDNS)
        verifyTrue(testCase,contains(output,'comparison uses log10(DNS)'))
    end
end

function testPhysicalPlanningObjectives(testCase)
    [data,cp] = physicalFixture;
    cp.selMethod = 1; cp.expType = 1; cp.popsize = 3;
    cp.maxConnect = 1; cp.maxLines = 2; cp.budget = 150;
    cp.penFactor1 = 10; cp.penFactor2 = 2;
    pop = zeros(3,size(data.branch,1)); pop(2,1) = 3; pop(3,6) = 1;
    cp.SOA = 'GA';
    evalc('[obj,co] = fitFunEP(data,pop,cp);');
    verifyEqual(testCase,obj,zeros(3,1),'AbsTol',1e-8)
    % Costs 0,300,600. Candidate 2 also exceeds the two-line allowance by 1.
    verifyEqual(testCase,co,[0;310;900])
    cp.SOA = 'NSGAII';
    evalc('[obj,co] = fitFunEP(data,pop,cp);');
    verifyEqual(testCase,obj,[0 0;0 300;0 600],'AbsTol',1e-8)
    % NSGA-II trades cost against security; the budget is a GA/Jaya penalty.
    verifyEqual(testCase,co,[0 0;1 1;0 0])
end

function testQuietJaya(testCase)
    checkOptimizer(testCase,'Jaya')
end

function testQuietNSGAII(testCase)
    checkOptimizer(testCase,'NSGAII')
end

function testGAResultAlignment(testCase)
    checkOptimizer(testCase,'GA')
end

function checkOptimizer(testCase,method)
    cp = struct('popsize',6,'niter',2,'selMethod',2,'bounds',[0 1;0 1], ...
        'dispRe',0,'SOA',method,'axTitle',{{'a','b'}});
    figures = findall(groot,'Type','figure');
    optimizer = str2func(['run' method]); rng(42,'twister');
    evalc('r = optimizer(struct(),cp,@objective,@randPopMC,@collect);');
    verifyEqual(testCase,findall(groot,'Type','figure'),figures)
    verifyTrue(testCase,all(r.pop>=0 & r.pop<=1,'all'))
    for i = 1:cp.popsize
        verifyEqual(testCase,r.samples(i).candidate,r.pop(i,:))
    end
    if strcmp(method,'NSGAII')
        verifyEqual(testCase,r.obj,[sum(r.pop.^2,2) sum((r.pop-1).^2,2)],'AbsTol',1e-12)
        verifySize(testCase,r.progress.storeBCS,[cp.niter 2])
    else
        verifyEqual(testCase,r.obj,sum(r.pop.^2,2),'AbsTol',1e-12)
        verifyEqual(testCase,r.fitness(1),min(r.fitness))
        verifyLessThanOrEqual(testCase,diff(r.progress.minc),0)
    end
end

function testLargerPlanningTopologyReplay(testCase)
    [~,cp] = fixture; cp.selMethod = 1; cp.contType = 1; cp.nC = 1;
    for name = {'case39','case118'}
        data = MPTool.ensureBranchColumns(loadcase(name{1}));
        options = mpoption('verbose',0,'out.all',0,'exp.use_legacy_core',1);
        data = MPTool.runDcPF(data,options);
        data.gen(:,35) = 0; data.gen(:,26) = 1; data.gen(:,27:28) = 100;
        data.branch(:,6:8) = repmat(max(100,1.5*abs(data.branch(:,14))),1,3);
        data.adjustedRating = data.branch;
        data.hourlyDemandBus = data.bus(:,3); data.hourlyDemandBusQ = data.bus(:,4);
        data.powerOutputDI = data.gen(:,2); data.powerOutputND = [];
        data.reserves = []; data.disMethod = 'AC'; data.UFLStable = [1 1.5 .9;1.5 2 .8;2 2.5 .7];
        n = size(data.branch,1); cp.bfpList = (1:n)'/n;
        cp.contBranchList = {{[1;ceil(n/2);n]}};
        cp.contGenList = {{[]}}; cp.contGenListDer = {cell(2,1)};
        pop = zeros(1,n); pop([1 ceil(n/2) n]) = [1 2 1];
        [adapted,settings] = updateDataPop(data,cp,pop,1);
        % Construct expected lineage by walking original rows, independently
        % of updateBranch/updateProbabList index arithmetic.
        lineage = repelem((1:n)',1+pop');
        originalRows = [1;cumsum(1+pop(1:end-1))'+1];
        verifyEqual(testCase,adapted.branch,data.branch(lineage,:))
        verifyEqual(testCase,settings.bfpList,cp.bfpList(lineage))
        verifyEqual(testCase,settings.contBranchList{1}{1},originalRows([1 ceil(n/2) n]))
        expected = data; expected.branch = data.branch(lineage,:);
        expected.adjustedRating = expected.branch;
        events = {[],originalRows([1 ceil(n/2) n])};
        evalc('a = cfsDC(adapted,cp,events,{[],[]},cell(2,2),1);');
        evalc('b = cfsDC(expected,cp,events,{[],[]},cell(2,2),1);');
        verifyEqual(testCase,a.dnsMwBus,b.dnsMwBus,'AbsTol',1e-7)
        verifyEqual(testCase,sum(a.dnsMwBus(:,1)),0,'AbsTol',1e-7)
        fprintf('%s planning replay: %d branches, 4 additions, DNS %s MW\n', ...
            name{1},n,mat2str(sum(a.dnsMwBus,1),8))
    end
end

function [obj,co,samples] = objective(~,pop,cp)
    obj = sum(pop.^2,2); co = zeros(size(pop,1),1);
    if strcmp(cp.SOA,'NSGAII')
        obj(:,2) = sum((pop-1).^2,2); co(:,2) = 0;
    end
    samples = struct('candidate',num2cell(pop,2));
end

function [data,cp] = physicalFixture
    [~,cp] = fixture;
    data = MPTool.ensureBranchColumns(loadcase('case9'));
    data = MPTool.runDcPF(data,mpoption('verbose',0,'out.all',0,'exp.use_legacy_core',1));
    data.gen(:,35) = 0; data.gen(:,26) = 1; data.gen(:,27:28) = 100;
    data.genDI = data.gen; data.genND = zeros(0,size(data.gen,2));
    data.adjustedRating = data.branch;
    data.branch(:,22) = (10:10:90)'; data.branch(:,23) = 10;
    data.adjustedRating(:,22:23) = data.branch(:,22:23);
    data.hourlyDemandBus = data.bus(:,3); data.hourlyDemandBusQ = data.bus(:,4);
    data.powerOutputDI = data.gen(:,2); data.powerOutputND = [];
    data.reserves = []; data.disMethod = 'AC';
    data.UFLStable = [1 1.5 .9;1.5 2 .8;2 2.5 .7];
    data.restorationTime = typicalValues.restorationTime;
    cp.zones = 1; cp.zoneRes = 0; cp.saveRef.DL = 0;
    cp.contBranchList = {{[],[]}};
    cp.contGenList = {{[],(1:3)'}}; cp.contGenListDer = {cell(2,2)};
    cp.bfpList = repmat(.1,9,1); cp.gfpList = repmat(.1,3,1); cp.gdpList = zeros(3,1);
    cp.Ref = struct('dnsNo',[0;1],'dnsMw',[0;315],'nlf',[0;0], ...
        'numC',2,'zeroDNSOmitted',false,'zeroNLFOmitted',false);
end

function r = collect(~,~,pop,fitness,obj,samples,progress)
    r = struct('pop',pop,'fitness',fitness,'obj',obj,'samples',samples,'progress',progress);
end

function [data,cp,r] = fixture
    cp = struct('f0',50,'S_area',0,'D_coeff',1,'zoneCoeff',10, ...
        'ocMethod',1,'combReservs',0,'hidProb',0,'legacyMatpower',1, ...
        'gfp',0,'gfpDer',0,'SOA','GA','bfpb',[0.01 0.8]);
    cp.selMethod = 2; cp.calPar = 1; cp.btr = 1; cp.btrb = [0.5 2];
    cp.btrOPF = 0; cp.bfp = [0.1 0.2 0.3 0.4];
    cp.nH = 1; cp.nC = 2; cp.contType = 1; cp.simHours = 1;
    cp.contSel = 1; cp.contBranchSel = 1; cp.contGenSel = 0; cp.contGenSelDer = 0;
    cp.contZone = []; cp.contGeog = 0; cp.zones = [1 2];
    cp.failBranchParams = []; cp.failGenParams = [];
    cp.symMod = 'DC'; cp.fcMethod = 1; cp.reservIn = 0; cp.parall = 0;
    cp.hidFail = 0; cp.branTripType = 0; cp.dispRe = 0; cp.branFailMethod = 1;
    cp.dnsResType = 2; cp.epRiskPolicy = 'distance'; cp.seasonalRateType = 0;
    cp.rateType = 6; cp.oltc.enable = 0;
    cp.Ref = struct('dnsNo',[.1;.2],'dnsMw',[10;20],'nlf',[1;2], ...
        'numC',2,'zeroDNSOmitted',false,'zeroNLFOmitted',false);
    data.bus = zeros(5,13); data.bus(:,1) = (10:10:50)';
    data.bus(:,10) = 220; data.bus(:,11) = [1;1;2;2;2];
    data.branch = zeros(4,34); data.branch(:,1:2) = [10 20;20 30;30 40;40 50];
    data.branch(:,6:8) = repmat([100;200;300;400],1,3);
    data.branch(:,11) = 1; data.branch(3,9) = 1; data.branch(4,MPTool.brch.TYPE) = 1;
    data.branch(:,MPTool.brch.COST) = [10;20;30;40];
    data.branch(:,MPTool.brch.LENGTH) = 10;
    data.branch(4,MPTool.brch.PMIN:MPTool.brch.QMAXT) = [-100 100 -20 20 -30 30];
    data.adjustedRating = data.branch;
    data.gen = zeros(1,35); data.gen(1) = 10; data.UFLStable = []; data.reserves = [];
    r = struct('dnsNo',[.1;.2],'dnsMw',[10;20],'lineTripped',[1;2], ...
        'Risk',struct('totalRisk',1),'riskDiff',0,'lineDNSList',zeros(0,2), ...
        'lineFreList',zeros(0,2),'stageTotal',struct(),'wos',1,'wds',2);
end

function cleanup(scratch,oldFolder)
    cd(oldFolder)
    rmdir(scratch,'s')
end
