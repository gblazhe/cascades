function tests = testZonalControl
% Analytical regressions with nonzero exchanges and disconnected zone parts.
% Expected dispatches follow lossless active-power balances, not saved outputs.
% 16.11.2026 B.Gjorgiev: fragment inheritance and coupled exchange checks (assisted by Codex, Astra 6.0)
% 17.11.2026 B.Gjorgiev: full zonal entry without supplied dispatch (assisted by Codex, Astra 6.0)
    tests = functiontests(localfunctions);
end

function setupOnce(t)
    root = fileparts(fileparts(mfilename('fullpath')));
    oldPath = path; addTeardown(t,@() path(oldPath));
    for folder = {'02_CFS_model_AC_&_DC','08_Data_structures','14_Support_functions'}
        addpath(genpath(fullfile(root,folder{1})))
    end
end

function testStandaloneZonalPreparationWithoutDispatch(t)
    % Start with the requested control method, before createDS corrects zones.
    % A lossless case9 has 315 MW demand and enough generation in every mode.
    root = fileparts(fileparts(mfilename('fullpath')));
    oldFolder = pwd; oldPath = path;
    scratch = tempname; mkdir(scratch);
    addTeardown(t,@() restoreStandalone(oldFolder,oldPath,scratch));
    cd(root); addpath(genpath(root));
    [workspace,connection] = estabConn([],1);
    model = CascadesModule(workspace,connection,1,1);
    m = loadcase('case9'); m.branch(:,3) = 0;
    m.bus(:,11) = [1;2;3;1;1;2;2;3;3];
    m.gen(:,10) = 0;
    savecase(fullfile(scratch,'System.m'),m);
    hourlyDemandBus = m.bus(:,3);
    save(fullfile(scratch,'hourlyDemandBus.mat'),'hourlyDemandBus');
    cp = model.cp; cp.fPath = scratch; cp.lfName = 'ZonalPreparation';
    cp.simHours = 1; cp.nH = 1; cp.nC = 1;
    cp.contBranchList = {{[]}}; cp.contGenList = {{[]}};
    cp.contGenListDer = {{[];[]}};
    cp.bfpList = zeros(9,1); cp.gfpList = zeros(3,1); cp.gdpList = zeros(3,1);
    cp.selMethod = 0; cp.parall = 0; cp.dispRe = 0;
    cp.saveRef.HC = 0; cp.saveRef.DL = 0; cp.reservIn = 0;
    cp.Ref = struct('dnsMw',[],'dnsNo',[],'nlf',[]); cp.comRef = {};
    cp.hidFail = 0; cp.branTripType = 0; cp.oltc.enable = 0;
    cp.ocMethod = 1; cp.zoneCoeff = 10; cp.zoneRes = 1; cp.zones = [];
    cp.minTailSamples = 1; cp.useResidualDNS = false;
    cd(scratch);
    for mode = {'DC','AC'}
        for legacy = [0 1]
            for method = 1:3
                cp.symMod = mode{1}; cp.legacyMatpower = legacy; cp.fcMethod = method;
                model.cp = cp;
                evalc('model.run();');
                verifyFalse(t,isfield(model.data,'disMethod'));
                verifyEmpty(t,model.data.powerOutputDI);
                verifyEqual(t,unique(model.data.bus(:,11)),[1;2;3]);
                verifyEqual(t,sum(model.data.hourlyDemandBus),315);
                verifyEqual(t,model.res.cfsResults.dnsMw,0,'AbsTol',1e-5);
                verifyEqual(t,model.res.cfsResults.lineTripped,0);
            end
        end
    end
end

function restoreStandalone(folder,savedPath,scratch)
    cd(folder); path(savedPath); rmdir(scratch,'s');
end

function testDisconnectedZoneRetainsEquipmentOrder(t)
    m = fixture(false);
    [~,~,~,zones] = identifyZones(m,2,0.1,2,2,3,14,16,11,11,1);
    z = zones{1};
    % Zone 1 has two internal components and two units at bus 30.
    % The extraction must retain parent row order, including co-located units.
    verifyEqual(t,z.bus,m.bus(1:4,:));
    verifyEqual(t,z.genDI,m.genDI(1:3,:));
    verifyEqual(t,z.genND,m.genND);
    verifyEqual(t,z.baseMVA,100);
    verifyEqual(t,z.gencost,m.gencost([1:3 5:6],:));
