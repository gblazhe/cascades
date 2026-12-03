function tests = testListEPShortlist
% Shortlist arithmetic and real AC/DC list-EP regression checks.
% 27.11.2026 B.Gjorgiev: isolated fixture DNS units from local settings (assisted by Codex, Astra 6.0)
    tests = functiontests(localfunctions);
end

function setupOnce(testCase)
    root = fileparts(fileparts(mfilename('fullpath')));
    oldPath = path; oldFolder = pwd; oldRng = rng; oldWarning = warning;
    addTeardown(testCase,@() path(oldPath))
    addTeardown(testCase,@() rng(oldRng))
    addTeardown(testCase,@() warning(oldWarning))
    scratch = tempname; mkdir(scratch);
    addTeardown(testCase,@() cleanup(scratch,oldFolder))
    addpath(root)
    for folder = {'01_Run_models_&_methods','02_CFS_model_AC_&_DC', ...
            '04_Expansion_methods','08_Data_structures','09_Hours&contingencies', ...
            '11_Post_processing','12_Function_difference','14_Support_functions'}
        addpath(genpath(fullfile(root,folder{1})))
    end
    cd(root)
    [workspace,connection] = estabConn([],1);
    model = CascadesModule(workspace,connection,2,1);
    location = setPSpath('Test_Fixture',1);
    model.cp.fPath = location.fPath; model.cp.lfName = location.lfName;
    model.cp.simHours = 1; model.cp.contBranchList = {{93,[]}};
    model.cp.contGenList = {{[],[]}}; model.cp.contGenListDer = {cell(2,2)};
    model.cp.symMod = 'AC'; model.cp.parall = 0; model.cp.dispRe = 0;
    model.cp.selMethod = 0; model.cp.reservIn = 0; model.cp.hidFail = 0;
    model.cp.dnsResType = 2;
    model.cp.branTripType = 0; model.cp.saveRef.HC = 0; model.cp.saveRef.DL = 0;
    model.cp.oltc.enable = 0;
    % The shortlist regression uses its original, unconverted AC baseline.
    model.cp.convDCAC = 0;
    evalc('model.run();');
    data = model.data; cp = model.cp; r = model.res.cfsResults;
    if isfield(cp,'assignSR'), cp = rmfield(cp,'assignSR'); end
    % Uniform synthetic costs isolate one-/two-step search decisions.
    data.branch(:,22:23) = 1;
    data.adjustedRating(:,22:23) = 1;
    cp.bfpList = (1:size(data.branch,1))'*1e-5;
    cp.strategy = 4; cp.epShortlistSize = 3; cp.numNB = 1;
    cp.contType = 1; cp.candinterRem = 0; cp.budget = 1; cp.noUpgs = [];
    cp.epRiskPolicy = 'mean-cvar'; cp.cvarLevel = 0.5;
    cp.epRisk = struct('meanTolerance',0,'cvarTolerance',0,'minTailSamples',1);
    cp.Ref = struct('dnsMw',r.dnsMw,'dnsNo',r.dnsNo,'nlf',r.lineTripped, ...
        'numC',numel(r.dnsMw),'zeroDNSOmitted',false,'zeroNLFOmitted',false);
    r.lineDNSList = [1 20;93 10]; r.lineFreList = [2 10];
    testCase.TestData.data = data; testCase.TestData.cp = cp; testCase.TestData.results = r;
    cd(scratch)
end

function testRoundRobinAndLimit(testCase)
    [data,cp,r,risk,settings] = fixture;
    [systems,branches,~,sources] = listEPShortlist(data,cp,r,risk,settings,Inf,data);
    verifyEqual(testCase,cellfun(@(b) b(1),branches),[1 4 2 5 3])
    verifyEqual(testCase,sources,{'DNS','overload','DNS','overload','DNS'})
    verifyEqual(testCase,numel(systems),5)
    cp.epShortlistSize = 1;
    [~,branches] = listEPShortlist(data,cp,r,risk,settings,Inf,data);
    verifyEqual(testCase,branches,{1})
    cp = rmfield(cp,'epShortlistSize');
    [systems,~,~,~] = listEPShortlist(data,cp,r,risk,settings,Inf,data);
    verifyEqual(testCase,numel(systems),5)
end

function testParallelDeduplicationAndLineage(testCase)
    [data,cp,r,risk,settings] = fixture;
    data.branch(4,:) = data.branch(1,:);
    data.adjustedRating(4,:) = data.adjustedRating(1,:);
    r.lineDNSList = [1 6;4 5;2 4;3 3]; r.lineFreList = [];
    [systems,branches,maps] = listEPShortlist(data,cp,r,risk,settings,Inf,data);
    verifyEqual(testCase,cellfun(@(b) b(1),branches),[1 2 3])
    for i = 1:numel(systems)
        verifyEqual(testCase,systems{i}(maps{i}.oldToNew,:),data.branch)
        verifyEqual(testCase,remapAdjustedRating(data.branch,data.adjustedRating,systems{i},maps{i}), ...
            data.adjustedRating(maps{i}.newToOld,:))
    end
    % Different adjusted limits are different investments, despite equal nominal rows.
    data.adjustedRating(4,6:8) = 2*data.adjustedRating(4,6:8);
    [~,branches] = listEPShortlist(data,cp,r,risk,settings,Inf,data);
    verifyEqual(testCase,cellfun(@(b) b(1),branches),[1 4 2 3])
end

function testBatchSizeAndAffordability(testCase)
    [data,cp,r,risk,settings] = fixture;
    cp.numNB = 2;
    data.branch(:,22) = [9;4;3;8;2;1];
    [systems,branches] = listEPShortlist(data,cp,r,risk,settings,10,data);
    verifyEqual(testCase,branches{1},1) % Only the first member of [1;2] fits.
    verifyEqual(testCase,branches{2},[4;5])
    verifyEqual(testCase,branches{3},[2;3])
    for i = 1:numel(branches)
        verifyLessThanOrEqual(testCase,costOfEP(data.branch(branches{i},:)),10)
        verifyEqual(testCase,size(systems{i},1),size(data.branch,1)+numel(branches{i}))
    end
    [systems,branches] = listEPShortlist(data,cp,r,risk,settings,0.5,data);
    verifyEmpty(testCase,systems); verifyEmpty(testCase,branches)
end

function testCrossBorderFilterIncludesTail(testCase)
    [data,cp,r,risk,settings] = fixture;
    data.branchInfoTable = table(data.branch(:,1),data.branch(:,2),[0;0;0;0;0;1], ...
        'VariableNames',{'FromNodeNum','ToNodeNum','Ind_CrossBorder'});
    cp.candinterRem = 1; settings.policy = 'mean-cvar';
    risk.meanTargetMet = true; risk.cvarTargetMet = false;
    cp.contBranchList = {{6,2}}; r.dnsMw = [100;10];
    [~,branches,~,sources] = listEPShortlist(data,cp,r,risk,settings,Inf,data);
    verifyFalse(testCase,any(cellfun(@(b) any(b==6),branches)))
    verifyFalse(testCase,any(strcmp(sources,'tail'))) % Sole tail initiator excluded.
end

function testTailFractionTiesAndEventOrder(testCase)
    cp = struct('dnsResType',2,'contBranchList',{{{1,[2 2]},{[3;4],[]}}});
    r.dnsMw = [0;60;60;100];
    % Upper 37.5% = 1.5 events. The 100-MW generator-only event has no
    % branch initiator; the remaining half-event is shared across both ties.
    rank = listEPTailRanking(cp,r,4,0.625);
    verifyEqual(testCase,rank,[2 15;3 15;4 15],'AbsTol',1e-12)
end

function testTailUnitsLevelAndZeros(testCase)
    cp = struct('dnsResType',1,'contBranchList',{{{1,2,3,[]}}});
    r.dnsMw = [1000;100;10;0]; r.dnsNo = [0.1;0.5;0.9;0];
    verifyEqual(testCase,listEPTailRanking(cp,r,3,0.75),[3 0.9])
    verifyEqual(testCase,listEPTailRanking(cp,r,3,0.5),[3 0.9;2 0.5])
    cp.dnsResType = 2;
    verifyEqual(testCase,listEPTailRanking(cp,r,3,0.75),[1 1000])
    r.dnsMw(:) = 0;
    verifyEmpty(testCase,listEPTailRanking(cp,r,3,0.99))
end

function testTailAlignmentErrors(testCase)
    cp = struct('dnsResType',2,'contBranchList',{{{1,2}}}); r.dnsMw = 10;
    verifyError(testCase,@() listEPTailRanking(cp,r,2,0.9),'Cascades:EPTailEventAlignment')
    cp.contBranchList = {{3}};
    verifyError(testCase,@() listEPTailRanking(cp,r,2,0.9),'Cascades:InvalidContingencyBranchIndex')
end