end

function testOfflineInternalLineDoesNotConnectZone(t)
    m = network([10;20;30;40],[1;1;2;2],[20;30;0;0], ...
        [30;40],[20;30],[10 20;10 30;20 40;30 40]);
    m.branch(1,11) = 0;
    m.disMethod = 'DC';
    % The two load buses have separate live connections into zone 2.
    % Their offline internal line cannot hold zone 1 together.
    for mode = [1 2]
        for method = [2 3]
            [out,zones,~,parts] = identifyZones(m,method,.1,mode,2,3,14,16,11,11,1);
            verifyEqual(t,unique(out.bus(:,11)),2);
            verifyEqual(t,zones(:,1),2);
            verifyEqual(t,parts{1}.bus(:,1),m.bus(:,1));
            verifyEqual(t,parts{1}.gen,m.gen);
            verifyEqual(t,out.branch,m.branch);
        end
    end
end

function testInitialDCSheddingPreservesStages(t)
    m = network([1;2;3],[1;1;2],[0;80;0],[1;3],[60;20],[1 3;1 2]);
    m.branch(2,6) = 45; m.adjustedRating = m.branch;
    m.hourlyDemandBus = m.bus(:,3); m.powerOutputDI = [];
    m.powerOutputND = []; m.reserves = [];
    cp = settings;
    for residual = [false true]
        cp.useResidualDNS = residual;
        for method = 1:3
            cp.fcMethod = method;
            message = evalc('out = cfsDC(m,cp,{[],2},{[],[]},cell(2,2),1);');
            % 60% of 80 MW exceeds the 45 MW feeder rating; 55% fits.
            expected = [36 80]; if residual, expected(2) = 36; end
            verifyEqual(t,sum(out.dnsMwBus,1),expected,'AbsTol',1e-5);
            verifyEqual(t,out.stageTotal.dnsBusStage{1}{end},[0;36;0],'AbsTol',1e-5);
            verifyEqual(t,sum(out.stageTotal.dnsBusStage{2}{end}),expected(2),'AbsTol',1e-5);
            verifyEqual(t,out.rvrUsed(:,:,1),zeros(2,6),'AbsTol',1e-6);
            verifySubstring(t,message,'Load shedding is performed at hour 1');
        end
    end
end

function testHangingFragmentsRetainDistinctNeighbours(t)
    % Zone 1 has a connected pair and two singleton fragments after outages.
    m = network([10;20;30;40;50;60;70;80],[1;1;1;1;2;2;3;3], ...
        [0;20;10;15;0;20;0;20],[10;50;70],[20;30;35], ...
        [10 20;20 30;20 40;30 50;40 70;50 60;70 80;10 50;10 70]);
    m.disMethod = 'DC';
    for ac = [false true]
        initial = solve(m,ac); initial = splitGen(initial);
        [initial,parent,buses] = identifyZones(initial,2,.1,2-ac,2,3,14,16,11,11,1);
        broken = initial; broken.branch([2 3],11) = 0;
        for method = [2 3]
            [out,zones,~,parts] = identifyZones(broken,method,.1,2-ac,2,3,14,16,11,11,1);
            verifyEqual(t,out.bus(:,11),[1;1;2;3;2;2;3;3]);
            for j=1:numel(parts)
                verifyEqual(t,parts{j}.bus(:,1),out.bus(out.bus(:,11)==zones(j,1),1));
            end
            % Former internal branches now cross zone boundaries. Including
            % their parent flows leaves each new zone exactly self-balanced.
            imports = scheduledZoneExchange(out,zones,buses,.1,6);
            verifyEqual(t,imports,zeros(3,1),'AbsTol',1e-6);
            [controlled,dns,~,black] = control(broken,buses,parent,ac,method,1,0,500);
            verifyEqual(t,controlled.gen(:,2),broken.gen(:,2),'AbsTol',1e-6);
            verifyEqual(t,controlled.bus(:,3),broken.bus(:,3),'AbsTol',1e-6);
            verifyEqual(t,[dns black],[0 0],'AbsTol',1e-6);
            verifyEqual(t,sum(controlled.gen(:,2)),sum(controlled.bus(:,3)),'AbsTol',1e-6);
        end
        % An explicit zone extraction must retain singleton buses as well.
        isolated = broken; isolated.bus(:,11) = [1;1;9;9;2;2;3;3];
        fragment = independentZone(isolated,9,11,11,1);
        verifyEqual(t,fragment.bus(:,1),[30;40]);
        verifyEmpty(t,fragment.gen);
    end