function testTailOnlyDuringCVaRRecovery(testCase)
    [data,cp,r,risk,settings] = fixture;
    cp.contBranchList = {{6,1}}; r.dnsMw = [100;1];
    settings.policy = 'mean-cvar'; risk.meanTargetMet = true; risk.cvarTargetMet = false;
    [~,branches,~,sources] = listEPShortlist(data,cp,r,risk,settings,Inf,data);
    verifyEqual(testCase,branches{1},6); verifyEqual(testCase,sources{1},'tail')
    risk.meanTargetMet = false;
    [~,branches,~,sources] = listEPShortlist(data,cp,r,risk,settings,Inf,data);
    verifyEqual(testCase,branches{1},1); verifyFalse(testCase,any(strcmp(sources,'tail')))
    settings.policy = 'distance';
    [~,branches] = listEPShortlist(data,cp,r,[],settings,Inf,data);
    verifyEqual(testCase,branches{1},1)
end

function testInvalidSearchSettings(testCase)
    [data,cp,r,risk,settings] = fixture;
    for bad = {0,-1,1.5,Inf,NaN,[2 3],'5'}
        cp.epShortlistSize = bad{1};
        verifyError(testCase,@() listEPShortlist(data,cp,r,risk,settings,Inf,data), ...
            'Cascades:InvalidEPShortlistSize')
    end
    cp.epShortlistSize = 5; cp.contType = 2;
    verifyError(testCase,@() listEPShortlist(data,cp,r,risk,settings,Inf,data), ...
        'Cascades:ShortlistRequiresRetainedContingencies')
    cp = testCase.TestData.cp; cp.contType = 2;
    verifyError(testCase,@() runEPlist(testCase.TestData.data,cp,testCase.TestData.results,[],[]), ...
        'Cascades:ShortlistRequiresRetainedContingencies')
end

function testRealACWinnerBothPolicies(testCase)
    data = testCase.TestData.data; originalCp = testCase.TestData.cp;
    initial = testCase.TestData.results;
    for policy = {'mean-cvar','distance'}
        cp = originalCp; cp.epRiskPolicy = policy{1};
        cp.selMethod = 1; cp.expMethod = 2;
        result = quiet(@() runMethod(data,cp,initial));
        verifyEqual(testCase,numel(result.epIterations),1)
        entry = result.epIterations(1);
        verifyEqual(testCase,numel(entry.candidates),3)
        means = []; tails = []; distances = [];
        for i = 1:3
            [expanded,~,~,map] = updateBranchList(data.branch,entry.candidates(i).branchRows,[],[]);
            adapted = data; adapted.branch = expanded;
            adapted.adjustedRating = data.adjustedRating(map.newToOld,:);
            trialCp = mapEvents(cp,map);
            trial = quiet(@() runCFS(adapted,trialCp,[]));
            means(i) = mean(trial.dnsMw); %#ok<AGROW>
            tails(i) = max(trial.dnsMw); %#ok<AGROW> % Two events, CVaR50.
            distances(i) = trial.disDiff(1); %#ok<AGROW>
            verifyEqual(testCase,entry.candidates(i).meanDNS,means(i),'AbsTol',1e-8)
            verifyEqual(testCase,entry.candidates(i).disDiff,trial.disDiff,'AbsTol',1e-8)
        end
        if strcmp(policy{1},'mean-cvar')
            ordered = sortrows([means' tails' (1:3)'],[1 2 3]); expected = ordered(1,3);
        else
            [~,expected] = max(distances);
        end
        verifyEqual(testCase,entry.winner,expected)
        verifyEqual(testCase,result.showBran,entry.candidates(expected).addedBranches)
        verifyEqual(testCase,result.costEP,1)
        verifyEqual(testCase,result.branchProfile.branch,result.branch)
        verifyEqual(testCase,result.epStatus.stopReason,"the expansion budget is exhausted")
        verifyEqual(testCase,entry.branchBefore,data.branch)
    end
end

function testRealACTailRecoveryAndSuccessiveMappings(testCase)
    data = testCase.TestData.data; cp = testCase.TestData.cp;
    initial = testCase.TestData.results;
    peak = max(initial.dnsMw);
    cp.Ref.dnsMw = repmat(0.75*peak,2,1);
    cp.Ref.dnsNo = cp.Ref.dnsMw/sum(data.hourlyDemandBus(:,1));
    cp.budget = 2;
    result = quiet(@() runEPlist(data,cp,initial,[],[]));
    verifyEqual(testCase,numel(result.epIterations),2)
    verifyEqual(testCase,result.epIterations(1).selectionMode,"CVaR recovery")
    verifyEqual(testCase,result.epIterations(1).baselineMetrics.cvarLevel,cp.cvarLevel)
    verifyEqual(testCase,result.epIterations(1).candidates(1).source,'tail')
    expected = data.branch; ratings = data.adjustedRating; replayCp = cp;
    for entry = result.epIterations
        verifyEqual(testCase,entry.branchBefore,expected)
        selected = entry.candidates(entry.winner).branchRows;
        [next,~,~,map] = updateBranchList(expected,selected,[],[]);
        ratings = remapAdjustedRating(expected,ratings,next,map);
        replayCp = mapEvents(replayCp,map); expected = next;
    end
    verifyEqual(testCase,result.branch,expected)
    verifyEqual(testCase,result.adjustedRating,ratings)
    verifyEqual(testCase,result.contBranchList,replayCp.contBranchList)
    verifyEqual(testCase,result.bfpList,replayCp.bfpList)
end

function testNoExpansionAndUnaffordableExits(testCase)
    data = testCase.TestData.data; cp = testCase.TestData.cp;
    initial = testCase.TestData.results;
    cp.budget = 0;
    result = quiet(@() runEPlist(data,cp,initial,[],[]));
    verifyEmpty(testCase,result.showBran); verifyEmpty(testCase,result.epIterations)
    verifyTrue(testCase,result.epStatus.targetMet)
    cp.budget = 0.5;
    result = quiet(@() runEPlist(data,cp,initial,[],[]));
    verifyEmpty(testCase,result.showBran); verifyEmpty(testCase,result.epIterations)
    verifyEqual(testCase,result.epStatus.stopReason,"the remaining budget cannot fund any shortlist candidate")
    initial.lineDNSList = []; initial.lineFreList = [];
    result = quiet(@() runEPlist(data,cp,initial,[],[]));
    verifyEmpty(testCase,result.epIterations)
end

function testNewSettingIgnoredByLegacyStrategies(testCase)
    data = testCase.TestData.data; cp = testCase.TestData.cp;
    initial = testCase.TestData.results;
    for policy = {'distance','mean-cvar'}
        cp.epRiskPolicy = policy{1};
        for strategy = 0:3
            cp.strategy = strategy; cp.epShortlistSize = 5;
            before = quiet(@() runEPlist(data,cp,initial,[],[]));
            cp.epShortlistSize = 'unused';
            after = quiet(@() runEPlist(data,cp,initial,[],[]));
            verifyEqual(testCase,after,before)
            verifyFalse(testCase,isfield(after,'epIterations'))
        end
    end
end

function testDCAndNormalizedSearch(testCase)
    data = testCase.TestData.data; cp = testCase.TestData.cp;
    cp.symMod = 'DC'; cp.dnsResType = 1;
    initial = quiet(@() runCFS(data,cp,[]));
    cp.Ref.dnsNo = initial.dnsNo; cp.Ref.dnsMw = initial.dnsMw;
    initial.lineDNSList = [1 20;93 10]; initial.lineFreList = [2 10];
    result = quiet(@() runEPlist(data,cp,initial,[],[]));
    verifyEqual(testCase,numel(result.epIterations(1).candidates),3)
    verifyEqual(testCase,result.epRisk.mean.simulation,mean(result.dnsNo),'AbsTol',1e-10)
    winner = result.epIterations(1).winner;
    verifyEqual(testCase,result.epIterations(1).candidates(winner).meanDNS,mean(result.dnsNo),'AbsTol',1e-10)
end

function [data,cp,r,risk,settings] = fixture
    data.branch = zeros(6,50);
    data.branch(:,1:2) = [(1:6)' (2:7)'];
    data.branch(:,6:8) = 100; data.branch(:,11) = 1; data.branch(:,22:23) = 1;
    data.adjustedRating = data.branch;
    cp = struct('epShortlistSize',5,'numNB',1,'contType',1,'candinterRem',0, ...
        'dnsResType',2,'bfpList',0.01*ones(6,1));
    r = struct('lineDNSList',[1 30;2 20;3 10],'lineFreList',[4 30;5 20;6 10]);
    risk = struct('meanTargetMet',false,'cvarTargetMet',false);
    settings = struct('policy','distance','cvarLevel',0.99);
end

function cp = mapEvents(cp,map)
    for h = 1:numel(cp.contBranchList)
        for e = 1:numel(cp.contBranchList{h})
            ids = cp.contBranchList{h}{e};
            cp.contBranchList{h}{e} = reshape(map.oldToNew(ids),size(ids));
        end
    end
    cp.bfpList = cp.bfpList(map.newToOld,:);
end

function result = quiet(callback)
    evalc('result = callback();');
end

function cleanup(scratch,oldFolder)
    cd(oldFolder)
    rmdir(scratch,'s')
end