end

function testExchangeReductionPropagatesThroughChain(t)
    for ac = [false true]
      for method = [2 3]
       for labels = {[1;1;2;2;3;3],[3;3;2;2;1;1]}
        m = network((10:10:60)',labels{1},[0;20;0;10;0;40], ...
            [10;30;50],[60;10;0],[10 20;30 40;50 60;10 30;30 50]);
        m = solve(m,ac); m = splitGen(m);
        [m,zones,buses] = identifyZones(m,method,.1,2-ac,2,3,14,16,11,11,1);
        m.bus(6,3)=0;
        for scheduled = [0 1]
            [out,dns,used,black] = control(m,buses,zones,ac,method,1,scheduled,500);
            % Original transfers 1->2->3 are 40 MW each. Losing zone 3's
            % 40 MW demand removes its import. Zone 2 absorbs 10 MW by
            % turning down locally, then passes the remaining 30 MW upstream.
            verifyEqual(t,out.gen(:,2),[30;0;0],'AbsTol',1e-6);
            verifyEqual(t,out.bus(:,3),m.bus(:,3),'AbsTol',1e-6);
            verifyEqual(t,[dns used black],[0 40 0],'AbsTol',1e-6);
        end
       end
      end
    end
end

function testExchangeReductionsStayWithinExistingTransfers(t)
    m = network((10:10:60)',[1;1;2;2;3;3],[0;20;0;10;0;40], ...
        [10;30;50],[60;10;0],[10 20;30 40;50 60;10 30;30 50]);
    m = splitGen(m);
    [~,~,~,parts] = identifyZones(m,2,.1,2,2,3,14,16,11,11,1);
    % Zone 1 loses 100 MW of output. Its 40 MW export can be withdrawn,
    % leaving 60 MW for local recovery; the obligation cannot reverse.
    parts{1}.genDI(:,2) = 0; parts{1}.genDI(:,9) = 0;
    zones = [1 60 2;2 0 2;3 40 2];
    pairs = [1 2 40 -40 0;2 3 40 -40 0];
    imports = balanceZoneExchanges(zones,parts,[-40;0;40],pairs,0,500);
    verifyEqual(t,imports,[0;-40;40],'AbsTol',1e-9);
    verifyEqual(t,sum(imports),0,'AbsTol',1e-9);

    % A closed transfer cycle must propagate a 10 MW import reduction,
    % retaining the 20 MW circulation and the available local turndown.
    parts{1}.genDI(:,2) = 20; parts{1}.genDI(:,9) = 100;
    parts{2}.genDI(:,2) = 0;
    zones(:,2) = [-20;10;0];
    pairs = [1 2 40 -40 0;2 3 30 -30 0;1 3 -20 20 0];
    imports = balanceZoneExchanges(zones,parts,[-20;10;10],pairs,0,500);
    verifyEqual(t,imports,[-10;10;0],'AbsTol',1e-9);
    % Explicit singleton extraction works even when every branch is offline.
    m.branch(:,11) = 0;
    one = extractIslands(m,{4},1);
    verifyEqual(t,one.bus,m.bus(4,:)); verifyEmpty(t,one.gen);
end

function testZonalRedispatchPreservesBusAndUnitIdentity(t)
    for ac = [false true]
        for method = [2 3]
            for oc = [1 2 3]
                m = fixture(ac);
                [~,zones,buses] = identifyZones(m,method,0.1,2-ac,2,3,14,16,11,11,1);
                m.bus(4,3) = m.bus(4,3)+10;
                [out,dns,used,black] = control(m,buses,zones,ac,method,oc,1,500);
                verifyEqual(t,out.bus(:,3:4),m.bus(:,3:4),'AbsTol',1e-7);
                verifyTrue(t,all(isfinite(out.bus(:,3:4)),'all'));
                % Ten MW split with ramp weights 1:2:3 inside zone 1.
                verifyEqual(t,out.genDI(:,2),m.genDI(:,2)+[10/6;20/6;5;0],'AbsTol',1e-7);
                verifyEqual(t,out.genDI(:,[1 9 10 27 28]),m.genDI(:,[1 9 10 27 28]));
                verifyEqual(t,out.genND(:,[1 2]),m.genND(:,[1 2]),'AbsTol',1e-7);
                verifyEqual(t,[dns used black],[0 10 0],'AbsTol',1e-7);
            end
        end
    end
end

function testHourlyScheduledExchangeSurvivesLineOutage(t)
    for ac = [false true]
        m = fixture(ac);
        % Duplicate a tie. Losing one circuit changes flow routing, but no
        % load, generation, or lossless zonal balancing obligation changes.
        m.branch(end+1,:) = m.branch(4,:);
        m.adjustedRating = m.branch;
        m.hourlyDemandBus = m.bus(:,3); m.hourlyDemandBusQ = m.bus(:,4);
        m.powerOutputDI = m.genDI(:,2); m.powerOutputND = m.genND(:,2);
        m.reserves = []; m.disMethod = 'AC';
        % Source market inputs need not contain precomputed power flows.
        if ~ac, m.branch(:,14:17) = 0; end
        cp = settings;
        for method = 1:3
            cp.fcMethod = method;
            if ac && method > 1, m.branch(:,14:17) = 0; end
            if ac, run = @cfsAC; else, run = @cfsDC; end
            evalc('out = run(m,cp,{size(m.branch,1)},{[]},cell(2,1),1);');
            verifyEqual(t,out.dnsMwBus,zeros(6,1),'AbsTol',1e-6);
            verifyEqual(t,out.rvrUsed,zeros(size(out.rvrUsed)),'AbsTol',1e-5);
            verifyEqual(t,out.numLineTripped,[zeros(5,1);1]);
            verifyEqual(t,out.reserveDemand{1}.peakMW,zeros(1,6),'AbsTol',1e-5);
        end
    end
end

function testInitialACRecoveryContinuesThroughOutages(t)
    m = fixture(true); m.branch(:,4) = 2; m.bus(:,13) = 0.5;
    opt = mpoption('verbose',0,'out.all',0,'exp.use_legacy_core',1);
    verifyFalse(t,logical(MPTool.runPFBase(m,opt).success));
    % A radial 40+j8 MW load behind X=2 pu needs
    % 1-4*X*Q/baseMVA-4*(X*P/baseMVA)^2 >= 0 at V=1.
    % The first feasible 5% loading step is 50% (55% is infeasible).
    for fraction = [.55 .5]
        disc = 1-8*(8*fraction/100)-16*(40*fraction/100)^2;
        verifyEqual(t,disc>=0,fraction==.5);
    end
    m.adjustedRating = m.branch;
    m.hourlyDemandBus = m.bus(:,3)*[1 .4];
    m.hourlyDemandBusQ = m.bus(:,4)*[1 .4];
    m.powerOutputDI = m.genDI(:,2)*[1 .4];
    m.powerOutputND = m.genND(:,2)*[1 .4];
    m.disMethod = 'AC'; m.reserves = [];
    cp = settings; cp.convDCAC = 1; cp.simHours = [1 2]; cp.rateType = [6 6];
    for scheduled = [false true]
        cp.reservIn = scheduled;
        if scheduled
            m.reserves = struct('Rtwo_pos',10*ones(4,2),'Rthr_pos',20*ones(4,2), ...
                'Rtwo_neg',5*ones(4,2),'Rthr_neg',5*ones(4,2));
        end
        for residual = [false true]
            cp.useResidualDNS = residual;
            for method = 1:3
                cp.fcMethod = method;
                for hour = 1:2
                    expected = [47.5 57.5;0 8];
                    if residual, expected = [47.5 47.5;0 0]; end
                    message = evalc('out = cfsAC(m,cp,{[],3},{[],[]},cell(2,2),hour);');
                    verifyEqual(t,sum(out.dnsMwBus,1),expected(hour,:),'AbsTol',1e-5);
                    verifyEqual(t,out.numLineTripped,[zeros(5,1),[0;0;1;0;0]]);
                    verifyEqual(t,out.rvrUsed(:,:,1),zeros(4,6),'AbsTol',1e-6);
                    verifyEqual(t,out.reserveDemand{1}.peakMW,zeros(1,6),'AbsTol',1e-6);
                    if hour==1
                        verifySubstring(t,message,'Initial AC power-flow recovery at hour 1');
                        verifyEqual(t,sum(out.stageTotal.dnsBusStage{1}{1}),47.5,'AbsTol',1e-6);
                    end
                    verifyEqual(t,sum(out.stageTotal.dnsBusStage{2}{end}),expected(hour,2),'AbsTol',1e-5);
                end
            end
        end
        % Repeating with no saved flows must have the same recovery outcome.
        m.branch(:,14:17) = 0;
    end
end

function testConversionRecoveryCompleteWorkflow(t)
    root = fileparts(fileparts(mfilename('fullpath'))); addpath(genpath(root));
    scratch = tempname; mkdir(scratch);
    cleanup = onCleanup(@() rmdir(scratch,'s')); %#ok<NASGU>
    m = network([1;2;3],[1;1;2],[0;80;0],[1;3],[60;20],[1 3;1 2]);
    m.bus(2,4) = 40; m.branch(2,7) = 45; m.adjustedRating = m.branch;
    m.hourlyDemandBus = repmat(m.bus(:,3),1,2);
    m.hourlyDemandBusQ = repmat(m.bus(:,4),1,2);
    m.powerOutputDI = repmat(m.genDI(:,2),1,2); m.powerOutputND = [];
    m.disMethod = 'DC'; m.reserves = []; m.restorationTime = typicalValues.restorationTime();
    original = m;
    oldFolder = pwd; addTeardown(t,@() cd(oldFolder)); cd(root);
    cp = configStandAlone(1); cd(oldFolder); overrides = settings;
    for name = fieldnames(overrides)', cp.(name{1}) = overrides.(name{1}); end
    cp.convDCAC = 1; cp.symMod = 'AC'; cp.dispRe = 0; cp.selMethod = 0;
    cp.zones = [1 2]; cp.zoneRes = 1; cp.nH = 2; cp.nC = 2;
    cp.simHours = [1 2]; cp.rateType = [6 7];
    cp.contBranchList = {{[],2},{[],2}}; cp.contGenList = {{[],[]},{[],[]}};
    cp.contGenListDer = {cell(2,2),cell(2,2)};
    cp.bfpList = .001*ones(2,1); cp.gfpList = .001*ones(2,1); cp.gdpList = cp.gfpList;
    cp.Ref = struct('dnsMw',[],'dnsNo',[],'nlf',[]); cp.comRef = {}; cp.minTailSamples = 1;
    cp.saveRef.HC = 0; cp.saveRef.DL = 0;
    % Hour 2 has an 80+j40 load behind a 45 MVA feeder. No generation
    % redispatch can serve full demand within that rating.
    scheduled = m;
    scheduled.gen(2,26) = 0; scheduled.gen(2,35) = 204;
    scheduled.genDI = scheduled.gen(1,:); scheduled.genND = scheduled.gen(2,:);
    scheduled.powerOutputDI = m.powerOutputDI(1,:); scheduled.powerOutputND = m.powerOutputDI(2,:);
    [raw,start] = cfsAC(scheduled,cp,{[]},{[]},cell(2,1),2);
    verifyTrue(t,raw.dcDispatchRetained);
    verifyEqual(t,start.disMethod,'DC');
    verifyEqual(t,start.gen(:,[2 3 6 8:10]),scheduled.gen(:,[2 3 6 8:10]));
    verifyEqual(t,start.genND(:,2),20); verifyEqual(t,start.genDI(:,2),60);
    verifyEqual(t,start.bus(:,3:4),scheduled.bus(:,3:4));
    verifyEqual(t,start.gencost,scheduled.gencost);
    verifyEqual(t,start.branch(:,1:13),scheduled.branch(:,1:13));
    for method = 1:3
      cp.fcMethod = method;
      for residual = [false true]
        cp.useResidualDNS = residual;
        % In both hours the empty event serves the original demand. An
        % outage disconnecting the entire load counts only in total DNS.
        message = evalc('result = runCFS(m,cp,[]);');
        expected = [0;80;0;80];
        if residual, expected = zeros(4,1); end
        verifyEqual(t,result.dnsMw,expected,'AbsTol',1e-4);
        verifyEqual(t,result.dnsNo,expected/80,'AbsTol',1e-6);
        verifyEqual(t,cell2mat(result.wds.dnsStage(end)),max(expected),'AbsTol',1e-4);
        verifyEqual(t,result.lineTripped(:),[0;1;0;1]);
        verifySubstring(t,message,'Retaining supplied DC setpoints');
        verifyEqual(t,result.dcDispatchRetainedHours,2);
        events = result.reserveResults.balancingRecords.events;
        for event = [1 3]
            verifyEqual(t,events{event}.peakMW,zeros(1,6),'AbsTol',1e-6);
        end
        verifyEqual(t,result.reserveResults.reserveUsedAll(:,:,[1 3]),zeros(2,6,2),'AbsTol',1e-6);
        filename = fullfile(scratch,'recovered.mat'); save(filename,'result');
        restored = load(filename,'result'); verifyEqual(t,restored.result,result);
        verifyEqual(t,m,original); % profiles, limits and original branch identities
      end
    end
    % Missing market dispatch still uses the original OPF/shedding path.
    m.powerOutputDI = []; m.branch(2,6) = 45;
    cp.nH = 1; cp.simHours = 1; cp.rateType = 6; cp.useResidualDNS = false;
    cp.contBranchList = cp.contBranchList(1); cp.contGenList = cp.contGenList(1);
    cp.contGenListDer = cp.contGenListDer(1);
    message = evalc('result = runCFS(m,cp,[]);');
    verifyEqual(t,result.dnsMw,[40;80],'AbsTol',1e-4);
    verifySubstring(t,message,'Load shedding is performed at hour 1');
    verifyEqual(t,result.reserveResults.reserveUsedAll(:,:,1),zeros(2,6),'AbsTol',1e-6);
end

function testSplitRetainsOnlyItsOwnScheduledTies(t)
    for ac = [false true]
        m = splitFixture(ac);
        for method = [2 3]
            [~,zones,buses] = identifyZones(m,method,0.1,2-ac,2,3,14,16,11,11,1);
            m.branch(end,11) = 0;
            children = extractIslands(m);
            for k = 1:numel(children)
                child = children{k};
                [out,dns,used,black] = control(child,buses,zones,ac,method,1,0,500);
                verifyEqual(t,out.bus(:,3),child.bus(:,3),'AbsTol',1e-7);
                verifyEqual(t,out.gen(:,2),child.gen(:,2),'AbsTol',1e-7);
                verifyEqual(t,[dns used black],[0 0 0],'AbsTol',1e-7);
            end
        end
    end
end

function testHourlyMixedScheduledFlows(t)
    for ac = [false true]
        m = fixture(ac);
        converter = zeros(1,50);
        converter([1 2 11 14 16 24:34]) = [30 60 1 8 8 1 1 1 0 60 -100 100 -100 100 0 0];
        % Deliberately unsorted, with a DC link first and a redundant AC tie
        % last. MATPOWER rejoins AC/DC rows in endpoint order after solving.
        m.branch = [converter;m.branch;m.branch(4,:)];
        m.adjustedRating = m.branch;
        m.hourlyDemandBus = m.bus(:,3); m.hourlyDemandBusQ = m.bus(:,4);
        m.powerOutputDI = m.genDI(:,2); m.powerOutputND = m.genND(:,2);
        m.reserves = []; m.disMethod = 'AC'; cp = settings;
        for method = [2 3]
            cp.fcMethod = method;
            if ac, run = @cfsAC; else, run = @cfsDC; end
            evalc('out = run(m,cp,{7},{[]},cell(2,1),1);');
            verifyEqual(t,out.dnsMwBus,zeros(6,1),'AbsTol',1e-6);
            verifyEqual(t,out.rvrUsed,zeros(size(out.rvrUsed)),'AbsTol',1e-5);
            verifyEqual(t,out.numLineTripped,[zeros(6,1);1]);
            verifyEqual(t,out.reserveDemand{1}.peakMW,zeros(1,6),'AbsTol',1e-5);
        end
    end
end

function testZonalOverloadCorrection(t)
    originalWarning = warning; addTeardown(t,@() warning(originalWarning));
    warning('off','MATLAB:nearlySingularMatrix');
    warning('off','MATLAB:singularMatrix');
    for ac = [false true]
        for method = [2 3]
            for oc = [2 3]
              for otherZoneChange = [0 -10 10]
                % The final case retains 10 MW of shedding in zone 1.
                % Hybrid assistance intentionally has a different obligation.
                if otherZoneChange > 0 && method == 3, continue, end
                m = weakFeeder(ac);
                [~,zones,buses] = identifyZones(m,method,0.1,2-ac,2,3,14,16,11,11,1);
                increase = 20-10*(otherZoneChange < 0);
                m.bus(2,3) = 20+otherZoneChange;
                m.bus(4,3) = 20+increase;
                [out,dns,used,black] = control(m,buses,zones,ac,method,oc,0,500);
                verifyFalse(t,logical(black));
                verifyTrue(t,all(isfinite(out.bus(:,3:4)),'all'));
                verifyTrue(t,all(isfinite(out.gen(:,2))));
                verifyEqual(t,sum(out.gen(:,2)),sum(out.bus(:,3)),'AbsTol',1e-5);
                verifyEqual(t,dns,sum(m.bus(:,3)-out.bus(:,3)),'AbsTol',1e-5);
                verifyEqual(t,used,sum(abs(out.gen(:,2)-m.gen(:,2))),'AbsTol',1e-5);
                solved = solve(out,ac);
                % The 5 MW feeder limits active delivery from unit 3.
                % With no other upward capability, at least increase-5 MW
                % is shed. The opposing case has zero net initial imbalance.
                verifyLessThanOrEqual(t,abs(solved.branch(end,14)),5+1e-4);
                verifyGreaterThanOrEqual(t,sum(m.bus(:,3)-out.bus(:,3)),increase-5-1e-4);
                verifyEqual(t,out.bus(2,3),min(20,20+otherZoneChange),'AbsTol',1e-6);
              end
            end
        end
    end
end

function testLocalCharacteristicAfterPumpDisconnection(t)
    for ac = [false true]
        for method = [2 3]
            m = network([10;20;30;40],[1;1;2;2],[0;20;0;20], ...
                [10;30;10],[30;30;-20],[10 20;30 40;10 30]);
            m.gen(:,29) = [5;0;0]; m.gen(3,10) = -100;
            m = solve(m,ac); m = splitGen(m);
            [~,zones,buses] = identifyZones(m,method,0.1,2-ac,2,3,14,16,11,11,1);
            m.bus(2,3) = 57;
            FC = frequencyCharacteristic(m,50,0);
            [out,dns,~,black] = control(m,buses,zones,ac,method,1,1,FC);
            % The 37 MW deficit disconnects the 20 MW pump. At zero output
            % its dispatchable 100 MW capacity joins the current local curve:
            % 17/(3*100/(0.05*50)) = 0.1417 Hz, below the emergency switch.
            % Only 5 scheduled MW may then respond; 12 MW must be shed.
            verifyEqual(t,out.gen(:,2),[35;30;0],'AbsTol',1e-7);
            verifyEqual(t,out.bus(:,3),[0;45;0;20],'AbsTol',1e-7);
            verifyEqual(t,[dns black],[12 0],'AbsTol',1e-7);
        end
    end
end

function testImportReductionAfterDemandLoss(t)
    for ac = [false true]
        for method = [2 3]
            for scheduled = [0 1]
                for pump = [0 5]
                    m = network([10;20;30;40],[1;1;2;2],[0;20;0;20], ...
                        [10;30;20],[10;30+pump;-pump],[10 20;30 40;10 30]);
                    m.gen(3,[9 10 29 30]) = [0 -pump 0 0];
                    m = solve(m,ac); m = splitGen(m);
                    [~,zones,buses] = identifyZones(m,method,0.1,2-ac,2,3,14,16,11,11,1);
                    for drop = [15 20]
                        m.bus(2,3) = 20-drop;
                        [out,dns,~,black] = control(m,buses,zones,ac,method,1,scheduled,500);
                        % The importer stops generation and retains enough imports
                        % for its remaining customers and its running pump.
                        verifyEqual(t,out.gen(:,2),[0;40-drop+pump;-pump],'AbsTol',1e-7);
                        verifyEqual(t,out.bus(:,3),m.bus(:,3),'AbsTol',1e-7);
                        verifyEqual(t,[dns black],[0 0],'AbsTol',1e-7);
                    end
                end
            end
        end
    end
end

function [out,dns,used,black] = control(m,buses,zones,ac,method,oc,scheduled,FC)
    opt = mpoption('verbose',0,'out.all',0,'exp.use_legacy_core',1, ...
        'opf.ac.solver','MIPS','opf.dc.solver','MIPS');
    if ac
        [out,dns,used,black] = frequencyControlAC(m,buses,1,0,0,scheduled,zones,method,oc,opt,opt, ...
            0,0,0.1,0,FC,1,1,3,4,2,3,9,10,8,29,30,31,32,27,28,11,14,16,6,26,11);
    else
        [out,dns,used,black] = frequencyControlDC(m,buses,0,0,scheduled,zones,method,oc,opt, ...
            0,0,0.1,0,FC,1,1,3,2,3,9,10,8,29,30,31,32,27,28,11,14,16,6,26,11);
    end
end

function m = fixture(ac)
    m = network([10;30;20;40;50;60],[1;1;1;1;2;2], ...
        [0;0;40;35;0;20],[30;10;30;50;30;10],[10;25;5;50;3;2], ...
        [10 20;30 40;50 60;10 50;30 50]);
    m.gen(5:6,26) = 0;
    m.bus([3 4 6],4) = [8;7;4];
    m = solve(m,ac); m = splitGen(m);
end

function m = weakFeeder(ac)
    m = network([10;20;30;40;50],[1;1;2;2;2], ...
        [0;20;0;20;0],[10;30;50],[20;20;0], ...
        [10 20;30 40;10 30;50 40]);
    m.gen(1:2,9) = 20; m.gen(:,29) = [0;0;30];
    m.branch(end,6:8) = 5;
    m = solve(m,ac); m = splitGen(m);
end

function m = splitFixture(ac)
    m = network((10:10:80)',repmat([1;1;2;2],2,1), ...
        repmat([0;20],4,1),(10:20:70)',[10;30;15;25], ...
        [10 20;30 40;50 60;70 80;10 30;50 70;30 70]);
    m = solve(m,ac); m = splitGen(m);
end

function m = network(ids,zones,pd,genBus,pg,ends)
    m.version = '2'; m.baseMVA = 100;
    m.bus = zeros(numel(ids),13); m.bus(:,1) = ids; m.bus(:,2) = 1;
    m.bus(ismember(ids,genBus),2) = 2; m.bus(1,2) = 3;
    m.bus(:,3) = pd; m.bus(:,7:8) = 1; m.bus(:,10) = 110;
    m.bus(:,11) = zones; m.bus(:,12) = 1.1; m.bus(:,13) = 0.9;
    m.gen = zeros(numel(pg),35); m.gen(:,1) = genBus; m.gen(:,2) = pg;
    m.gen(:,4:5) = repmat([1000 -1000],numel(pg),1);
    m.gen(:,6) = 1; m.gen(:,7) = 100; m.gen(:,8) = 1; m.gen(:,9) = 100;
    m.gen(:,26) = 1; m.gen(:,27:28) = repmat((1:numel(pg))',1,2);
    m.gen(:,29) = 30; m.gen(:,30) = pg;
    m.branch = zeros(size(ends,1),17); m.branch(:,1:2) = ends;
    m.branch(:,4) = 0.02; m.branch(:,6:8) = 1000; m.branch(:,11) = 1;
    m.branch(:,12) = -360; m.branch(:,13) = 360;
    m.gencost = repmat([2 0 0 2 1 0],numel(pg),1);
    m.UFLStable = [1 1.5 0.9;1.5 2 0.8;2 2.5 0.7];
    m = MPTool.ensureBranchColumns(m);
    m = splitGen(m);
end

function m = splitGen(m)
    m.genDI = m.gen(m.gen(:,26)==1,:);
    m.genND = m.gen(m.gen(:,26)==0,:);
    m.adjustedRating = m.branch;
end

function m = solve(m,ac)
    opt = mpoption('verbose',0,'out.all',0,'exp.use_legacy_core',1);
    if ac, m = MPTool.runPF(m,opt); else, m = MPTool.runDcPF(m,opt); end
    assert(m.success==1)
end

function cp = settings
    cp = struct('legacyMatpower',1,'enforceQLims',0,'reservIn',0,'combReservs',0, ...
        'parall',0,'simHours',1,'rateType',6,'fcMethod',1,'f0',50, ...
        'S_area',500,'D_coeff',0,'zoneCoeff',10,'ocMethod',1,'convDCAC',0, ...
        'hidFail',0,'hidProb',0,'branTripType',0,'branFailMethod',1);
    cp.oltc.enable = 0;
end
