% RUNCASCADESTESTS Run the automated Cascades verification suite.
% 26.10.2026 B.Gjorgiev: included signed-frequency carryover regression (assisted by Codex, Astra 6.0)
% 28.10.2026 B.Gjorgiev: updated branch profile presentation checks (assisted by Codex, Astra 6.0)
% 30.10.2026 B.Gjorgiev: checked GIF and probability plot isolation (assisted by Codex, Astra 6.0)
% 27.11.2026 B.Gjorgiev: verified historical DNS across distance methods (assisted by Codex, Astra 6.0)
%
% This is the public test entry point. Most tests are local functions below.
% Standalone iterative-UFLS, analytical CFS and larger benchmark tests can
% also be run independently without graphics or the shared fixture.
%
% The suite uses the frozen Test_Fixture for complete Cascades workflows
% and MATPOWER's bundled case9 for small input-processing and OLTC tests.
% It does not call runCascades.m, change configuration files, start a parallel
% pool, or require non-public code/data. Saved-result checks use temporary files.
% File-writing checks use unique system temporary folders and remove them
% afterwards; the repository is only read.
% A failed or incomplete test raises Cascades:TestsFailed, which gives
% MATLAB a nonzero process exit status.

executeSuite


% Discover and run the public tests, then report the overall result.
function executeSuite

    suite = functiontests(localfunctions);
    for file = {'testIterativeUFLS.m','testCFSCore.m','testCFSBenchmarks.m', ...
            'testCorrectiveOPF.m','testInterzoneReserves.m','testProtectionMixedLinks.m', ...
            'testSamplingRisk.m','testSamplingPaths.m','testGeographicalFeasibility.m','testPlanningCalibration.m', ...
            'testPlatformConsistency.m','testBranchImportanceProfile.m','testListEPShortlist.m','testDNSMode.m','testDNSCutoff.m', ...
            'testGIFPlotting.m','testReserveSizing.m','testReserveDemand.m','testScheduledReserves.m', ...
            'testFrequencyControl.m','testControlState.m','testZonalControl.m','testSharedFrequency.m','testMPOptions.m'}
        additional = testsuite(fullfile(fileparts(mfilename('fullpath')),file{1}));
        suite = [suite(:); additional(:)];
    end
    expectedTestCount = 311;
    if numel(suite) ~= expectedTestCount
        error('Cascades:UnexpectedTestCount', ...
            'Expected %d tests, but MATLAB discovered %d.', ...
            expectedTestCount, numel(suite))
    end

    % Use a silent runner for normal progress because the setup and teardown
    % functions below provide a shorter, clearer test-by-test display. Keep
    % the diagnostics plugin so failed assertions still show full details.
    runner = matlab.unittest.TestRunner.withNoPlugins;
    runner.addPlugin(matlab.unittest.plugins.DiagnosticsOutputPlugin( ...
        'OutputDetail', matlab.automation.Verbosity.Detailed));
    suiteTimer = tic;
    results = runner.run(suite);
    elapsedTime = toc(suiteTimer);

    nPassed = sum([results.Passed]);
    nFailed = sum([results.Failed]);
    nIncomplete = sum([results.Incomplete]);
    fprintf('Summary: %d passed, %d failed, %d incomplete (%.2f seconds).\n', ...
        nPassed, nFailed, nIncomplete, elapsedTime)

    if isempty(results) || ~all([results.Passed])
        error('Cascades:TestsFailed', ...
            'One or more Cascades tests failed or were incomplete.')
    end
end


%% Shared setup and cleanup
% Load Test_Fixture once and cache the data and deterministic AC result.
function setupOnce(testCase)
% The processed data and control parameters are reused by the tests. MATLAB
% structures use copy-on-write semantics, so each test can safely modify its
% local copy without changing the cached fixture.

    fprintf('Preparing shared Test_Fixture data and AC reference result...\n')

    testFile = mfilename('fullpath');
    repositoryRoot = fileparts(fileparts(testFile));

    % Save the caller's MATLAB environment and register its restoration
    % before changing anything. addTeardown also runs if a later setup step
    % fails, so an interactive user is not left in a modified environment.
    originalFolder = pwd;
    originalPath = path;
    originalRng = rng;
    originalWarning = warning;
    addTeardown(testCase, @() restoreEnvironment(originalFolder, ...
        originalPath, originalRng, originalWarning));
    testCase.TestData.repositoryRoot = repositoryRoot;

    cd(repositoryRoot)
    addpath(genpath(repositoryRoot))
    rng(0, 'twister')

    % Construct the documented standalone sample run. Explicit overrides
    % keep the fixture deterministic and independent of a user's local
    % configuration choices.
    [workspace, connection] = estabConn([], 1);
    cascades = CascadesModule(workspace, connection, 2, 1);
    systemPath = setPSpath('Test_Fixture', 1);
    cascades.cp.fPath = systemPath.fPath;
    cascades.cp.lfName = systemPath.lfName;

    % Test_Fixture stores source profile hour 347 as test hour 1. Pin the
    % associated sample event here so future edits to configSampleRun.m do
    % not silently change this test fixture or its expected results.
    cascades.cp.simHours = 1;
    cascades.cp.contBranchList = {{93}};
    cascades.cp.contGenList = {{[]}};
    cascades.cp.contGenListDer = {{[]; []}};
    cascades.cp.symMod = 'AC';
    cascades.cp.parall = 0;
    cascades.cp.dispRe = 0;
    cascades.cp.selMethod = 0;
    cascades.cp.dnsResType = 2; % fixture expectations use MW, regardless of local settings
    cascades.cp.reservIn = 0;
    cascades.cp.hidFail = 0;
    cascades.cp.branTripType = 0;
    cascades.cp.saveRef.HC = 0;
    cascades.cp.saveRef.DL = 0;
    cascades.cp.oltc.enable = 0;
    cascades.cp.oltc.diagnostics = 'summary';
    % Preserve the frozen, unconverted baseline used by historical risk/EP
    % assertions. Active per-hour AC conversion is tested separately below.
    cascades.cp.convDCAC = 0;

    % Cascades.run() exercises the public class entry point but, unlike
    % runCascades.m, does not clear the workspace or save a result file.
    runWithoutConsoleOutput(@() cascades.run());

    testCase.TestData.cascades = cascades;
    testCase.TestData.data = cascades.data;
    testCase.TestData.cp = cascades.cp;
    testCase.TestData.acResult = cascades.res.cfsResults;

    % Some reporting routines save relative to pwd. Contain those outputs
    % as well as explicit scratch files without requiring a writable checkout.
    workingFolder = tempname;
    mkdir(workingFolder)
    addTeardown(testCase,@() removeWorkingFolder(workingFolder,originalFolder))
    cd(workingFolder)

    fprintf('Shared test data are ready.\n\n')
end


%% Core AC and DC workflows
% Compare automatic conversion with an independently prepared per-hour call.
function testActiveDCToACConversion(testCase)
    data = testCase.TestData.data;
    cp = testCase.TestData.cp;
    cp = rmfield(cp,'convDCAC'); % omitted setting must use the active default
    m = setPQD(data,1,2,.98,3,4);
    m.gen(m.gen(:,26)==1,2) = data.powerOutputDI(:,1);
    if ~isempty(data.powerOutputND)
        m.gen(m.gen(:,26)==0,2) = data.powerOutputND(:,1);
    end
    opt = mpoption(initMPOptions(cp.legacyMatpower,cp.enforceQLims), ...
        'opf.ac.solver','MIPS','verbose',0,'out.all',0);
    prepared = dc2acLosses(m,'mips','NR',opt,2,3,9,10,29,31,8,0);
    prepared.powerOutputDI = prepared.gen(prepared.gen(:,26)==1,2);
    prepared.powerOutputND = prepared.gen(prepared.gen(:,26)==0,2);
    expected = runWithoutConsoleOutput(@() runCFS(prepared,cp));
    actual = runWithoutConsoleOutput(@() runCFS(data,cp));
    verifyEqual(testCase,actual.dnsMw,expected.dnsMw,'AbsTol',1e-6)
    verifyEqual(testCase,actual.lineTripped,expected.lineTripped)
    verifyEqual(testCase,actual.dnsMw,0,'AbsTol',1e-6)
    % An AC label bypasses the converter. Deliberately impossible DC repair
    % limits make this a gating check; no contingency/protection is evaluated.
    labelledAC = data; labelledAC.disMethod = 'AC'; labelledAC.gen(:,9) = 0;
    runWithoutConsoleOutput(@() cfsAC(labelledAC,cp,{[]},{[]},cell(2,1),1));

end

% Reproduce the deterministic Test_Fixture AC result and verify its input data.
function testACReferenceCase(testCase)
% The expected values were verified with MATLAB R2025b Update 5 and
% MATPOWER 8.1. Tolerances allow insignificant solver rounding without
% accepting a materially different cascade outcome.

    announceCase

    result = testCase.TestData.acResult;
    data = testCase.TestData.data;

    verifyEqual(testCase, result.dnsMw(1), 216.549974399351, ...
        'AbsTol', 1e-3)
    verifyEqual(testCase, result.dnsNo(1), 0.0394564258774292, ...
        'AbsTol', 1e-8)
    verifyEqual(testCase, result.lineTripped(1), 1)
    verifyEqual(testCase,result.branchProfile.branch,data.branch)
    verifyEqual(testCase,result.branchProfile.metrics.InitiatingSamples(93),1)
    verifyEqual(testCase,result.branchProfile.metrics.MeanDNS_MW(93), ...
        216.549974399351,'AbsTol',1e-3)
    verifyTrue(testCase, all(isfinite(result.dnsMw)))
    verifySize(testCase, result.reserveResults.reserveNeeds, [4 3])
    verifyFalse(testCase,result.dnsMetrics.hasReference)
    verifyTrue(testCase,result.dnsMetrics.hasSimulation)
    verifyEqual(testCase,result.dnsMetrics.mean.simulation,result.dnsMw(1), ...
        'AbsTol',1e-12)
    verifyEqual(testCase,result.dnsMetrics.cvar.simulation,result.dnsMw(1), ...
        'AbsTol',1e-12)

    % One simulated hour may contain several contingencies. In that shape,
    % cascade-stage rows represent events, not additional hour positions.
    multiEventCp = testCase.TestData.cp;
    multiEventCp.nH = 1;
    multiEventCp.nC = 4;
    multiEventCp.simHours = 1;
    multiEventCp.contBranchList = {{93, 94, 95, 96}};
    multiEventCp.contGenList = {{[], [], [], []}};
    multiEventCp.contGenListDer = {{[], [], [], []; [], [], [], []}};
    multiEventCp.rateType = MPTool.brch.RATE_A;
    multiEventCp.Ref = [];
    multiEventCp.parall = 0;
    multiEventCp.dispRe = 0;
    multiEventResult = runWithoutConsoleOutput(@() runCFS(data,multiEventCp));
    expectedDemand = sum(max(data.hourlyDemandBus(:,1),0));
    verifyEqual(testCase,numel(multiEventResult.dnsMw),4)
    verifyEqual(testCase,multiEventResult.wos.nH,[1 1])
    verifyEqual(testCase,multiEventResult.wds.nH,[1 1])
    verifyEqual(testCase,multiEventResult.wos.Demand,expectedDemand,'AbsTol',1e-9)
    verifyEqual(testCase,multiEventResult.wds.Demand,expectedDemand,'AbsTol',1e-9)

    % Selected-zone filtering must apply to every contingency column in a
    % single-hour run. Repeat the known nonzero event so the regression
    % exercises columns after the first one.
    zonalCp = multiEventCp;
    zonalCp.contBranchList = {{93, 93, 93, 93}};
    zoneNumbers = unique(data.bus(:,11));
    excludedDNS = arrayfun(@(zone) sum(result.dnsBusConMw( ...
        data.bus(:,11)~=zone,:),'all'),zoneNumbers);
    [excludedDNS,selectedZoneIdx] = max(excludedDNS);
    verifyGreaterThan(testCase,excludedDNS,0)
    zonalCp.zones = zoneNumbers(selectedZoneIdx);
    zonalCp.zoneRes = 2;
    zonalResult = runWithoutConsoleOutput(@() runCFS(data,zonalCp));
    selectedBus = data.bus(:,11) == zonalCp.zones;
    expectedZonalDNS = sum(zonalResult.extra.dnsBusConMw(selectedBus,:),1)';
    verifyEqual(testCase,zonalResult.dnsMw,expectedZonalDNS,'AbsTol',1e-10)
    % Primary importance lists still describe all zones. The companion must
    % not accidentally use the selected-zone display DNS as its numerator.
    verifyEmpty(testCase,zonalResult.branchProfile.zones)
    verifyEqual(testCase,zonalResult.branchProfile.metrics.InitiatingSamples(93),4)
    verifyEqual(testCase,zonalResult.branchProfile.metrics.MeanDNS_MW(93), ...
        mean(sum(zonalResult.extra.dnsBusConMw,1)),'AbsTol',1e-10)

    expectedLineDNS = zeros(size(data.branch,1),1);
    for i = 1 : zonalCp.nC
        contingency = zonalCp.contBranchList{1}{i};
        expectedLineDNS(contingency) = expectedLineDNS(contingency) + expectedZonalDNS(i);
    end
    verifyEqual(testCase,zonalResult.extra.lineDNSOccurZ,expectedLineDNS,'AbsTol',1e-10)
    [expectedLineDNSList,expectedLineFreList] = importanceListLine( ...
        zonalResult.extra.lineDNSOccurZ,zonalResult.extra.lineFreOccurZ);
    verifyEqual(testCase,zonalResult.extra.lineDNSListZ,expectedLineDNSList)
    verifyEqual(testCase,zonalResult.extra.lineFreListZ,expectedLineFreList)
    [expectedBusUnderList,expectedBusOverList] = importanceListBus( ...
        zonalResult.extra.busUnderOccurZ,zonalResult.extra.busOverOccurZ);
    verifyEqual(testCase,zonalResult.extra.busUnderListZ,expectedBusUnderList)
    verifyEqual(testCase,zonalResult.extra.busOverListZ,expectedBusOverList)

    % The line-occurrence helper uses the same row-wise filtering rule and
    % maps nonconsecutive external bus numbers before reading their zones.
    zoneFixture.bus = zeros(3,13);
    zoneFixture.bus(:,1) = [10; 20; 30];
    zoneFixture.bus(:,11) = [1; 1; 2];
    zoneFixture.branch = zeros(2,13);
    zoneFixture.branch(:,1:2) = [10 20; 20 30];
    [selectedLineTrips,excludedLines] = outOccZones( ...
        zoneFixture,11,2,[1 2 3; 4 5 6]);
    verifyEqual(testCase,excludedLines,[true; false])
    verifyEqual(testCase,selectedLineTrips,[4 5 6])

    % Test_Fixture retains IEEE118_RRE source hour 347 for 108 dispatchable
    % and 54 non-dispatchable units. These checks verify that the dedicated
    % one-hour fixture is loaded through the public input path.
    verifySize(testCase, data.hourlyDemandBus, [118 1])
    verifySize(testCase, data.powerOutputDI, [108 1])
    verifySize(testCase, data.powerOutputND, [54 1])
    verifyEqual(testCase, size(data.genDI, 1), 108)
    verifyEqual(testCase, size(data.genND, 1), 54)

    % Smoke-test the AC CFS and vulnerability result schemas through PRINT.
    printData = data;
    if isfield(printData,'coordinates'), printData = rmfield(printData,'coordinates'); end
    printCp = testCase.TestData.cp;
    printCp.fPath = tempname;
    printCp.dispRe = 1;
    cfsPrintOutput = evalc('PRINT(result,printData,printCp,0,2);');
    verifyTrue(testCase,contains(cfsPrintOutput,'The cascading failure risk is'))
    verifyTrue(testCase,contains(cfsPrintOutput,'No. events with DNS'))
    verifyFalse(testCase,contains(cfsPrintOutput,'FurtherTripPct'))
    verifyFalse(testCase,contains(cfsPrintOutput,'Profile DNS scope: all zones'))
    verifyTrue(testCase,contains(cfsPrintOutput,'vulnerability and resilience statistics'))
    verifyFalse(testCase,contains(cfsPrintOutput,'*The Risk diff. is calculated'))
    verifyFalse(testCase,contains(cfsPrintOutput,'The distribution difference is'))

    detailedCp = printCp;
    detailedCp.dispRe = 2;
    detailedCp.Ref = struct('dnsMw',result.dnsMw,'dnsNo',result.dnsNo, ...
        'nlf',result.lineTripped);
    detailedOutput = capturePrint(result,printData,detailedCp,0,2);
    verifyEqual(testCase,count(string(detailedOutput),'Supporting branch profile'),1)
    verifyGreaterThan(testCase,strfind(detailedOutput,'Supporting branch profile'), ...
        strfind(detailedOutput,'Frequency of line overload occurrence importance list:'))
    verifyLessThan(testCase,strfind(detailedOutput,'Supporting branch profile'), ...
        strfind(detailedOutput,'The most important buses for system security are:'))
    profileText = detailedOutput(strfind(detailedOutput,'Supporting branch profile'): ...
        strfind(detailedOutput,'The most important buses for system security are:')-1);
    verifyFalse(testCase,contains(profileText,'BranchRow'))
    verifyFalse(testCase,contains(profileText,'Status'))
    verifyTrue(testCase,contains(profileText,'DNSRank           - Position'))
    verifyTrue(testCase,contains(profileText,'FurtherTripPct    - Percentage'))
    verifyTrue(testCase,all(ismember({'BranchRow','Status'}, ...
        result.branchProfile.metrics.Properties.VariableNames)))
    verifyTrue(testCase,contains(detailedOutput,'Profile DNS scope: all zones'))

    noStatsResult = result;
    noStatsResult.vulStat = [];
    noStatsOutput = evalc('PRINT(noStatsResult,printData,printCp,0,2);');
    verifyFalse(testCase,contains(noStatsOutput,'vulnerability and resilience statistics'))

    svCp = printCp;
    svCp.SOA = 'GA';
    svCp.objTypeSV = 1;
    svCp.searCon = 1;
    % PRINT is public; construct its display fixture without the private
    % vulnerability implementation. Private tests check outSVgj separately.
    svResult = result;
    svResult.showBran = data.branch(93,:);
    svResult.fitness = -result.dnsMw(1);
    svResult.simHours = 1;
    svResult.siDemand = expectedDemand;
    svResult.DNS = result.dnsMw(1);
    svResult.DNSav = result.dnsMw(1);
    svResult.DNSmax = result.dnsMw(1);
    svResult.hrDNS = 1;
    svResult.hrDemand = expectedDemand;
    svOutput = evalc('PRINT(svResult,printData,svCp,3,4);');
    verifyTrue(testCase,contains(svOutput,'corresponding to an average DNS'))
    verifyTrue(testCase,contains(svOutput,'DNS occurring at each of the simulated hours'))
    verifyTrue(testCase,contains(svOutput,'cascading stages and corresponding DNS'))

    reportTestFinding(['AC reference reproduced: DNS = %.3f MW, normalized ' ...
        'DNS = %.6f, and %d line was tripped; four events at one hour retained hour index 1.'], ...
        result.dnsMw(1),result.dnsNo(1),result.lineTripped(1))
end


% Complete regression on outages that split zones internally, not the grid.
function testZonalFixtureRegression(testCase)
    announceCase
    data = testCase.TestData.data;
    cp = testCase.TestData.cp;
    [~,hour] = max(sum(data.hourlyDemandBus,1));
    cp.simHours = hour; cp.nH = 1; cp.nC = 5; cp.rateType = 6;
    cp.parall = 0; cp.dispRe = 0; cp.ocMethod = 1; cp.convDCAC = 1;
    cp.zoneCoeff = 10; cp.combReservs = 0; cp.useResidualDNS = false;
    cp.Ref = struct('dnsMw',[],'dnsNo',[],'nlf',[]); cp.comRef = {};
    % Deterministic selection retains the same branch/unit combinations.
    previousRng = rng; addTeardown(testCase,@() rng(previousRng));
    rng(424242,'twister');
    branches = cell(1,60); generators = cell(1,60);
    for event = 1:60
        branches{event} = sort(randperm(size(data.branch,1),randi([1 4])))';
        if rand < 0.5, generators{event} = randi(size(data.genDI,1)); end
    end
    selected = [4 16 31 37 60];
    cp.contBranchList = {branches(selected)};
    cp.contGenList = {generators(selected)};
    cp.contGenListDer = {cell(2,cp.nC)};
    for mode = {'DC','AC'}
        cp.symMod = mode{1};
        for scheduled = [false true]
            cp.reservIn = scheduled; d = data;
            if scheduled
                up = max(d.genDI(:,9)-d.powerOutputDI,0);
                down = max(d.powerOutputDI-max(d.genDI(:,10),0),0);
                d.reserves = struct('Rtwo_pos',0.2*up,'Rthr_pos',0.3*up, ...
                    'Rtwo_neg',0.2*down,'Rthr_neg',0.3*down);
            end
            for method = 1:3
                cp.fcMethod = method;
                result = runWithoutConsoleOutput(@() runCFS(d,cp,[]));
                % These events need no demand disconnection. A finite full
                % blackout would satisfy a demand bound but fail this oracle.
                verifyEqual(testCase,result.dnsMw,zeros(size(result.dnsMw)), ...
                    'AbsTol',1e-5,sprintf('%s method %d scheduled %d',mode{1},method,scheduled))
            end
        end
    end
    reportTestFinding('Five internally split-zone events served all demand in AC/DC regional, national and hybrid control, with and without schedules.')
end

% Run four DC events and verify repeated-hour and reserve-array handling.
function testDCRepeatedHoursAndPerEventReserves(testCase)
% This one compact integration test protects four related corrections:
% dispatchable-generator reserve dimensions, one reserve slice per event,
% single-hour/multi-event summaries, and scalar rating-column selection
% when the same hour appears more than once.

    announceCase

    cp = testCase.TestData.cp;
    cp.symMod = 'DC';
    cp.nH = 2;
    cp.nC = 2;
    cp.simHours = [1 1];
    cp.contBranchList = {{93, 94}, {93, 94}};
    cp.contGenList = {{[], []}, {[], []}};
    cp.contGenListDer = {{[], []; [], []}, {[], []; [], []}};
    cp.rateType = [MPTool.brch.RATE_A MPTool.brch.RATE_A];
    cp.Ref = [];
    cp.parall = 0;
    cp.dispRe = 0;

    result = runWithoutConsoleOutput(@() runCFS(testCase.TestData.data, cp));
    reserve = result.reserveResults;

    verifyEqual(testCase, numel(result.dnsMw), 4)
    verifyEqual(testCase, result.dnsMw, zeros(size(result.dnsMw)), ...
        'AbsTol', 1e-9)
    verifyTrue(testCase, all(isfinite(result.dnsMw)))
    verifySize(testCase, reserve.reserveUsedAll, [108 6 4])
    verifySize(testCase, reserve.reserveNeeds, [4 3])
    verifySize(testCase, reserve.reserveUsedGenTot, [108 7])
    verifyTrue(testCase, all(isfinite(reserve.reserveUsedAll(:))))

    printData = testCase.TestData.data;
    if isfield(printData,'coordinates'), printData = rmfield(printData,'coordinates'); end
    printCp = cp;
    printCp.fPath = tempname;
    printCp.dispRe = 2;
    printCp.Ref = struct('dnsNo',result.dnsNo,'dnsMw',result.dnsMw, ...
        'nlf',result.lineTripped,'numC',numel(result.dnsMw), ...
        'zeroDNSOmitted',false,'zeroNLFOmitted',false);
    dcPrintOutput = capturePrint(result,printData,printCp,0,2);
    verifyTrue(testCase,contains(dcPrintOutput,'most important lines/transformers'))
    verifyFalse(testCase,contains(dcPrintOutput,'Bus undervoltage frequency list'))
    verifyFalse(testCase,contains(dcPrintOutput,'Bus overvoltage frequency list'))

    reportTestFinding(['DC repeated-hour case completed %d events with ' ...
        '%.0f MW total DNS; reserve output size is %d x %d x %d.'], ...
        numel(result.dnsMw), sum(result.dnsMw), ...
        size(reserve.reserveUsedAll, 1), size(reserve.reserveUsedAll, 2), ...
        size(reserve.reserveUsedAll, 3))
end


% Verify that enabled generator failures and deratings are sampled.
function testGeneratorContingencyGeneration(testCase)
% contGenSel selects the probability model only when contSel requests newly
% generated contingencies. This test uses contSel = 1 and a fixed random
% seed, then confirms that both complete failures and derated states occur.

    announceCase

    originalRng = rng;
    cleanup = onCleanup(@() rng(originalRng));
    rng(20260721, 'twister')

    cp = testCase.TestData.cp;
    cp.nH = 1;
    cp.nC = 100;
    cp.contSel = 1;
    cp.contBranchSel = 1;
    cp.contGenSel = 1;
    cp.contGenSelDer = 1;
    cp.contZone = [];
    cp.contGeog = 0;

    data = testCase.TestData.data;
    [~, genList, deratedList, ~, gfpList, gdpList] = ...
        selectContingencies(cp, data.bus, data.branch, data.gen, cp.bfp);

    failedSets = sum(~cellfun(@isempty, genList{1}));
    deratedSets = sum(~cellfun(@isempty, deratedList{1}(1, :)));
    verifyGreaterThan(testCase, failedSets, 0)
    verifyGreaterThan(testCase, deratedSets, 0)
    verifyEqual(testCase, gfpList, repmat(cp.gfp, size(gfpList)), ...
        'AbsTol', 1e-12)
    verifyEqual(testCase, gdpList, repmat(cp.gfpDer, size(gdpList)), ...
        'AbsTol', 1e-12)

    reportTestFinding(['Generator sampling produced %d failure cases and ' ...
        '%d derating cases across %d generated contingencies.'], ...
        failedSets, deratedSets, cp.nC)

    clear cleanup
end


%% Input processing and validation
% Verify shared voltage-limit warnings and the local-file integration path.
function testVoltageLimitValidation(testCase)

    announceCase

    defineConstants

    validBus = zeros(2,13);
    validBus(:,BUS_I) = [1; 2];
    validBus(:,VMIN) = [0.90; 0.92];
    validBus(:,VMAX) = [1.10; 1.20];
    verifyWarningFree(testCase, ...
        @() dataValidation.prepareVoltageLimits(validBus))

    % Check both limits together and each limit independently. This also
    % verifies that replacing one zero does not overwrite its valid partner.
    missingBus = repmat(validBus(1,:),3,1);
    missingBus(:,BUS_I) = [1; 2; 3];
    missingBus(:,VMIN) = [0; 0.88; 0];
    missingBus(:,VMAX) = [1.15; 0; 0];
    lastwarn('');
    preparedMissingBus = runWithoutConsoleOutput(@() ...
        dataValidation.prepareVoltageLimits(missingBus));
    [warningMessage,warningId] = lastwarn;
    verifyEmpty(testCase,warningMessage)
    verifyEmpty(testCase,warningId)
    verifyEqual(testCase,preparedMissingBus(:,[VMIN VMAX]), ...
        [0.92 1.15; 0.88 1.10; 0.92 1.10],'AbsTol',1e-12)

    suspiciousBus = zeros(5,13);
    suspiciousBus(:,BUS_I) = [23; 4; 5; 6; 7];
    suspiciousBus(:,VMIN) = [1; 1.10; NaN; 0.92; -0.10];
    suspiciousBus(:,VMAX) = [1; 0.90; 1.10; Inf; 1.10];
    suspiciousBusBefore = suspiciousBus;

    % Deliberately reorder the metadata to ensure names are mapped by BUS_I
    % and NodeNum rather than by row position.
    NodeNum = [7; 23; 6; 4; 5];
    NodeID = ["Negative_limit"; "CH_Gstaad_220"; "Inf_limit"; ...
        "Inverted"; "NaN_limit"];
    busInfoTable = table(NodeNum,NodeID);

    lastwarn('');
    preparedSuspiciousBus = runWithoutConsoleOutput(@() ...
        dataValidation.prepareVoltageLimits(suspiciousBus,busInfoTable));
    [warningMessage,warningId] = lastwarn;

    verifyEqual(testCase,warningId,'Cascades:SuspiciousVoltageLimits')
    verifyTrue(testCase,contains(warningMessage,'Bus 23 (CH_Gstaad_220)'))
    verifyTrue(testCase,contains(warningMessage,'Bus 4 (Inverted)'))
    verifyTrue(testCase,contains(warningMessage,'Bus 5 (NaN_limit)'))
    verifyTrue(testCase,contains(warningMessage,'Bus 6 (Inf_limit)'))
    verifyTrue(testCase,contains(warningMessage,'Bus 7 (Negative_limit)'))
    verifyFalse(testCase,contains(warningMessage,'\n'), ...
        'Warning details must use actual line breaks, not literal \n text.')
    verifyTrue(testCase,isequaln(suspiciousBus,suspiciousBusBefore))
    verifyTrue(testCase,isequaln(preparedSuspiciousBus,suspiciousBusBefore))

    % Metadata are optional; the numerical bus identifier must still be
    % reported when no name is available.
    lastwarn('');
    runWithoutConsoleOutput(@() ...
        dataValidation.prepareVoltageLimits(suspiciousBus(1,:)));
    [warningMessage,warningId] = lastwarn;
    verifyEqual(testCase,warningId,'Cascades:SuspiciousVoltageLimits')
    verifyTrue(testCase,contains(warningMessage,'Bus 23 (<unknown>)'))

    % In the local-file path, zero values are replaced before validation,
    % whereas nonzero suspicious values are retained and reported.
    cp.fPath = tempname;
    raw = loadcase('case9');
    raw.hourlyDemandBus = repmat(raw.bus(:,PD),1,3);
    raw.bus(1,[VMIN VMAX]) = 0;

    lastwarn('');
    zeroDefaults = runWithoutConsoleOutput(@() stda2CascadesLF(raw,cp));
    [warningMessage,warningId] = lastwarn;
    verifyEmpty(testCase,warningMessage)
    verifyEmpty(testCase,warningId)
    verifyEqual(testCase,zeroDefaults.bus(1,[VMIN VMAX]),[0.92 1.10], ...
        'AbsTol',1e-12)

    raw.bus(1,[VMIN VMAX]) = 1;
    lastwarn('');
    retainedLimits = runWithoutConsoleOutput(@() stda2CascadesLF(raw,cp));
    [warningMessage,warningId] = lastwarn;
    verifyEqual(testCase,warningId,'Cascades:SuspiciousVoltageLimits')
    verifyTrue(testCase,contains(warningMessage,'Bus 1 (<unknown>)'))
    verifyEqual(testCase,retainedLimits.bus(1,[VMIN VMAX]),[1 1], ...
        'AbsTol',1e-12)

    % Missing generator Q limits are completed row by row. Existing values
    % in a mixed input must remain unchanged.
    mixedReactiveLimits = zeros(6,nargout('idxGen'));
    mixedReactiveLimits(:,PMAX) = 100;
    mixedReactiveLimits(:,DIS) = [1; 0; 1; 0; 1; 0];
    mixedReactiveLimits(:,QMAX) = [0; 0; 50; 60; 0; 40];
    mixedReactiveLimits(:,QMIN) = [0; 0; -20; -30; -25; 0];
    preparedReactiveLimits = dataValidation.prepareReactivePowerLimits( ...
        mixedReactiveLimits);
    expectedQmax = [tan(acos(0.80))*100; tan(acos(0.95))*100; ...
        50; 60; tan(acos(0.80))*100; 40];
    verifyEqual(testCase,preparedReactiveLimits(:,QMAX),expectedQmax,'AbsTol',1e-12)
    verifyEqual(testCase,preparedReactiveLimits(:,QMIN), ...
        [-expectedQmax(1:2); -20; -30; -25; -40],'AbsTol',1e-12)
    unchangedColumns = setdiff(1:size(mixedReactiveLimits,2),[QMAX QMIN]);
    verifyEqual(testCase,preparedReactiveLimits(:,unchangedColumns), ...
        mixedReactiveLimits(:,unchangedColumns))
    emptyReactiveLimits = dataValidation.prepareReactivePowerLimits( ...
        zeros(0,nargout('idxGen')));
    verifySize(testCase,emptyReactiveLimits,[0 nargout('idxGen')])

    reportTestFinding(['The shared voltage-limit preparation replaced only ' ...
        'missing zero values and reported malformed nonzero limits without ' ...
        'changing them; mixed generator Q limits were completed row by row.'])
end


% Verify the documented non-dispatchable capacity-and-factor input format.
function testEmbeddedNonDispatchableProfiles(testCase)
% Two non-dispatchable units are intentional. A one-unit test would not
% detect accidental matrix multiplication in the capacity-factor product.
% Both the ND-only and combined DI+ND input branches are exercised.

    announceCase

    defineConstants
    cp.fPath = tempname; % guaranteed not to contain external profile files
    raw = loadcase('case9');
    raw.hourlyDemandBus = repmat(raw.bus(:, PD), 1, 3);
    raw.powerOutputND = [20 0.50; 40 0.25];

    ndOnly = runWithoutConsoleOutput(@() stda2CascadesLF(raw, cp));
    expectedND = repmat([10; 10], 1, 3);
    verifyEqual(testCase, ndOnly.powerOutputND, expectedND, 'AbsTol', 1e-12)
    verifyEqual(testCase, size(ndOnly.genDI, 1), 1)
    verifyEqual(testCase, size(ndOnly.genND, 1), 2)

    % Supplying the dispatchable profile selects the combined input branch
    % in stda2CascadesLF; the same ND expansion must remain valid there.
    combinedRaw = raw;
    combinedRaw.powerOutputDI = repmat(raw.gen(1, PG), 1, 3);
    combined = runWithoutConsoleOutput(@() stda2CascadesLF(combinedRaw, cp));
    verifyEqual(testCase, combined.powerOutputND, expectedND, 'AbsTol', 1e-12)
    verifySize(testCase, combined.powerOutputDI, [1 3])

    emptyDIRaw = raw;
    emptyDIRaw.powerOutputDI = [];
    emptyDI = runWithoutConsoleOutput(@() stda2CascadesLF(emptyDIRaw,cp));
    verifyEqual(testCase,size(emptyDI.genDI,1),1)
    verifyEqual(testCase,size(emptyDI.genND,1),2)

    emptyProfilesRaw = raw;
    emptyProfilesRaw.powerOutputDI = [];
    emptyProfilesRaw.powerOutputND = [];
    emptyProfiles = runWithoutConsoleOutput(@() stda2CascadesLF(emptyProfilesRaw,cp));
    verifyEqual(testCase,size(emptyProfiles.genDI,1),size(raw.gen,1))
    verifyEmpty(testCase,emptyProfiles.genND)

    profileFolder = tempname;
    mkdir(profileFolder)
    addTeardown(testCase,@() rmdir(profileFolder,'s'))
    fileCp = cp;
    fileCp.fPath = profileFolder;
    powerOutputND = raw.powerOutputND;
    save(fullfile(profileFolder,'powerOutputND.mat'),'powerOutputND')
    fileRaw = rmfield(raw,'powerOutputND');
    fileND = runWithoutConsoleOutput(@() stda2CascadesLF(fileRaw,fileCp));
    verifyEqual(testCase,fileND.powerOutputND,expectedND,'AbsTol',1e-12)

    powerOutputDI = repmat(raw.gen(1,PG),1,3);
    save(fullfile(profileFolder,'powerOutputDI.mat'),'powerOutputDI')
    fileCombined = runWithoutConsoleOutput(@() stda2CascadesLF(fileRaw,fileCp));
    verifySize(testCase,fileCombined.powerOutputDI,[1 3])
    verifyEqual(testCase,fileCombined.powerOutputND,expectedND,'AbsTol',1e-12)

    unexpectedVariable = 1;
    save(fullfile(profileFolder,'powerOutputDI.mat'),'unexpectedVariable')
    verifyError(testCase,@() runWithoutConsoleOutput(@() stda2CascadesLF(fileRaw,fileCp)),'Cascades:InvalidProfileFile')

    tooManyND = raw;
    tooManyND.powerOutputND = ones(size(raw.gen,1)+1,2);
    verifyError(testCase,@() runWithoutConsoleOutput(@() stda2CascadesLF(tooManyND,cp)),'Cascades:InvalidNonDispatchableProfileRows')

    wrongNDHours = raw;
    wrongNDHours.powerOutputND = ones(2,4);
    verifyError(testCase,@() runWithoutConsoleOutput(@() stda2CascadesLF(wrongNDHours,cp)),'Cascades:InvalidNonDispatchableProfileHours')

    wrongCombinedRows = raw;
    wrongCombinedRows.powerOutputDI = zeros(2,3);
    verifyError(testCase,@() runWithoutConsoleOutput(@() stda2CascadesLF(wrongCombinedRows,cp)),'Cascades:InvalidDispatchableProfileRows')

    reportTestFinding(['Embedded, empty, and cp.fPath profiles retained the supported modes; ' ...
        'invalid files, generator rows, and hour counts returned stable errors.'])
end


% Ensure demand and dispatchable-profile dimensions match the system data.
function testDispatchableProfileRowValidation(testCase)
% The valid case also includes reactive demand. Deliberately malformed
% demand and dispatch profiles must fail with stable error identifiers.

    announceCase

    defineConstants
    cp.fPath = tempname;
    raw = loadcase('case9');
    raw.hourlyDemandBus = repmat(raw.bus(:, PD), 1, 3);

    validRaw = raw;
    validRaw.powerOutputDI = repmat(raw.gen(:, PG), 1, 3);
    validRaw.hourlyDemandBusQ = repmat(raw.bus(:, QD), 1, 3);
    valid = runWithoutConsoleOutput(@() stda2CascadesLF(validRaw, cp));
    verifySize(testCase, valid.powerOutputDI, [3 3])
    verifySize(testCase, valid.hourlyDemandBusQ, [9 3])
    verifyEqual(testCase,valid.disMethod,'DC')

    acDispatchRaw = validRaw;
    acDispatchRaw.disMethod = 'AC';
    acDispatch = runWithoutConsoleOutput(@() stda2CascadesLF(acDispatchRaw,cp));
    verifyEqual(testCase,acDispatch.disMethod,'AC')

    cellDispatchRaw = validRaw;
    cellDispatchRaw.disMethod = {'AC'};
    cellDispatch = runWithoutConsoleOutput(@() stda2CascadesLF(cellDispatchRaw,cp));
    verifyEqual(testCase,cellDispatch.disMethod,'AC')

    emptyDispatchRaw = validRaw;
    emptyDispatchRaw.disMethod = [];
    emptyDispatch = runWithoutConsoleOutput(@() stda2CascadesLF(emptyDispatchRaw,cp));
    verifyEqual(testCase,emptyDispatch.disMethod,'DC')

    invalidDispatchRaw = validRaw;
    invalidDispatchRaw.disMethod = 'dc';
    verifyError(testCase,@() runWithoutConsoleOutput(@() stda2CascadesLF(invalidDispatchRaw,cp)),'Cascades:InvalidDispatchMethod')

    emptyReactiveDemand = raw;
    emptyReactiveDemand.hourlyDemandBusQ = [];
    emptyReactiveResult = runWithoutConsoleOutput(@() stda2CascadesLF(emptyReactiveDemand,cp));
    verifyFalse(testCase,isfield(emptyReactiveResult,'hourlyDemandBusQ'))

    demandFolder = tempname;
    mkdir(demandFolder)
    addTeardown(testCase,@() rmdir(demandFolder,'s'))
    demandCp = cp;
    demandCp.fPath = demandFolder;
    hourlyDemandBus = raw.hourlyDemandBus;
    save(fullfile(demandFolder,'hourlyDemandBus.mat'),'hourlyDemandBus')
    reserves.source = 'file';
    save(fullfile(demandFolder,'reserves.mat'),'reserves')
    fileDemandRaw = rmfield(raw,'hourlyDemandBus');
    fileDemand = runWithoutConsoleOutput(@() stda2CascadesLF(fileDemandRaw,demandCp));
    verifyEqual(testCase,fileDemand.hourlyDemandBus,hourlyDemandBus)
    verifyEqual(testCase,fileDemand.reserves,reserves)

    embeddedReserveRaw = fileDemandRaw;
    embeddedReserveRaw.reserves.source = 'embedded';
    embeddedReserve = runWithoutConsoleOutput(@() stda2CascadesLF(embeddedReserveRaw,demandCp));
    verifyEqual(testCase,embeddedReserve.reserves.source,'embedded')

    invalidRows = raw;
    invalidRows.powerOutputDI = zeros(nargout('idxGen'),3);
    verifyError(testCase,@() runWithoutConsoleOutput(@() stda2CascadesLF(invalidRows,cp)),'Cascades:InvalidDispatchableProfileRows')

    missingRows = raw;
    missingRows.powerOutputDI = zeros(size(raw.gen,1)-1,3);
    verifyError(testCase,@() runWithoutConsoleOutput(@() stda2CascadesLF(missingRows,cp)),'Cascades:InvalidDispatchableProfileRows')

    invalidHours = raw;
    invalidHours.powerOutputDI = zeros(size(raw.gen,1),4);
    verifyError(testCase,@() runWithoutConsoleOutput(@() stda2CascadesLF(invalidHours,cp)),'Cascades:InvalidDispatchableProfileHours')

    invalidDemandRows = raw;
    invalidDemandRows.hourlyDemandBus = zeros(size(raw.bus,1)-1,3);
    verifyError(testCase,@() runWithoutConsoleOutput(@() stda2CascadesLF(invalidDemandRows,cp)),'Cascades:InvalidDemandProfileRows')

    emptyDemand = raw;
    emptyDemand.hourlyDemandBus = zeros(size(raw.bus,1),0);
    verifyError(testCase,@() runWithoutConsoleOutput(@() stda2CascadesLF(emptyDemand,cp)),'Cascades:InvalidDemandProfileHours')

    invalidReactiveRows = raw;
    invalidReactiveRows.hourlyDemandBusQ = zeros(size(raw.bus,1)-1,3);
    verifyError(testCase,@() runWithoutConsoleOutput(@() stda2CascadesLF(invalidReactiveRows,cp)),'Cascades:InvalidReactiveDemandProfileRows')

    invalidReactiveHours = raw;
    invalidReactiveHours.hourlyDemandBusQ = zeros(size(raw.bus,1),4);
    verifyError(testCase,@() runWithoutConsoleOutput(@() stda2CascadesLF(invalidReactiveHours,cp)),'Cascades:InvalidReactiveDemandProfileHours')

    reportTestFinding(['Local demand, dispatch, and reserve inputs retained their documented ' ...
        'precedence and dimensions; invalid profiles and dispatch methods returned stable errors.'])
end


% Apply distinct and scalar generator derating levels and verify the limits.
function testMultipleGeneratorDeratingLevels(testCase)

    announceCase

    defineConstants
    mpc.gen = zeros(2, nargout('idxGen'));
    mpc.gen(:, PMIN) = [10; 20];
    mpc.gen(:, PMAX) = [100; 200];
    mpc.gen(:, PG) = [50; 160];
    mpc.gen(:, QMAX) = [50; 80];
    mpc.gen(:, QMIN) = [-50; -80];
    mpc.gen(:, QG) = [20; 40];
    mpc.gen(:, GEN_STATUS) = 1;
    initial = mpc;

    [derated, reserveCorrection] = setGenFaildState(mpc, initial, [], ...
        [1; 2], [0.3 0.7], PG, QG, QMAX, QMIN, GEN_STATUS, PMAX, PMIN, ...
        R1_POS, R1_NEG, R2_POS, R2_NEG, R3_POS, R3_NEG);

    verifyEqual(testCase, derated.gen(:, PMAX), [37; 146], 'AbsTol', 1e-12)
    verifyEqual(testCase, derated.gen(:, QMAX), [15; 56], 'AbsTol', 1e-12)
    verifyEqual(testCase, derated.gen(:, QMIN), [-15; -56], 'AbsTol', 1e-12)
    verifySize(testCase, reserveCorrection, [2 6])

    % A scalar level is a supported shorthand applied to every selected unit.
    scalar = setGenFaildState(mpc, initial, [], [1; 2], 0.5, ...
        PG, QG, QMAX, QMIN, GEN_STATUS, PMAX, PMIN, ...
        R1_POS, R1_NEG, R2_POS, R2_NEG, R3_POS, R3_NEG);
    verifyEqual(testCase, scalar.gen(:, PMAX), [55; 110], 'AbsTol', 1e-12)

    verifyError(testCase, @() setGenFaildState(mpc, initial, [], [1; 2], ...
        [0.2 0.4 0.6], PG, QG, QMAX, QMIN, GEN_STATUS, PMAX, PMIN, ...
        R1_POS, R1_NEG, R2_POS, R2_NEG, R3_POS, R3_NEG), ...
        'Cascades:InvalidGeneratorDeratingLevels')

    reportTestFinding(['Distinct and scalar generator derating levels ' ...
        'produced the expected limits; an invalid level count was rejected.'])
end


% Check reserve-summary dimensions for one-event and multi-event inputs.
function testReserveSummaries(testCase)

    announceCase

    reserveData.genDI = zeros(2, nargout('idxGen'));
    reserveData.genDI(:, 1) = [101; 202];
    eventOne = [1 2 3 4 5 6; 10 20 30 40 50 60];
    eventTwo = [2 4 6 8 10 12; 20 40 60 80 100 120];

    observations = {struct('available',true,'peakMW',[50 70 0 0 50 70],'records',zeros(0,11))};
    oneEvent = computeReserve(reserveData, {eventOne},99,observations);
    verifyEqual(testCase, size(oneEvent.reserveUsedAll, 3), 1)
    verifySize(testCase, oneEvent.reserveNeeds, [4 3])
    verifyEqual(testCase, oneEvent.reserveNeeds.ReserveMW, [50;70;50;70], ...
        'AbsTol', 1e-12)

    observations{2} = observations{1}; observations{2}.peakMW = [100 140 0 0 100 140];
    twoEvents = computeReserve(reserveData, {eventOne, eventTwo},99,observations);
    expectedRisk = [100;140;100;140]; % two cases: 99% requires both
    verifySize(testCase, twoEvents.reserveUsedAll, [2 6 2])
    verifySize(testCase, twoEvents.reserveNeeds, [4 3])
    verifySize(testCase, twoEvents.reserveUsedGenTot, [2 7])
    verifyEqual(testCase, twoEvents.reserveNeeds.ReserveMW, expectedRisk, ...
        'AbsTol', 1e-12)

    reportTestFinding(['Reserve summaries retained the required dimensions ' ...
        'for both one-event and two-event inputs.'])
end


% The configured percentage controls the table; balancing records stay raw.
function testReserveCoverageConfiguration(testCase)
    announceCase
    data = testCase.TestData.data;
    cp = testCase.TestData.cp;
    cp.reserveReferenceDownMW = 75;
    raw = runWithoutConsoleOutput(@() cfsAC(data,cp, ...
        cp.contBranchList{1},cp.contGenList{1},cp.contGenListDer{1},cp.simHours(1)));
    for level = [99 60]
        cp.reserveCoverage = level;
        result = runWithoutConsoleOutput(@() processCFSresults(data,cp,{raw}));
        verifyEqual(testCase,result.reserveResults.coveragePct,level)
        verifyFalse(testCase,any(isfield(result.reserveResults, ...
            {'balancingDemand','reserveRiskTot','jointCoveragePct'})))
        verifyEqual(testCase,result.reserveResults.balancingRecords.events,raw.reserveDemand)
        verifyEqual(testCase,result.reserveResults.balancingRecords.referenceMW, ...
            [max(raw.reserveReferenceUpMW),75])
        verifyEqual(testCase,result.reserveResults.reserveNeeds.Properties.RowNames, ...
            {'Secondary up';'Secondary down';'Tertiary up';'Tertiary down'})
        verifySize(testCase,result.reserveResults.reserveNeeds,[4 3])
    end
    cp = rmfield(cp,'reserveCoverage');
    defaults = runWithoutConsoleOutput(@() processCFSresults(data,cp,{raw}));
    verifyEqual(testCase,defaults.reserveResults.coveragePct,99)
    verifyEqual(testCase,defaults.reserveResults.balancingRecords, ...
        result.reserveResults.balancingRecords)
    records = defaults.reserveResults.balancingRecords;
    optional = computeReserveDemand(records.events,defaults.reserveResults.coveragePct,records.referenceMW);
    verifyTrue(testCase,optional.available)
    verifyEqual(testCase,optional.coveragePct,99)
    verifyEqual(testCase,rmfield(result,'reserveResults'),rmfield(defaults,'reserveResults'))
    % Older raw outputs have no balancing observations, but still use the setting.
    cp.reserveCoverage = 60;
    legacy = rmfield(raw,{'reserveDemand','reserveReferenceUpMW'});
    result = runWithoutConsoleOutput(@() processCFSresults(data,cp,{legacy}));
    verifyEqual(testCase,result.reserveResults.coveragePct,60)
    verifySize(testCase,result.reserveResults.reserveNeeds,[4 3])
    verifyFalse(testCase,result.reserveResults.available)
    verifyFalse(testCase,isfield(result.reserveResults,'balancingRecords'))
    reportTestFinding('Configured coverage reached the requirement table; raw balancing records remained available.')
end


% Invalid reserve records must not prevent other results from being saved.
function testInvalidReserveResultsRemainSaveable(testCase)
    announceCase
    data = testCase.TestData.data;
    cp = testCase.TestData.cp;
    raw = runWithoutConsoleOutput(@() cfsAC(data,cp, ...
        cp.contBranchList{1},cp.contGenList{1},cp.contGenListDer{1},cp.simHours(1)));
    baseline = runWithoutConsoleOutput(@() processCFSresults(data,cp,{raw}));
    for value = [NaN Inf -1]
        altered = raw;
        altered.rvrUsed(1,1,1) = value;
        lastwarn('');
        result = runWithoutConsoleOutput(@() processCFSresults(data,cp,{altered}));
        [~,warningID] = lastwarn;
        verifyEmpty(testCase,warningID)
        verifyTrue(testCase,result.reserveResults.available)
        verifyEqual(testCase,result.reserveResults.reserveNeeds,baseline.reserveResults.reserveNeeds)
        verifyTrue(testCase,isequaln(result.reserveResults.reserveUsedAll,altered.rvrUsed))
        verifyEqual(testCase,rmfield(result,'reserveResults'),rmfield(baseline,'reserveResults'))
        % The suite's unique temporary working folder is removed at teardown.
        filename = fullfile(pwd,'invalidReserveResults.mat');
        save(filename,'result')
        saved = load(filename,'result');
        verifyTrue(testCase,isequaln(saved.result,result))
    end
    reportTestFinding('Invalid usage stayed separate from valid requirements and did not prevent a save/reload.')
end


% Validate both reserve-input modes and an end-to-end DC reserve deployment.
function testProcuredReserveValidationAndDeployment(testCase)

    announceCase

    data = testCase.TestData.data;
    cp = testCase.TestData.cp;
    cp.btr = 1; % repeated validation must not rescale cached branch ratings
    nGen = size(data.genDI, 1);

    % combReservs = 0 consumes only secondary and tertiary fields.
    secondaryOnly = makeReserveFields(nGen, 1, false);
    dataSecondary = data;
    dataSecondary.reserves = secondaryOnly;
    cpSecondary = cp;
    cpSecondary.reservIn = 1;
    cpSecondary.combReservs = 0;
    [~, acceptedSecondary] = runWithoutConsoleOutput( ...
        @() updateStructs(dataSecondary, cpSecondary));
    verifyEqual(testCase, acceptedSecondary.reservIn, 1)

    missingTertiary = rmfield(secondaryOnly, 'Rthr_neg');
    dataSecondary.reserves = missingTertiary;
    [~, rejectedSecondary] = runWithoutConsoleOutput( ...
        @() updateStructs(dataSecondary, cpSecondary));
    verifyEqual(testCase, rejectedSecondary.reservIn, 0)

    % combReservs = 1 additionally requires primary positive/negative fields.
    allFields = makeReserveFields(nGen, 1, true);
    dataAll = data;
    dataAll.reserves = allFields;
    cpAll = cp;
    cpAll.reservIn = 1;
    cpAll.combReservs = 1;
    [~, acceptedAll] = runWithoutConsoleOutput( ...
        @() updateStructs(dataAll, cpAll));
    verifyEqual(testCase, acceptedAll.reservIn, 1)

    dataAll.reserves = rmfield(allFields, 'Rone_pos');
    [~, rejectedAll] = runWithoutConsoleOutput( ...
        @() updateStructs(dataAll, cpAll));
    verifyEqual(testCase, rejectedAll.reservIn, 0)

    % End-to-end check: fail the largest dispatched generator and verify
    % that its 315 MW output is replaced by the supplied positive reserve.
    hour = 1;
    [failedDispatch, failedGenerator] = max(data.powerOutputDI(:, hour));
    schedule = makeReserveFields(nGen, hour, true);
    schedule.Rone_pos(:, hour) = 500;
    schedule.Rone_neg(:, hour) = 500;
    schedule.Rtwo_pos(:, hour) = 500;
    schedule.Rtwo_neg(:, hour) = 500;

    deploymentData = data;
    deploymentData.reserves = schedule;
    deploymentCp = cp;
    deploymentCp.symMod = 'DC';
    deploymentCp.reservIn = 1;
    deploymentCp.combReservs = 1;
    deploymentCp.nH = 1;
    deploymentCp.nC = 1;
    deploymentCp.simHours = hour;
    deploymentCp.contBranchList = {{93}};
    deploymentCp.contGenList = {{failedGenerator}};
    deploymentCp.contGenListDer = {{[]; []}};
    deploymentCp.rateType = MPTool.brch.RATE_A;
    deploymentCp.Ref = [];

    deployment = runWithoutConsoleOutput( ...
        @() runCFS(deploymentData, deploymentCp));
    used = deployment.reserveResults.reserveUsedAll;
    usedByType = sum(reshape(sum(used, 1), 6, []), 2);
    verifyEqual(testCase, usedByType(1), failedDispatch, 'AbsTol', 1e-6)
    verifyEqual(testCase, usedByType(2:end), zeros(5, 1), 'AbsTol', 1e-9)
    verifyEqual(testCase, deployment.dnsMw, 0, 'AbsTol', 1e-9)

    reportTestFinding(['Both reserve-input modes were validated; the DC ' ...
        'case replaced %.0f MW of failed generation with 0 MW DNS.'], ...
        failedDispatch)
end


% Confirm malformed sample contingency lists fail with clear diagnostics.
function testSampleContingencyValidation(testCase)

    announceCase
    defineConstants

    data = testCase.TestData.data;
    cp = testCase.TestData.cp;
    cp.btr = 1;
    cp.simHours = 1;

    % Two branch events but only one generator event must produce a
    % configuration explanation during input validation.
    countMismatch = cp;
    countMismatch.contBranchList = {{93, 94}};
    countMismatch.contGenList = {{[]}};
    countMismatch.contGenListDer = {{[], []; [], []}};
    verifyErrorContains(testCase, ...
        @() runWithoutConsoleOutput(@() updateStructs(data, countMismatch)), ...
        'contingency sets must match at each hour')

    % Generator deratings require two rows: generator indices and levels.
    badDeratingShape = cp;
    badDeratingShape.contBranchList = {{93, 94}};
    badDeratingShape.contGenList = {{[], []}};
    badDeratingShape.contGenListDer = {{[], []}};
    verifyErrorContains(testCase, ...
        @() runWithoutConsoleOutput(@() updateStructs(data, badDeratingShape)), ...
        'must contain one row of generator indices')

    % A correctly shaped two-hour/two-event input remains accepted.
    valid = cp;
    valid.simHours = [1 1];
    valid.contBranchList = {{93, 94}, {93, 94}};
    valid.contGenList = {{[], []}, {[], []}};
    valid.contGenListDer = {{[], []; [], []}, {[], []; [], []}};
    [~, validOutput] = runWithoutConsoleOutput( ...
        @() updateStructs(data, valid));
    verifyEqual(testCase, validOutput.nH, 2)
    verifyEqual(testCase, validOutput.nC, 2)

    % Manually supplied hours and contingencies are also supported outside
    % sample-run mode; no loaded-reference metadata exists in that path.
    manual = valid;
    manual = rmfield(manual,'assignSR');
    if isfield(manual,'hrco'),  manual = rmfield(manual,'hrco');  end
    manualOutput = runWithoutConsoleOutput(@() selectHC(data,manual));
    verifyTrue(testCase,isfield(manualOutput,'hrco'))
    verifyEmpty(testCase,manualOutput.hrco)

    % Vulnerability chromosomes index only the branches touching the
    % selected zones. Their number of columns is cp.searCon, while their
    % values range over the eligible branch positions in cp.idxBrMD.
    zoneData = data;
    zoneData.bus(:,11) = 2;
    zoneData.bus(1:floor(size(zoneData.bus,1)/2),11) = 1;
    zoneCp = cp;
    zoneCp.selMethod = 3;
    zoneCp.zones = 1;
    zoneCp.searCon = 2;
    [~, zoneOutput] = runWithoutConsoleOutput(@() updateStructs(zoneData,zoneCp));
    nCandidates = numel(zoneOutput.idxBrMD);
    verifyGreaterThan(testCase,nCandidates,zoneCp.searCon)
    verifyLessThan(testCase,nCandidates,size(zoneData.branch,1))
    verifySize(testCase,zoneOutput.bounds,[zoneCp.searCon 2])
    verifyEqual(testCase,zoneOutput.bounds,repmat([0.51 nCandidates+0.49],zoneCp.searCon,1))

    % Vulnerability branch eligibility must use external MATPOWER bus
    % numbers, not assume that a bus number is also its matrix row.
    nonconsecutiveData = zoneData;
    originalBusNumbers = zoneData.bus(:,BUS_I);
    nonconsecutiveBusNumbers = 10*originalBusNumbers + 7;
    [fromBusExists,fromBusRows] = ismember( ...
        zoneData.branch(:,F_BUS),originalBusNumbers);
    [toBusExists,toBusRows] = ismember( ...
        zoneData.branch(:,T_BUS),originalBusNumbers);
    verifyTrue(testCase,all(fromBusExists) && all(toBusExists))
    nonconsecutiveData.bus(:,BUS_I) = nonconsecutiveBusNumbers;
    nonconsecutiveData.branch(:,F_BUS) = nonconsecutiveBusNumbers(fromBusRows);
    nonconsecutiveData.branch(:,T_BUS) = nonconsecutiveBusNumbers(toBusRows);
    [~,nonconsecutiveOutput] = runWithoutConsoleOutput( ...
        @() updateStructs(nonconsecutiveData,zoneCp));
    verifyEqual(testCase,nonconsecutiveOutput.idxBrMD,zoneOutput.idxBrMD)

    missingEndpointData = nonconsecutiveData;
    missingEndpointData.branch(1,F_BUS) = max(nonconsecutiveBusNumbers) + 1;
    missingEndpointCp = rmfield(zoneCp,'assignSR');
    verifyError(testCase,@() runWithoutConsoleOutput( ...
        @() updateStructs(missingEndpointData,missingEndpointCp)), ...
        'Cascades:InvalidVulnerabilityBranchEndpoint')

    % Selecting every eligible branch is valid; requesting one more is not.
    allEligible = zoneCp;
    allEligible.searCon = nCandidates;
    [~, allEligibleOutput] = runWithoutConsoleOutput(@() updateStructs(zoneData,allEligible));
    verifySize(testCase,allEligibleOutput.bounds,[nCandidates 2])
    tooMany = allEligible;
    tooMany.searCon = nCandidates + 1;
    verifyError(testCase,@() runWithoutConsoleOutput(@() updateStructs(zoneData,tooMany)), ...
        'Cascades:InsufficientVulnerabilityCandidates')

    % Optimizer repair must produce finite, in-range integers without
    % selecting the same contingency twice in one solution.
    originalRng = rng;
    cleanup = onCleanup(@() rng(originalRng));
    repaired = repairSVPopulation([1 1 1; 0.2 nCandidates+10 2.2],nCandidates);
    verifyTrue(testCase,all(repaired(:) == round(repaired(:))))
    verifyTrue(testCase,all(repaired(:) >= 1 & repaired(:) <= nCandidates))
    verifyTrue(testCase,all(arrayfun(@(i) numel(unique(repaired(i,:))) == size(repaired,2),1:size(repaired,1))))
    verifyError(testCase,@() repairSVPopulation(ones(1,nCandidates+1),nCandidates), ...
        'Cascades:InsufficientVulnerabilityCandidates')

    trimCp = zoneOutput;
    trimCp.bounds = repmat([0.51 nCandidates+0.49],3,1);
    trimmed = trimr([1 1 1; -4.7 nCandidates+8.1 4.2],trimCp);
    verifyTrue(testCase,all(arrayfun(@(i) numel(unique(trimmed(i,:))) == size(trimmed,2),1:size(trimmed,1))))

    [~, mappedCp] = updateDataPop(zoneData,zoneOutput,[1 2],1);
    verifyEqual(testCase,mappedCp.contBranchList{1}{1},zoneOutput.idxBrMD([1 2]))
    verifyError(testCase,@() updateDataPop(zoneData,zoneOutput,[1 1],1), ...
        'Cascades:DuplicateVulnerabilityContingency')

    reportTestFinding(['Malformed contingency inputs and invalid vulnerability ' ...
        'sets were rejected; valid zone-filtered bounds and unique sets were accepted.'])
end


% Check the diagnostic for sparse reference data and a valid comparison.
function testSparseReferenceDiagnostic(testCase)

    announceCase

    referenceX = [1 2 3 4];
    referenceY = [1 0.8 0.4 0.1];
    sparseX = [1 2];
    sparseY = [1 0.5];
    sparseDistance = euclidean(referenceX,referenceY,sparseX,sparseY);
    verifyTrue(testCase,isfinite(sparseDistance))

    % Degenerate and near-zero supports retain finite directional results
    % instead of being mistaken for positive-infinity security.
    verifyTrue(testCase,isfinite(euclidean(1,1,referenceX,referenceY)))
    verifyTrue(testCase,isfinite(euclidean(referenceX,referenceY, ...
        [1e-6 1e-6 2],[1 0.8 0.2])))
    verifyEqual(testCase,euclidean(zeros(1,4),referenceY,referenceX,referenceY),-100)
    verifyEqual(testCase,euclidean(referenceX,referenceY,zeros(1,4),referenceY),100)

    validY = [1 0.7 0.2 0.05];
    distance = euclidean(referenceX, referenceY, referenceX, validY);
    verifyEqual(testCase, distance, 12.132961391400393, 'AbsTol', 1e-10)

    % Fully separated supports have the maximum finite distance on the
    % 10,000-point Euclidean scale. The sign retains the security direction.
    worseDistance = euclidean(referenceX, referenceY, referenceX+10, referenceY);
    betterDistance = euclidean(referenceX+10, referenceY, referenceX, referenceY);
    verifyEqual(testCase,worseDistance,-100)
    verifyEqual(testCase,betterDistance,100)
    verifyEqual(testCase,euclidean(1,1,[1.00005 1.00006 1.00007],[1 0.5 0.1]),-100)

    % Existing partial-overlap behavior remains finite and directional.
    partialDistance = euclidean(referenceX, referenceY, referenceX+2, referenceY);
    verifyTrue(testCase,isfinite(partialDistance))
    verifyLessThan(testCase,partialDistance,0)

    % The line-outage Euclidean calculation uses outage categories as its
    % x-axis. Histogram frequencies must not be used because frequency and
    % probability then describe the same line for equal-sized samples.
    lineEuclideanCp = struct('dnsResType',2,'selMethod',0,'distM',4, ...
        'Ref',struct('dnsNo',[],'dnsMw',zeros(4,1),'nlf',[1; 1; 1; 2]));
    worseLineSample = [1; 2; 2; 2];
    lineEuclideanDifference = diffEstimation( ...
        zeros(4,1),zeros(4,1),worseLineSample,lineEuclideanCp);
    expectedLineDistance = sqrt(sum(linspace(0.5,-0.5,10000).^2));
    verifyEqual(testCase,lineEuclideanDifference(2),-expectedLineDistance,'AbsTol',1e-12)

    reverseLineCp = lineEuclideanCp;
    reverseLineCp.Ref.nlf = worseLineSample;
    reverseLineDifference = diffEstimation( ...
        zeros(4,1),zeros(4,1),lineEuclideanCp.Ref.nlf,reverseLineCp);
    verifyEqual(testCase,reverseLineDifference(2),expectedLineDistance,'AbsTol',1e-12)

    calibrationLineCp = lineEuclideanCp;
    calibrationLineCp.selMethod = 2;
    calibrationLineDifference = diffEstimation( ...
        zeros(4,1),zeros(4,1),worseLineSample,calibrationLineCp);
    verifyEqual(testCase,calibrationLineDifference(2),expectedLineDistance,'AbsTol',1e-12)

    % A supplied PMF is used directly rather than converted to rounded
    % pseudo-events. Its category contract is one through numel(Ref.pdfL).
    pdfLineCp = lineEuclideanCp;
    pdfLineCp.Ref = rmfield(pdfLineCp.Ref,'nlf');
    pdfLineCp.Ref.pdfL = [0.75; 0.25];
    pdfLineDifference = diffEstimation( ...
        zeros(4,1),zeros(4,1),worseLineSample,pdfLineCp);
    verifyEqual(testCase,pdfLineDifference(2),-expectedLineDistance,'AbsTol',1e-12)

    % Missing categories and a longer simulated tail remain part of the
    % shared PMF support.
    tailLineCp = lineEuclideanCp;
    tailLineCp.Ref.nlf = ones(4,1);
    tailLineSample = [1; 1; 1; 3];
    tailLineDifference = diffEstimation( ...
        zeros(4,1),zeros(4,1),tailLineSample,tailLineCp);
    tailAxis = linspace(1,3,10000);
    tailProbabilityDifference = interp1(1:3,[1 0 0],tailAxis)- ...
        interp1(1:3,[0.75 0 0.25],tailAxis);
    expectedTailDistance = sqrt(sum(tailProbabilityDifference.^2));
    verifyEqual(testCase,tailLineDifference(2),-expectedTailDistance,'AbsTol',1e-12)

    % The translated category axis retains zero-outage probability, and
    % equal empirical PMFs are independent of their sample sizes.
    zeroLineCp = lineEuclideanCp;
    zeroLineCp.Ref.nlf = [0; 0; 1; 1];
    zeroLineDifference = diffEstimation( ...
        zeros(4,1),zeros(4,1),[0; 1; 1; 1],zeroLineCp);
    verifyEqual(testCase,zeroLineDifference(2),-expectedLineDistance/2,'AbsTol',1e-12)
    equalPMFLineCp = lineEuclideanCp;
    equalPMFLineCp.Ref.nlf = [1; 2];
    equalPMFLineDifference = diffEstimation( ...
        zeros(4,1),zeros(4,1),[1; 1; 2; 2],equalPMFLineCp);
    verifyEqual(testCase,equalPMFLineDifference(2),0,'AbsTol',1e-12)

    % Outside calibration, equal means provide no security direction. The
    % raw PMF mismatch remains available as a calibration objective.
    equalMeanLineCp = lineEuclideanCp;
    equalMeanLineCp.Ref.nlf = [0; 0; 2; 2];
    equalMeanLineSample = [0; 1; 1; 2];
    equalMeanLineDifference = diffEstimation( ...
        zeros(4,1),zeros(4,1),equalMeanLineSample,equalMeanLineCp);
    verifyEqual(testCase,equalMeanLineDifference(2),0,'AbsTol',1e-12)
    equalMeanLineCp.selMethod = 2;
    equalMeanCalibrationLine = diffEstimation( ...
        zeros(4,1),zeros(4,1),equalMeanLineSample,equalMeanLineCp);
    verifyGreaterThan(testCase,equalMeanCalibrationLine(2),0)

    % A completely safe simulation has a finite Euclidean distance from
    % an explicitly complete positive-loss reference.
    diffCp.dnsResType = 2;
    diffCp.selMethod = 0;
    diffCp.Ref = struct('dnsNo',[],'dnsMw',[1; 2; 3],'nlf',[1; 2; 3]);
    explicitEuclideanCp = diffCp;
    explicitEuclideanCp.distM = 4;
    explicitEuclideanCp.Ref.numC = 3;
    noDnsDifference = diffEstimation( ...
        zeros(3,1),zeros(3,1),[1; 2; 3],explicitEuclideanCp);
    verifyEqual(testCase,noDnsDifference(1),100)

    % A field-less caller selects Wasserstein. Complete support metadata is
    % required because zero-DNS events must not be silently omitted.
    defaultWassersteinCp = diffCp;
    defaultWassersteinCp.Ref.numC = 3;
    explicitWassersteinCp = defaultWassersteinCp;
    explicitWassersteinCp.distM = 7;
    [defaultWassersteinDifference,defaultWassersteinMetrics] = diffEstimation( ...
        zeros(3,1),[1; 2; 4],[1; 2; 3],defaultWassersteinCp);
    verifyEqual(testCase,defaultWassersteinDifference,[-1/3; 0],'AbsTol',1e-12)
    verifyEqual(testCase,defaultWassersteinMetrics.distance.method,7)
    verifyEqual(testCase,defaultWassersteinDifference,diffEstimation( ...
        zeros(3,1),[1; 2; 4],[1; 2; 3],explicitWassersteinCp),'AbsTol',1e-12)

    % All distribution methods reject invalid simulated DNS even when the
    % optional metrics output is not requested.
    invalidDNSSamples = {[0; NaN; 1], [0; Inf; 1], [0; -1; 1], ...
        [0; 1i; 1], "invalid", [0 1; 2 3]};
    for method = 4 : 7
        invalidDNSCp = explicitWassersteinCp;
        invalidDNSCp.distM = method;
        for i = 1 : numel(invalidDNSSamples)
            invalidDNS = invalidDNSSamples{i};
            verifyError(testCase,@() diffEstimation( ...
                zeros(3,1),invalidDNS,[1; 2; 3],invalidDNSCp), ...
                'Cascades:InvalidDNSDistribution')
        end
    end
    for method = 4 : 7
        roundoffCp = explicitWassersteinCp;
        roundoffCp.distM = method;
        roundoffCp.Ref.dnsMw = [0; 2; 3];
        roundoffDifference = diffEstimation( ...
            zeros(3,1),[-5e-13; 2; 3],[1; 2; 3],roundoffCp);
        zeroDifference = diffEstimation( ...
            zeros(3,1),[0; 2; 3],[1; 2; 3],roundoffCp);
        verifyEqual(testCase,roundoffDifference,zeroDifference)
    end

    % Raw line-outage samples are counts and therefore must be finite,
    % nonnegative integers for every distribution metric.
    invalidLineSamples = {[0; NaN; 1], [0; -1; 1], [0; 1.5; 1], ...
        [0; 1i; 1], "invalid", [0 1; 2 3]};
    for method = 4 : 7
        invalidLineCp = explicitWassersteinCp;
        invalidLineCp.distM = method;
        for i = 1 : numel(invalidLineSamples)
            invalidLine = invalidLineSamples{i};
            verifyError(testCase,@() diffEstimation( ...
                zeros(3,1),[1; 2; 4],invalidLine,invalidLineCp), ...
                'Cascades:InvalidLineFailureSample')
        end
    end
    defaultLineCp = rmfield(explicitWassersteinCp,'distM');
    verifyError(testCase,@() diffEstimation( ...
        zeros(3,1),[1; 2; 4],[0; 1.5; 1],defaultLineCp), ...
        'Cascades:InvalidLineFailureSample')
    validLineDifference = diffEstimation( ...
        zeros(3,1),[1; 2; 4],[0; 1; 2],defaultLineCp);
    verifyTrue(testCase,all(isfinite(validLineDifference)))

    % Full-support metrics retain rare tails and use the mean-DNS
    % difference to direct Wasserstein. A pure adverse shift must therefore
    % remain negative even though the old numint sign was zero.
    shiftedMetrics = dnsDistributionMetrics([10 20 30 40],[20 30 40 50],0.99);
    verifyEqual(testCase,shiftedMetrics.mean.difference,-10,'AbsTol',1e-12)
    verifyEqual(testCase,shiftedMetrics.wasserstein.raw,10,'AbsTol',1e-12)
    verifyEqual(testCase,shiftedMetrics.wasserstein.signed,-10,'AbsTol',1e-12)
    verifyEqual(testCase,shiftedMetrics.wasserstein.beneficial,0,'AbsTol',1e-12)
    verifyEqual(testCase,shiftedMetrics.wasserstein.adverse,10,'AbsTol',1e-12)

    crossingMetrics = dnsDistributionMetrics([10 20 30 40],[1 2 3 100],0.99);
    verifyLessThan(testCase,crossingMetrics.mean.difference,0)
    verifyLessThan(testCase,crossingMetrics.wasserstein.signed,0)
    verifyGreaterThan(testCase,crossingMetrics.wasserstein.adverse, ...
        crossingMetrics.wasserstein.beneficial)

    zeroMetrics = dnsDistributionMetrics(zeros(4,1),zeros(3,1),0.99);
    verifyEqual(testCase,zeroMetrics.mean.difference,0)
    verifyEqual(testCase,zeroMetrics.wasserstein.raw,0)
    verifyEqual(testCase,zeroMetrics.cvar.difference,0)
    emptyMetrics = dnsDistributionMetrics([],zeros(3,1),0.99);
    verifyFalse(testCase,emptyMetrics.valid)
    verifyFalse(testCase,emptyMetrics.hasReference)
    verifyTrue(testCase,emptyMetrics.hasSimulation)
    verifyEqual(testCase,emptyMetrics.mean.simulation,0)
    verifyEqual(testCase,emptyMetrics.cvar.simulation,0)

    % Runs that intentionally skip a distribution difference still report
    % simulation mean/CVaR and do not validate an unused invalid method.
    skippedCp = struct('dnsResType',2,'distM',8,'Ref',[],'assignSR',1);
    [skippedDifference,skippedMetrics] = diffEstimation( ...
        zeros(3,1),[1; 2; 3],zeros(3,1),skippedCp);
    verifyEqual(testCase,skippedDifference,repmat(' ',[1 2]))
    verifyEqual(testCase,skippedMetrics.mean.simulation,2)
    verifyEmpty(testCase,skippedMetrics.distance.method)
    skippedWithoutReference = rmfield(skippedCp,'Ref');
    [~,skippedWithoutReferenceMetrics] = diffEstimation( ...
        zeros(3,1),[1; 2; 3],zeros(3,1),skippedWithoutReference);
    verifyEqual(testCase,skippedWithoutReferenceMetrics.mean.simulation,2)

    % An all-positive reference without event-count metadata may have
    % omitted zero-DNS events. Euclidean can compare blackout sizes, while
    % full-distribution summary comparisons remain marked as unsupported.
    unknownSupportCp = struct('dnsResType',2,'distM',4,'selMethod',0, ...
        'Ref',struct('dnsNo',[],'dnsMw',[1; 2; 3],'nlf',[1; 2; 3]));
    [~,unknownSupportMetrics] = diffEstimation( ...
        zeros(3,1),[1; 2; 4],[1; 2; 3],unknownSupportCp);
    verifyFalse(testCase,unknownSupportMetrics.comparisonValid)
    verifyTrue(testCase,unknownSupportMetrics.distance.blackoutOnly)
    verifyEqual(testCase,unknownSupportMetrics.status,"reference support unknown")

    verifyError(testCase,@() dnsDistributionMetrics([0 -1],zeros(2,1),0.99), ...
        'Cascades:InvalidDNSDistribution')
    verifyError(testCase,@() dnsDistributionMetrics(zeros(2,1),zeros(2,1),1), ...
        'Cascades:InvalidCVaRLevel')

    % Full-support reference data either contain their zero outcomes or
    % explicitly declare an older zero-omitting representation together
    % with the original event count. The count alone does not identify the
    % values of missing outcomes.
    [reconstructedReference,reconstructedSupport] = ...
        prepareDNSReference([10; 20; 30], ...
        struct('numC',5,'zeroDNSOmitted',true),true);
    verifyEqual(testCase,reconstructedReference,[0; 0; 10; 20; 30])
    verifyTrue(testCase,reconstructedSupport.known)
    verifyEqual(testCase,reconstructedSupport.zerosAdded,2)
    verifyError(testCase,@() prepareDNSReference( ...
        [10; 20; 30],struct('numC',5),true), ...
        'Cascades:IncompleteDNSReference')
    verifyError(testCase,@() prepareDNSReference( ...
        [0; 10],struct('numC',3,'zeroDNSOmitted',true),true), ...
        'Cascades:ContradictoryDNSReferenceZeroOmission')
    [~,ambiguousSupport] = prepareDNSReference([10; 20; 30],struct(),false);
    verifyFalse(testCase,ambiguousSupport.known)
    verifyError(testCase,@() prepareDNSReference( ...
        [10; 20; 30],struct(),true), ...
        'Cascades:AmbiguousDNSReferenceSupport')
    verifyError(testCase,@() prepareDNSReference( ...
        [10; 20; 30],struct('numC',2),true), ...
        'Cascades:InvalidDNSReferenceEventCount')

    % CVaR uses the exact requested probability mass, including a
    % fractional boundary sample, without floating-point count inflation.
    fractionalMetrics = dnsDistributionMetrics(1:5,1:5,0.7);
    verifyEqual(testCase,fractionalMetrics.cvar.reference,14/3,'AbsTol',1e-12)
    verifyEqual(testCase,fractionalMetrics.tailMassReference,1.5,'AbsTol',1e-12)
    exactTailMetrics = dnsDistributionMetrics(zeros(100,1),zeros(1900,1),0.99);
    verifyEqual(testCase,exactTailMetrics.tailMassReference,1)
    verifyEqual(testCase,exactTailMetrics.tailCountReference,1)
    verifyEqual(testCase,exactTailMetrics.tailMassSimulation,19)
    verifyEqual(testCase,exactTailMetrics.tailCountSimulation,19)

    % Configured methods 5, 6 and 7 use complete empirical samples. Method
    % 5 is a normalized Jensen-Shannon distance and uses the mean to assign
    % security direction outside calibration.
    diffCp.Ref.dnsMw = [10; 20; 30; 40];
    diffCp.Ref.nlf = [1; 2; 3; 4];
    diffCp.Ref.numC = 4;
    diffCp.Ref.zeroDNSOmitted = false;
    diffCp.Ref.zeroNLFOmitted = false;
    diffCp.distM = 5;
    identicalJSDifference = diffEstimation( ...
        zeros(4,1),diffCp.Ref.dnsMw,diffCp.Ref.nlf,diffCp);
    verifyEqual(testCase,identicalJSDifference,[0; 0],'AbsTol',1e-12)
    worseJSDifference = diffEstimation( ...
        zeros(4,1),[20; 30; 40; 50],diffCp.Ref.nlf,diffCp);
    betterJSDifference = diffEstimation( ...
        zeros(4,1),[0; 10; 20; 30],diffCp.Ref.nlf,diffCp);
    verifyLessThan(testCase,worseJSDifference(1),0)
    verifyGreaterThan(testCase,betterJSDifference(1),0)

    disjointJsCp = diffCp;
    disjointJsCp.Ref.dnsMw = zeros(4,1);
    disjointJsCp.Ref.nlf = zeros(4,1);
    [disjointJSDifference,disjointJSMetrics] = diffEstimation( ...
        zeros(4,1),ones(4,1),2*ones(4,1),disjointJsCp);
    verifyEqual(testCase,disjointJSDifference,[-1; -1],'AbsTol',1e-12)
    verifyEqual(testCase,disjointJSMetrics.distance.method,5)
    verifyEqual(testCase,disjointJSMetrics.distance.raw,1,'AbsTol',1e-12)
    verifyEqual(testCase,disjointJSMetrics.distance.signed,-1,'AbsTol',1e-12)

    overlapJsCp = diffCp;
    overlapJsCp.Ref.dnsMw = [0; 0; 1; 1];
    overlapJsCp.Ref.nlf = [0; 0; 1; 1];
    [overlapJSDifference,overlapJSMetrics] = diffEstimation( ...
        zeros(4,1),[0; 1; 1; 1],[0; 0; 1; 1],overlapJsCp);
    verifyGreaterThan(testCase,overlapJSMetrics.distance.raw,0)
    verifyLessThan(testCase,overlapJSMetrics.distance.raw,1)
    verifyEqual(testCase,overlapJSDifference(1), ...
        -overlapJSMetrics.distance.raw,'AbsTol',1e-12)
    verifyEqual(testCase,overlapJSDifference(2),0,'AbsTol',1e-12)

    overlapJsCp.selMethod = 2;
    [calibrationJSDifference,calibrationJSMetrics] = diffEstimation( ...
        zeros(4,1),[0; 1; 1; 1],[0; 1; 1; 1],overlapJsCp);
    verifyGreaterThan(testCase,calibrationJSDifference(1),0)
    verifyGreaterThan(testCase,calibrationJSDifference(2),0)
    verifyEqual(testCase,calibrationJSDifference(1), ...
        calibrationJSMetrics.distance.raw,'AbsTol',1e-12)
    verifyLessThan(testCase,calibrationJSMetrics.distance.signed,0)

    equalMeanJsCp = overlapJsCp;
    equalMeanJsCp.selMethod = 0;
    equalMeanJsCp.Ref.dnsMw = [0; 0; 4; 4];
    equalMeanJsCp.Ref.nlf = [0; 1; 1; 2];
    [equalMeanJSDifference,equalMeanJSMetrics] = diffEstimation( ...
        zeros(4,1),[0; 2; 2; 4],equalMeanJsCp.Ref.nlf,equalMeanJsCp);
    verifyGreaterThan(testCase,equalMeanJSMetrics.distance.raw,0)
    verifyEqual(testCase,equalMeanJSMetrics.distance.signed,0,'AbsTol',1e-12)
    verifyEqual(testCase,equalMeanJSDifference,[0; 0],'AbsTol',1e-12)
    equalMeanJsCp.selMethod = 2;
    equalMeanCalibrationJS = diffEstimation( ...
        zeros(4,1),[0; 2; 2; 4],equalMeanJsCp.Ref.nlf,equalMeanJsCp);
    verifyEqual(testCase,equalMeanCalibrationJS(1), ...
        equalMeanJSMetrics.distance.raw,'AbsTol',1e-12)

    nlfOnlyJsCp = overlapJsCp;
    nlfOnlyJsCp.selMethod = 0;
    nlfOnlyJSDifference = diffEstimation(zeros(4,1), ...
        nlfOnlyJsCp.Ref.dnsMw,[0; 1; 1; 1],nlfOnlyJsCp);
    verifyEqual(testCase,nlfOnlyJSDifference(1),0,'AbsTol',1e-12)
    verifyGreaterThan(testCase,nlfOnlyJSDifference(2),-1)
    verifyLessThan(testCase,nlfOnlyJSDifference(2),0)
    reverseNlfJsCp = nlfOnlyJsCp;
    reverseNlfJsCp.Ref.nlf = [0; 1; 1; 1];
    reverseNlfJSDifference = diffEstimation(zeros(4,1), ...
        reverseNlfJsCp.Ref.dnsMw,[0; 0; 1; 1],reverseNlfJsCp);
    verifyEqual(testCase,reverseNlfJSDifference(2), ...
        -nlfOnlyJSDifference(2),'AbsTol',1e-12)

    % Repeating observations does not change their empirical probability,
    % and unequal sample sizes are supported.
    repeatedJSDistance = jensenShannonDistance( ...
        repelem([0; 0; 1],3),repelem([0; 1],3),'dns',100);
    unequalJSDistance = jensenShannonDistance([0; 0; 1],[0; 1],'dns',100);
    verifyEqual(testCase,repeatedJSDistance,unequalJSDistance,'AbsTol',1e-12)
    verifyGreaterThanOrEqual(testCase,unequalJSDistance,0)
    verifyLessThanOrEqual(testCase,unequalJSDistance,1)
    nearOverflowDistance = jensenShannonDistance([0; 1],[0; 1+eps(1)],'dns',100);
    farOverflowDistance = jensenShannonDistance([0; 1],[0; 1e12],'dns',100);
    verifyEqual(testCase,nearOverflowDistance,farOverflowDistance,'AbsTol',1e-12)
    verifyEqual(testCase,jensenShannonDistance( ...
        [0; 1],[-eps(1); 1],'dns',100),0,'AbsTol',1e-12)
    verifyError(testCase,@() jensenShannonDistance([0; 0.5],[0; 1],'count'), ...
        'Cascades:InvalidJensenShannonCountSample')
    verifyError(testCase,@() jensenShannonDistance([0; 1],[-1e-6; 1],'dns',100), ...
        'Cascades:InvalidJensenShannonSample')

    diffCp.distM = 7;
    [wassersteinDifference,returnedMetrics] = diffEstimation( ...
        zeros(4,1),[20; 30; 40; 50],[1; 2; 3; 4],diffCp);
    verifyEqual(testCase,wassersteinDifference(1),-10,'AbsTol',1e-12)
    verifyEqual(testCase,returnedMetrics.wasserstein.raw,10,'AbsTol',1e-12)
    verifyEqual(testCase,returnedMetrics.units,'MW')
    diffCp.distM = 6;
    areaDifference = diffEstimation(zeros(4,1),[20; 30; 40; 50],[1; 2; 3; 4],diffCp);
    verifyEqual(testCase,areaDifference(1),-10,'AbsTol',1e-12)

    % Methods 5, 6 and 7 retain zero outcomes and therefore do not use the
    % legacy no-DNS infinity shortcut. Ref.numC restores zeros omitted from
    % an older positive-only reference before either metric is calculated.
    diffCp.distM = 5;
    diffCp.Ref.dnsMw = [10; 20; 30; 40];
    diffCp.Ref.nlf = [0; 0; 1; 2; 3; 4];
    diffCp.Ref.numC = 6;
    diffCp.Ref.zeroDNSOmitted = true;
    completeSimulation = [0; 0; 10; 20; 30; 40];
    [reconstructedDifference,reconstructedMetrics] = diffEstimation( ...
        zeros(6,1),completeSimulation,diffCp.Ref.nlf,diffCp);
    verifyEqual(testCase,reconstructedDifference(1),0,'AbsTol',1e-12)
    verifyEqual(testCase,reconstructedMetrics.distance.raw,0,'AbsTol',1e-12)
    verifyEqual(testCase,reconstructedMetrics.referenceSupport.zerosAdded,2)

    diffCp.distM = 7;
    diffCp.Ref.dnsMw = zeros(4,1);
    diffCp.Ref.nlf = zeros(4,1);
    diffCp.Ref.numC = 4;
    diffCp.Ref.zeroDNSOmitted = false;
    diffCp.selMethod = 2;
    allZeroDifference = diffEstimation( ...
        zeros(4,1),zeros(4,1),zeros(4,1),diffCp);
    verifyEqual(testCase,allZeroDifference,[0; 0],'AbsTol',1e-12)

    diffCp.Ref.dnsMw = [1; 2; 3; 4];
    diffCp.Ref.nlf = [1; 2; 3; 4];
    zeroSimulationDifference = diffEstimation( ...
        zeros(4,1),zeros(4,1),zeros(4,1),diffCp);
    verifyEqual(testCase,zeroSimulationDifference,[2.5; 2.5],'AbsTol',1e-12)
    diffCp.distM = 6;
    zeroSimulationMeanDifference = diffEstimation( ...
        zeros(4,1),zeros(4,1),zeros(4,1),diffCp);
    verifyEqual(testCase,zeroSimulationMeanDifference,[2.5; 2.5],'AbsTol',1e-12)

    % Historical references compare blackout sizes for every method. Safe
    % simulation outcomes remain in the full-sample summary metrics.
    ambiguousCp = diffCp;
    ambiguousCp.Ref = struct('dnsNo',[],'dnsMw',[10; 20],'nlf',[1; 2]);
    historicalSimulation = [0; 0; 10; 20];
    expectedLineJS = sqrt(0.5*log2(4/3)+0.25+0.25*log2(2/3));
    expectedLineDifference = [0 expectedLineJS 0.75 0.75];
    for historicalMethod = 4:7
        ambiguousCp.distM = historicalMethod;
        [historicalDifference,historicalMetrics] = diffEstimation( ...
            zeros(4,1),historicalSimulation,[0; 0; 1; 2],ambiguousCp);
        verifyEqual(testCase,historicalDifference, ...
            [0;expectedLineDifference(historicalMethod-3)],'AbsTol',1e-12)
        verifyTrue(testCase,historicalMetrics.distance.blackoutOnly)
        verifyFalse(testCase,historicalMetrics.comparisonValid)
        verifyEqual(testCase,historicalMetrics.mean.simulation,7.5)
        verifyEqual(testCase,historicalMetrics.nSimulation,4)
        noBlackouts = diffEstimation(zeros(2,1),zeros(2,1),[1;2],ambiguousCp);
        verifyEqual(testCase,noBlackouts(1),Inf)
    end
    verifyEqual(testCase,historicalSimulation,[0;0;10;20])
    historicalDifference = diffEstimation(zeros(2,1),[0;10],[1;2],ambiguousCp);
    verifyEqual(testCase,historicalDifference,[5;0],'AbsTol',1e-12)

    % All methods reject unknown missing outcomes, independently of whether
    % the caller also requests summary metrics.
    reportingCp = ambiguousCp;
    reportingCp.distM = 4;
    reportingCp.Ref = struct('dnsNo',[],'dnsMw',[1; 2], ...
        'nlf',[1; 2],'numC',3);
    verifyError(testCase,@() diffEstimation( ...
        zeros(2,1),[1; 2],[1; 2],reportingCp), ...
        'Cascades:IncompleteDNSReference')
    reportingCp.distM = 7;
    verifyError(testCase,@() diffEstimation( ...
        zeros(2,1),[1; 2],[1; 2],reportingCp), ...
        'Cascades:IncompleteDNSReference')

    % A zero scalar can be a legacy normalized-DNS placeholder rather than
    % a complete one-event reference. Longer companion vectors make that
    % ambiguity explicit without invalidating a complete selected vector.
    placeholderRef = struct('dnsNo',0,'dnsMw',[0; 1; 2], ...
        'nlf',[0; 1; 2]);
    [~,placeholderSupport] = prepareDNSReference( ...
        placeholderRef.dnsNo,placeholderRef,false);
    verifyFalse(testCase,placeholderSupport.known)
    verifyError(testCase,@() prepareDNSReference( ...
        placeholderRef.dnsNo,placeholderRef,true), ...
        'Cascades:AmbiguousDNSReferenceSupport')
    [~,completeMWsupport] = prepareDNSReference( ...
        placeholderRef.dnsMw,placeholderRef,true);
    verifyTrue(testCase,completeMWsupport.known)

    incompleteLineCp = diffCp;
    incompleteLineCp.Ref = struct('dnsNo',[],'dnsMw',[0; 1; 2], ...
        'nlf',[1; 2],'numC',3,'zeroDNSOmitted',false, ...
        'zeroNLFOmitted',false);
    for fullSupportMethod = [5 7]
        incompleteLineCp.distM = fullSupportMethod;
        verifyError(testCase,@() diffEstimation( ...
            zeros(3,1),[0; 1; 2],[0; 1; 2],incompleteLineCp), ...
            'Cascades:IncompleteLineFailureReference')
        restoredLineCp = incompleteLineCp;
        restoredLineCp.Ref.zeroNLFOmitted = true;
        restoredLineDifference = diffEstimation( ...
            zeros(3,1),[0; 1; 2],[0; 1; 2],restoredLineCp);
        verifyEqual(testCase,restoredLineDifference,[0; 0],'AbsTol',1e-12)
    end
    incompleteLineCp.distM = 7;
    incompleteLineCp.Ref.zeroNLFOmitted = true;
    dnsOnlyCp = incompleteLineCp;
    dnsOnlyCp.Ref.nlf = [];
    dnsOnlyCp.Ref.pdfL = [];
    dnsOnlyCp.Ref.numC = 3;
    dnsOnlyCp.Ref.zeroNLFOmitted = false;
    dnsOnlyDifference = diffEstimation( ...
        zeros(3,1),[0; 1; 2],[0; 1; 2],dnsOnlyCp);
    verifyEqual(testCase,dnsOnlyDifference,0,'AbsTol',1e-12)
    declaredZeroLineCp = dnsOnlyCp;
    declaredZeroLineCp.Ref.zeroNLFOmitted = true;
    declaredZeroLineDifference = diffEstimation( ...
        zeros(3,1),[0; 1; 2],zeros(3,1),declaredZeroLineCp);
    verifyEqual(testCase,declaredZeroLineDifference,[0; 0],'AbsTol',1e-12)
    contradictoryLineCp = incompleteLineCp;
    contradictoryLineCp.Ref.nlf = [0; 1];
    contradictoryLineCp.Ref.zeroNLFOmitted = true;
    verifyError(testCase,@() diffEstimation( ...
        zeros(3,1),[0; 1; 2],[0; 1; 2],contradictoryLineCp), ...
        'Cascades:ContradictoryLineReferenceZeroOmission')
    bothLineFormatsCp = incompleteLineCp;
    bothLineFormatsCp.Ref.nlf = [0; 1; 2];
    bothLineFormatsCp.Ref.pdfL = [0.5; 0.5];
    bothLineFormatsCp.Ref.zeroNLFOmitted = false;
    bothLineFormatsDifference = diffEstimation( ...
        zeros(3,1),[0; 1; 2],[0; 1; 2],bothLineFormatsCp);
    verifyEqual(testCase,bothLineFormatsDifference,[0; 0],'AbsTol',1e-12)
    pdfOnlyCp = bothLineFormatsCp;
    pdfOnlyCp.Ref.nlf = [];
    pdfOnlyDifference = diffEstimation( ...
        zeros(3,1),[0; 1; 2],[0; 1; 2],pdfOnlyCp);
    verifyEqual(testCase,pdfOnlyDifference,0,'AbsTol',1e-12)
    declaredLineWithoutFieldCp = pdfOnlyCp;
    declaredLineWithoutFieldCp.Ref = rmfield( ...
        declaredLineWithoutFieldCp.Ref,'nlf');
    declaredLineWithoutFieldCp.Ref.zeroNLFOmitted = true;
    declaredLineWithoutFieldDifference = diffEstimation( ...
        zeros(3,1),[0; 1; 2],zeros(3,1),declaredLineWithoutFieldCp);
    verifyEqual(testCase,declaredLineWithoutFieldDifference,[0; 0], ...
        'AbsTol',1e-12)

    % Calibration retains the raw Wasserstein mismatch when the two means
    % are equal, while directional reporting is neutral in that case.
    diffCp.distM = 7;
    diffCp.selMethod = 2;
    diffCp.Ref.dnsMw = [0; 0; 4; 4];
    equalMeanCalibration = diffEstimation( ...
        zeros(4,1),[0; 2; 2; 4],[1; 2; 3; 4],diffCp);
    verifyEqual(testCase,equalMeanCalibration(1),1,'AbsTol',1e-12)
    diffCp.selMethod = 0;
    equalMeanDirectional = diffEstimation( ...
        zeros(4,1),[0; 2; 2; 4],[1; 2; 3; 4],diffCp);
    verifyEqual(testCase,equalMeanDirectional(1),0,'AbsTol',1e-12)

    % The numerical sign deadband scales with the two mean levels. This
    % keeps the general Wasserstein output aligned with dnsMetrics when a
    % tiny shift is only roundoff relative to a very large DNS magnitude.
    largeReference = 1e9+(0:3)';
    largeSimulation = largeReference+1e-4;
    diffCp.Ref.dnsMw = largeReference;
    [largeDifference,largeMetrics] = diffEstimation( ...
        zeros(4,1),largeSimulation,[1; 2; 3; 4],diffCp);
    verifyEqual(testCase,largeDifference(1),0,'AbsTol',1e-12)
    verifyEqual(testCase,largeMetrics.wasserstein.signed,0,'AbsTol',1e-12)

    % An all-zero reference line-outage distribution is valid.
    diffCp.Ref.dnsMw = [10; 20; 30; 40];
    diffCp.Ref.nlf = zeros(4,1);
    zeroLineReference = diffEstimation( ...
        zeros(4,1),[20; 30; 40; 50],ones(4,1),diffCp);
    verifyTrue(testCase,all(isfinite(zeroLineReference)))

    % Vulnerability statistics distinguish the full-distribution mean from
    % the positive-event mean and event frequency.
    [vulStat,vulStatZ,resStat,resStatZ] = vulResStats( ...
        [0 10 20 0],[0 5 0 15],[0 2 4 0],[0 1 0 3]);
    verifyEqual(testCase,vulStat.meanVulT,7.5,'AbsTol',1e-12)
    verifyEqual(testCase,vulStat.meanVul,15,'AbsTol',1e-12)
    verifyEqual(testCase,vulStat.dnsPerc,0.5,'AbsTol',1e-12)
    verifyEqual(testCase,vulStatZ.meanVulT,5,'AbsTol',1e-12)
    verifyEqual(testCase,vulStatZ.meanVul,10,'AbsTol',1e-12)
    verifyEqual(testCase,resStat.meanResT,1.5,'AbsTol',1e-12)
    verifyEqual(testCase,resStat.meanRes,3,'AbsTol',1e-12)
    verifyEqual(testCase,resStatZ.meanResT,1,'AbsTol',1e-12)
    [~,~,emptyResStat,emptyResStatZ] = vulResStats( ...
        [0 10],[0 5],[],[]);
    verifyEmpty(testCase,emptyResStat)
    verifyEmpty(testCase,emptyResStatZ)

    % Combined calibration may use different numbers of threshold and
    % failure-probability bounds. PRINT must name every decision variable.
    calData = testCase.TestData.data;
    if isfield(calData,'coordinates'), calData = rmfield(calData,'coordinates'); end
    calResult = testCase.TestData.acResult;
    calCp = testCase.TestData.cp;
    calCp.fPath = tempname;
    calCp.selMethod = 2;
    calCp.SOA = 'GA';
    calCp.calPar = 3;
    calCp.btrb = [1 2; 1 2; 1 2];
    % Explicit synthetic voltage groups for this three-alpha printing fixture.
    calCp.bvNR = [110;220;380];
    calCp.bv = calCp.bvNR(mod((0:size(calData.branch,1)-1)',3)+1);
    calCp.bfpb = [1e-5 1e-3];
    calCp.Ref = struct('dnsNo',calResult.dnsNo,'dnsMw',calResult.dnsMw, ...
        'nlf',calResult.lineTripped,'numC',numel(calResult.dnsMw), ...
        'zeroDNSOmitted',false,'zeroNLFOmitted',false);
    mcResult = outMCgj(calData,calCp,[1.1 1.2 1.3 1e-4],0,0,calResult,struct());
    calibrationOutput = capturePrint(mcResult,calData,calCp,2,4);
    verifyTrue(testCase,contains(calibrationOutput,'alpha3'))
    verifyTrue(testCase,contains(calibrationOutput,'failure_probability1'))
    verifyFalse(testCase,contains(calibrationOutput,'failure_probability2'))
    verifyFalse(testCase,contains(calibrationOutput,'vulnerability and resilience statistics'))

    pureBfpCp = calCp;
    pureBfpCp.calPar = 2;
    pureBfpCp.bfpb = repmat([1e-5 1e-3],3,1);
    pureBfpResult = outMCgj(calData,pureBfpCp,[1e-4 2e-4 3e-4],0,0,calResult,struct());
    pureBfpOutput = capturePrint(pureBfpResult,calData,pureBfpCp,2,4);
    verifyTrue(testCase,contains(pureBfpOutput,'failure_probability3'))

    for invalidMethod = [1 2 3 8]
        diffCp.distM = invalidMethod;
        verifyError(testCase,@() diffEstimation( ...
            zeros(4,1),[20; 30; 40; 50],[1; 2; 3; 4],diffCp), ...
            'Cascades:InvalidDistributionMetric')
    end

    reportTestFinding(['Sparse Euclidean inputs and aligned line-outage PMFs remained directional; ' ...
        'full-support mean, CVaR, Jensen-Shannon and Wasserstein retained zero outcomes.'])
end


%% OLTC controller and integration
% Verify that disabled OLTC preserves AC results and never affects DC results.
function testOLTCDisabledAndDCIsolation(testCase)

    announceCase

    mpopt = mpoption('verbose', 0, 'out.all', 0);
    baseCase = MPTool.ensureBranchColumns(loadcase('case9'));
    baseCase.oltc.enable = 0;

    direct = MPTool.runPFBase(baseCase, mpopt);
    wrapped = MPTool.runPF(baseCase, mpopt);
    verifyTrue(testCase, direct.success && wrapped.success)
    verifyEqual(testCase, wrapped.bus, direct.bus, 'AbsTol', 1e-12)
    verifyEqual(testCase, wrapped.gen, direct.gen, 'AbsTol', 1e-12)
    verifyEqual(testCase, wrapped.branch, direct.branch, 'AbsTol', 1e-12)

    enabled = makeExplicitOLTCCase('one_step', 1, Inf);
    dcResult = MPTool.runDcPF(enabled, mpopt);
    verifyTrue(testCase, dcResult.success)
    verifyEqual(testCase, dcResult.branch(1, MPTool.brch.TAP), 1, ...
        'AbsTol', 1e-12)
    verifyFalse(testCase, isfield(dcResult, 'oltcStats'))

    reportTestFinding(['Disabled OLTC reproduced the baseline AC solution, ' ...
        'and the enabled OLTC definition did not affect the DC solution.'])
end


% Exercise OLTC tap movement, step limits, and power-flow call limits.
function testOLTCTapMovementAndLimits(testCase)

    announceCase

    mpopt = mpoption('verbose', 0, 'out.all', 0);

    oneStep = MPTool.runPF(makeExplicitOLTCCase('one_step', 1, Inf), mpopt);
    verifyTrue(testCase, oneStep.success)
    verifyEqual(testCase, oneStep.branch(1, MPTool.brch.TAP), 1.01, ...
        'AbsTol', 1e-12)
    verifyEqual(testCase, oneStep.oltcStats.pfCalls, 2)
    verifyEqual(testCase, oneStep.oltcStats.tapMoves, 1)
    verifySize(testCase, oneStep.oltcEventLog, [1 31])

    limited = MPTool.runPF(makeExplicitOLTCCase('limited', 2, Inf), mpopt);
    verifyEqual(testCase, limited.branch(1, MPTool.brch.TAP), 1.02, ...
        'AbsTol', 1e-12)
    verifyEqual(testCase, limited.oltcStats.pfCalls, 3)
    verifyEqual(testCase, limited.oltcStats.tapMoves, 2)

    capped = MPTool.runPF(makeExplicitOLTCCase('limited', 5, 2), mpopt);
    verifyEqual(testCase, capped.branch(1, MPTool.brch.TAP), 1.01, ...
        'AbsTol', 1e-12)
    verifyEqual(testCase, capped.oltcStats.pfCalls, 2)
    verifyEqual(testCase, capped.oltcStats.tapMoves, 1)

    reportTestFinding(['OLTC one-step and limited modes moved taps as ' ...
        'expected, and the power-flow call limit stopped further movement.'])
end


% Run the complete Test_Fixture AC workflow with OLTC diagnostics enabled.
function testOLTCReferenceIntegration(testCase)

    announceCase

    cp = testCase.TestData.cp;
    cp.symMod = 'AC';
    cp.oltc.enable = 1;
    cp.oltc.diagnostics = 'summary';
    cp.parall = 0;
    cp.dispRe = 0;

    result = runWithoutConsoleOutput(@() runCFS(testCase.TestData.data, cp));
    diagnostics = result.oltcDiagnostics;

    verifyEqual(testCase, result.dnsMw(1), 216.549974399351, ...
        'AbsTol', 1e-3)
    verifyNotEmpty(testCase, diagnostics)
    verifyEqual(testCase, diagnostics.nCandidate, 9)
    verifyEqual(testCase, diagnostics.tapMoves, 0)
    verifyEqual(testCase, numel(diagnostics.tapMovesByHour), 1)

    reportTestFinding(['Test_Fixture OLTC integration found %d candidates ' ...
        'and required %d tap movements for the reference event.'], ...
        diagnostics.nCandidate, diagnostics.tapMoves)
end


%% Interfaced expansion-planning post-processing
% Verify the CentIv priority-list contract when no grid expansion is needed.
function testNoExpansionPriorityList(testCase)

    announceCase

    % Build the smallest data structures needed by runEPlist and the
    % priority-list builder. Branch indices in the importance lists refer to
    % rows in data.branch, while branchInfoTable supplies CentIv identifiers.
    data.bus = zeros(4,13);
    data.bus(:,1) = (1:4)';
    % All buses deliberately share one MATPOWER ZONE. Cross-border status
    % comes from branchInfoTable, not from this field.
    data.bus(:,11) = 1;
    data.branch = zeros(3,13);
    data.branch(:,1:2) = [1 2; 2 3; 3 4];

    LineNum = (101:103)';
    LineID = ["Line_1_2"; "Line_2_3"; "Line_3_4"];
    FromNodeNum = data.branch(:,1);
    ToNodeNum = data.branch(:,2);
    Ind_CrossBorder = logical([0; 1; 0]);
    data.branchInfoTable = table( ...
        LineNum,LineID,FromNodeNum,ToNodeNum,Ind_CrossBorder);

    cp.bfp = 0;
    cp.budget = 0;
    cp.noUpgs = [];
    cp.strategy = 1;
    cp.numNB = 1;
    cp.contType = 1;
    cp.simHours = 1;
    cp.contBranchList = {{1}};
    cp.bfpList = (1:size(data.branch,1))' * 1e-5;
    cp.Ref = struct('dnsNo',1,'dnsMw',1);
    cp.candinterRem = 0;
    cp.candListType = 1;
    cp.candListSize = 10;

    % A positive distribution difference makes selectCondition false, so
    % runEPlist follows the reported "security adequate" path without
    % entering its expansion loop.
    cfsResults.disDiff = [1 1];
    cfsResults.lineDNSList = [1 4; 2 2];
    cfsResults.lineFreList = [3 8];
    stages.outage = {{1}};
    cfsResults.branchProfile = branchImportanceProfile(data.branch,{{1}},4, ...
        stages,cfsResults.lineDNSList,cfsResults.lineFreList,1,[]);

    methodResults = runWithoutConsoleOutput(@() ...
        runEPlist(data,cp,cfsResults,[],[]));
    verifyEmpty(testCase,methodResults.showBran)
    verifySize(testCase,methodResults.showBran,[0 size(data.branch,2)])
    verifyEqual(testCase,methodResults.costEP,0)
    verifyEqual(testCase,methodResults.branchProfile,cfsResults.branchProfile)
    verifyEqual(testCase,methodResults.branch,data.branch)
    verifyEqual(testCase,methodResults.lineDNSList, ...
        cfsResults.lineDNSList)
    verifyEqual(testCase,methodResults.lineFreList, ...
        cfsResults.lineFreList)
    verifyEqual(testCase,methodResults.contBranchList, ...
        cp.contBranchList)
    verifyEqual(testCase,methodResults.bfpList,cp.bfpList)
    verifySize(testCase,methodResults.bfpList, ...
        [size(methodResults.branch,1) size(cp.bfpList,2)])
    verifyEqual(testCase,methodResults.disDiff,cfsResults.disDiff)
    verifyEqual(testCase,methodResults.epStatus.policy,'distance')
    verifyTrue(testCase,methodResults.epStatus.targetMet)
    verifyEqual(testCase,methodResults.epStatus.stopReason, ...
        "the distribution-difference target is met")

    % The no-expansion method result produces the same normalized DNS
    % priority table as the initial CFS result.
    priorityFromMethod = runWithoutConsoleOutput(@() ...
        buildCentIvPriorityList(data,cp,methodResults,cfsResults));
    priorityFromCfs = runWithoutConsoleOutput(@() ...
        buildCentIvPriorityList(data,cp,[],cfsResults));
    expectedNames = {'LineNum','idFromBus','idToBus','LineName','Rank'};
    verifyEqual(testCase,priorityFromMethod.Properties.VariableNames, ...
        expectedNames)
    verifyEqual(testCase,priorityFromMethod.LineNum,[101; 102])
    verifyEqual(testCase,priorityFromMethod.idFromBus,[1; 2])
    verifyEqual(testCase,priorityFromMethod.idToBus,[2; 3])
    verifyEqual(testCase,priorityFromMethod.LineName, ...
        ["Line_1_2"; "Line_2_3"])
    verifyEqual(testCase,priorityFromMethod.Rank,[1; 0.5], ...
        'AbsTol',1e-12)
    verifyEqual(testCase,priorityFromCfs,priorityFromMethod)

    % Empty method lists are authoritative and must not reintroduce
    % candidates from the initial CFS result.
    exhaustedMethodResults = methodResults;
    exhaustedMethodResults.lineDNSList = zeros(0,2);
    exhaustedMethodResults.lineFreList = zeros(0,2);
    exhaustedMethodResults.showBran = data.branch(1,:);
    exhaustedPriority = runWithoutConsoleOutput(@() ...
        buildCentIvPriorityList( ...
        data,cp,exhaustedMethodResults,cfsResults));
    verifySize(testCase,exhaustedPriority,[0 5])

    % Usable method results retain priority over the baseline CFS results.
    expandedMethodResults = methodResults;
    expandedMethodResults.lineDNSList = [3 12; 2 6];
    expandedMethodResults.lineFreList = [1 4];
    methodPriority = runWithoutConsoleOutput(@() ...
        buildCentIvPriorityList( ...
        data,cp,expandedMethodResults,cfsResults));
    verifyEqual(testCase,methodPriority.LineNum,[103; 102])
    verifyEqual(testCase,methodPriority.Rank,[1; 0.5], ...
        'AbsTol',1e-12)

    % The frequency-only and hybrid options continue to select their
    % configured lists. Limit the hybrid output to exercise truncation.
    cp.candListType = 2;
    frequencyPriority = runWithoutConsoleOutput(@() ...
        buildCentIvPriorityList(data,cp,methodResults,cfsResults));
    verifyEqual(testCase,frequencyPriority.LineNum,103)
    verifyEqual(testCase,frequencyPriority.Rank,1)

    cp.candListType = 3;
    cp.candListSize = 2;
    hybridPriority = runWithoutConsoleOutput(@() ...
        buildCentIvPriorityList(data,cp,methodResults,cfsResults));
    verifyEqual(testCase,sort(hybridPriority.LineNum),[101; 103])
    verifyEqual(testCase,hybridPriority.Rank,[1; 1], ...
        'AbsTol',1e-12)

    % Enabling candidate interconnector removal must retain internal lines
    % and exclude branch 2, which is marked cross-border in the metadata.
    cp.candListType = 1;
    cp.candListSize = 10;
    cp.candinterRem = 1;
    internalPriority = runWithoutConsoleOutput(@() ...
        buildCentIvPriorityList(data,cp,[],cfsResults));
    verifyEqual(testCase,internalPriority.LineNum,101)
    cp.candinterRem = 0;

    % If neither criterion contains a candidate, runEPlist must still
    % return its complete contract and the priority-list interface must
    % return a typed five-column table rather than index column 2 of 0x0.
    emptyCfsResults = cfsResults;
    emptyCfsResults.lineDNSList = zeros(0,2);
    emptyCfsResults.lineFreList = zeros(0,2);
    emptyMethodResults = runWithoutConsoleOutput(@() ...
        runEPlist(data,cp,emptyCfsResults,[],[]));
    verifySize(testCase,emptyMethodResults.lineDNSList,[0 2])
    verifySize(testCase,emptyMethodResults.lineFreList,[0 2])
    verifyEqual(testCase,emptyMethodResults.branchProfile,cfsResults.branchProfile)
    verifyEmpty(testCase,emptyMethodResults.showBran)
    verifySize(testCase,emptyMethodResults.showBran, ...
        [0 size(data.branch,2)])
    verifyEqual(testCase,emptyMethodResults.branch,data.branch)
    verifyEqual(testCase,emptyMethodResults.costEP,0)
    verifyEqual(testCase,emptyMethodResults.contBranchList, ...
        cp.contBranchList)
    verifyEqual(testCase,emptyMethodResults.bfpList,cp.bfpList)
    verifySize(testCase,emptyMethodResults.bfpList, ...
        [size(emptyMethodResults.branch,1) size(cp.bfpList,2)])
    verifyEqual(testCase,emptyMethodResults.disDiff,emptyCfsResults.disDiff)
    verifyTrue(testCase,emptyMethodResults.epStatus.targetMet)

    emptyPriority = runWithoutConsoleOutput(@() ...
        buildCentIvPriorityList( ...
        data,cp,emptyMethodResults,emptyCfsResults));
    verifySize(testCase,emptyPriority,[0 5])
    verifyEqual(testCase,emptyPriority.Properties.VariableNames, ...
        expectedNames)

    emptyPlan = emptyExpansionPlanTable;
    expectedPlanNames = {'LineNum','idFromBus','idToBus','LineName', ...
        'Rank','NewInvestment','Model'};
    verifySize(testCase,emptyPlan,[0 7])
    verifyEqual(testCase,emptyPlan.Properties.VariableNames,expectedPlanNames)
    verifyClass(testCase,emptyPlan.LineNum,'double')
    verifyClass(testCase,emptyPlan.idFromBus,'double')
    verifyClass(testCase,emptyPlan.idToBus,'double')
    verifyClass(testCase,emptyPlan.LineName,'string')
    verifyClass(testCase,emptyPlan.Rank,'double')
    verifyClass(testCase,emptyPlan.NewInvestment,'double')
    verifyClass(testCase,emptyPlan.Model,'string')
    verifyEqual(testCase,emptyPlan(emptyPlan.NewInvestment>=0.5,:),emptyPlan)

    % One empty criterion and all-zero scores are also valid states. The
    % selected nonempty criterion is returned, while zero scores remain
    % finite instead of becoming NaN through division by zero.
    frequencyOnlyResults = emptyCfsResults;
    frequencyOnlyResults.lineFreList = [3 8];
    cp.candListType = 2;
    cp.candListSize = 10;
    frequencyOnlyPriority = runWithoutConsoleOutput(@() ...
        buildCentIvPriorityList(data,cp,[],frequencyOnlyResults));
    verifyEqual(testCase,frequencyOnlyPriority.LineNum,103)
    verifyEqual(testCase,frequencyOnlyPriority.Rank,1)

    cp.candListType = 1;
    unavailableDnsPriority = runWithoutConsoleOutput(@() ...
        buildCentIvPriorityList(data,cp,[],frequencyOnlyResults));
    verifySize(testCase,unavailableDnsPriority,[0 5])

    zeroScoreResults = emptyCfsResults;
    zeroScoreResults.lineDNSList = [1 0; 2 0];
    zeroScorePriority = runWithoutConsoleOutput(@() ...
        buildCentIvPriorityList(data,cp,[],zeroScoreResults));
    verifyEqual(testCase,zeroScorePriority.Rank,[0; 0])
    verifyTrue(testCase,all(isfinite(zeroScorePriority.Rank)))

    % Empty list-EP results retain a truthful status for met, unmet, and
    % unavailable distance targets.
    unmetCfsResults = emptyCfsResults;
    unmetCfsResults.disDiff = [-1 -1];
    unmetMethodResults = runWithoutConsoleOutput(@() ...
        runEPlist(data,cp,unmetCfsResults,[],[]));
    verifyEqual(testCase,unmetMethodResults.disDiff,[-1 -1])
    verifyFalse(testCase,unmetMethodResults.epStatus.targetMet)
    verifyEqual(testCase,unmetMethodResults.epStatus.stopReason, ...
        "importance lists are empty")

    unknownCfsResults = emptyCfsResults;
    unknownCfsResults.disDiff = [];
    unknownCp = cp;
    unknownCp.noUpgs = 0;
    unknownMethodResults = runWithoutConsoleOutput(@() ...
        runEPlist(data,unknownCp,unknownCfsResults,[],[]));
    verifyEmpty(testCase,unknownMethodResults.disDiff)
    verifyEmpty(testCase,unknownMethodResults.epStatus.targetMet)
    verifyEqual(testCase,unknownMethodResults.epStatus.stopReason, ...
        "the minimum number of upgrades is reached")

    % PRINT must report the evaluated outcome rather than inferring
    % adequate security from an empty plan.
    printCp.symMod = 'AC';
    printCp.dispRe = 1;
    printResult.dnsNo = [];
    printResult.dnsMw = [];
    printResult.Risk = [];
    printResult.riskDiff = [];
    printResult.vulStat = [];
    printResult.showBran = zeros(0,13);
    printResult.disDiff = [];
    printResult.epRisk = struct('policy','mean-cvar','targetMet',false, ...
        'stopReason',"importance lists are exhausted", ...
        'units','MW','cvarLevel',0.99, ...
        'mean',struct('reference',10,'simulation',12), ...
        'cvar',struct('reference',20,'simulation',25));
    unmetOutput = capturePrint(printResult,struct(),printCp,1,1);
    verifyTrue(testCase,contains(unmetOutput,'risk target remains unmet'))
    verifyTrue(testCase,contains(unmetOutput,'Mean DNS (MW)'))
    verifyTrue(testCase,contains(unmetOutput,'CVaR99 (MW)'))
    verifyTrue(testCase,contains(unmetOutput,'importance lists are exhausted'))
    verifyFalse(testCase,contains(unmetOutput,'security is adequate'))

    tolerantResult = printResult;
    tolerantResult.epRisk.meanTolerance = 1;
    tolerantResult.epRisk.cvarTolerance = 2;
    tolerantResult.epRisk.meanTarget = 11;
    tolerantResult.epRisk.cvarTarget = 22;
    tolerantOutput = capturePrint(tolerantResult,struct(),printCp,1,1);
    verifyTrue(testCase,contains(tolerantOutput,'target = 11'))
    verifyTrue(testCase,contains(tolerantOutput,'target = 22'))

    printResult.epRisk.targetMet = true;
    targetOutput = capturePrint(printResult,struct(),printCp,1,1);
    verifyTrue(testCase,contains(targetOutput,'risk target is met'))
    verifyTrue(testCase,contains(targetOutput,'importance lists are exhausted'))
    verifyFalse(testCase,contains(targetOutput,'remain unmet'))

    printResult.epRisk.stopReason = "mean DNS and CVaR meet the reference target";
    riskPolicyOutput = capturePrint(printResult,struct(),printCp,1,1);
    verifyTrue(testCase,contains(riskPolicyOutput,'risk target is met'))
    verifyTrue(testCase,contains(riskPolicyOutput,'mean DNS and CVaR meet the reference target'))

    printResult.epRisk = rmfield(printResult.epRisk,'stopReason');
    printResult.epRisk.targetMet = false;
    genericOutput = capturePrint(printResult,struct(),printCp,1,1);
    verifyTrue(testCase,contains(genericOutput,'risk target remains unmet'))

    printResult = rmfield(printResult,'epRisk');
    printResult.epStatus = methodResults.epStatus;
    printResult.disDiff = methodResults.disDiff;
    distanceMetOutput = capturePrint(printResult,struct(),printCp,1,1);
    verifyTrue(testCase,contains(distanceMetOutput,'signed distribution difference is 1'))
    verifyTrue(testCase,contains(distanceMetOutput,'risk target is met'))

    printResult.epStatus = unmetMethodResults.epStatus;
    printResult.disDiff = unmetMethodResults.disDiff;
    distanceUnmetOutput = capturePrint(printResult,struct(),printCp,1,1);
    verifyTrue(testCase,contains(distanceUnmetOutput,'signed distribution difference is -1'))
    verifyTrue(testCase,contains(distanceUnmetOutput,'risk target remains unmet'))
    verifyFalse(testCase,contains(distanceUnmetOutput,'security is adequate'))

    printResult.epStatus = unknownMethodResults.epStatus;
    printResult.disDiff = unknownMethodResults.disDiff;
    unknownOutput = capturePrint(printResult,struct(),printCp,1,1);
    verifyTrue(testCase,contains(unknownOutput,'risk-target status is unavailable'))
    verifyFalse(testCase,contains(unknownOutput,'security is adequate'))

    reportTestFinding(['No-expansion, method-result, CFS-result, empty-list, ' ...
        'all three candidate-list paths, and outcome-specific printing were valid.'])
end


% Verify that retained CentIv contingencies and probabilities follow only the accepted grid.
function testCentIvContingencyAlignment(testCase)

    announceCase

    % A first-call CentIv investment is applied independently of the
    % interface iteration number. A nonempty all-zero table, as expected
    % from the first iterative CentIv run, leaves the original row order
    % unchanged.
    candidateData.branch = zeros(3,13);
    candidateData.branch(:,1:2) = [3 4; 1 2; 2 3];
    LineID = ["Line_3_4"; "Line_1_2"; "Line_2_3"];
    FromNodeNum = candidateData.branch(:,1);
    ToNodeNum = candidateData.branch(:,2);
    Status = zeros(3,1);
    Candidate = ones(3,1);
    candidateData.branchInfoTable = table(LineID,FromNodeNum,ToNodeNum,Status,Candidate);

    noInvestment = table("Line_3_4",0,'VariableNames',{'LineName','NewInvestment'});
    unchangedCandidateData = applyCentIvLineInvestments(candidateData,noInvestment);
    verifyEqual(testCase,unchangedCandidateData.branch,candidateData.branch)
    verifyEqual(testCase,unchangedCandidateData.branchInfoTable,candidateData.branchInfoTable)
    verifySize(testCase,unchangedCandidateData.branchFromCentIv,[0 13])

    lineInvestments = table(["Line_3_4"; "Line_1_2"; "Line_2_3"],[1; 0.5; 0.49],'VariableNames',{'LineName','NewInvestment'});
    expandedCandidateData = applyCentIvLineInvestments(candidateData,lineInvestments);
    expectedBuiltBranches = candidateData.branch(1:2,:);
    expectedBuiltBranches(:,11) = 1;
    verifySize(testCase,expandedCandidateData.branch,[5 13])
    verifyEqual(testCase,expandedCandidateData.branchFromCentIv,expectedBuiltBranches)
    verifyEqual(testCase,expandedCandidateData.branch(:,1:2), ...
        [expandedCandidateData.branchInfoTable.FromNodeNum ...
        expandedCandidateData.branchInfoTable.ToNodeNum])
    builtMetadata = expandedCandidateData.branchInfoTable(expandedCandidateData.branch(:,11)==1,:);
    verifyEqual(testCase,expandedCandidateData.branchInfoTable.Status,expandedCandidateData.branch(:,11))
    verifyEqual(testCase,builtMetadata.Candidate,zeros(2,1))
    builtPair = all(expandedCandidateData.branch(:,1:2)==[3 4],2);
    thresholdPair = all(expandedCandidateData.branch(:,1:2)==[1 2],2);
    rejectedPair = all(expandedCandidateData.branch(:,1:2)==[2 3],2);
    verifyEqual(testCase,sort(expandedCandidateData.branch(builtPair,11)),[0; 1])
    verifyEqual(testCase,sort(expandedCandidateData.branch(thresholdPair,11)),[0; 1])
    verifyEqual(testCase,expandedCandidateData.branch(rejectedPair,11),0)

    % A similarly prefixed result column is not the continuous investment
    % decision and must therefore not activate the 50% threshold filter.
    prefixedInvestment = table("Line_2_3",0.1,'VariableNames',{'LineName','NewInvestmentCost'});
    prefixedCandidateData = applyCentIvLineInvestments(candidateData,prefixedInvestment);
    expectedPrefixedBranch = candidateData.branch(3,:);
    expectedPrefixedBranch(:,11) = 1;
    verifyEqual(testCase,prefixedCandidateData.branchFromCentIv,expectedPrefixedBranch)

    previousBranch = zeros(4,13);
    previousBranch(:,1:2) = [3 4; 1 2; 5 6; 2 3];
    previousBranch(:,3) = [0.03; 0.01; 0.05; 0.02];
    previousBranch(:,11) = 1;

    data.bus = zeros(7,13);
    data.bus(:,1) = (1:7)';
    data.bus(:,11) = 1;
    newBranch = zeros(1,13);
    newBranch(1:3) = [6 7 0.06];
    newBranch(11) = 1;
    data.branch = [previousBranch(2,:); newBranch; previousBranch(4,:); ...
        previousBranch(1,:); previousBranch(3,:)];

    cp.contSel = 3;
    cp.contBranchSel = 1;
    cp.contBranchList = {{[1 4],3},{2,[]}};
    cp.bfp = 0.01;
    cp.bfpList = [0.1; 0.2; 0.3; 0.4];
    cp.failBranchParams = [];

    updated = updateCentIvContingencies(data,cp,previousBranch);
    verifyEqual(testCase,updated.contBranchList,{{[4 3],5},{1,[]}})
    verifyEqual(testCase,updated.bfpList,[0.2; 0.01; 0.4; 0.1; 0.3],'AbsTol',1e-12)
    % Individual and combined probability modes use the configured value
    % for a new branch while retaining every previous branch probability.
    individualProbability = cp;
    individualProbability.contBranchSel = 2;
    individualProbability.failBranchParams = [6 7 0.07];
    individual = updateCentIvContingencies(data,individualProbability,previousBranch);
    verifyEqual(testCase,individual.bfpList,[0.2; 0.07; 0.4; 0.1; 0.3],'AbsTol',1e-12)

    combinedProbability = individualProbability;
    combinedProbability.contBranchSel = 3;
    combined = updateCentIvContingencies(data,combinedProbability,previousBranch);
    verifyEqual(testCase,combined.bfpList,[0.2; 0.08; 0.4; 0.1; 0.3],'AbsTol',1e-12)

    % An identical added parallel circuit is matched by occurrence; one row
    % retains the previous value and the added row receives the default.
    parallelData = data;
    parallelData.branch = [previousBranch(2,:); previousBranch; newBranch];
    parallel = updateCentIvContingencies(parallelData,cp,previousBranch);
    parallelRows = find(ismember(parallelData.branch,previousBranch(2,:),'rows'));
    verifyEqual(testCase,sort(parallel.bfpList(parallelRows)),[0.01; 0.2],'AbsTol',1e-12)

    % The same input without an accepted line is an identity transition.
    unchangedData = data;
    unchangedData.branch = previousBranch;
    unchanged = updateCentIvContingencies(unchangedData,cp,previousBranch);
    verifyEqual(testCase,unchanged.contBranchList,cp.contBranchList)
    verifyEqual(testCase,unchanged.bfpList,cp.bfpList)

    % Both branch matrices reach the helper after updateStructs. Therefore,
    % ratings adjusted for OPF remain part of the same physical-row match.
    scaledPreviousBranch = previousBranch;
    scaledPreviousBranch(:,6:8) = [60 60 60; 70 70 70; 80 80 80; 90 90 90];
    scaledNewBranch = newBranch;
    scaledNewBranch(:,6:8) = 100;
    scaledData = data;
    scaledData.branch = [scaledPreviousBranch(2,:); scaledNewBranch; scaledPreviousBranch(4,:); ...
        scaledPreviousBranch(1,:); scaledPreviousBranch(3,:)];
    scaled = updateCentIvContingencies(scaledData,cp,scaledPreviousBranch);
    verifyEqual(testCase,scaled.contBranchList,updated.contBranchList)
    verifyEqual(testCase,scaled.bfpList,updated.bfpList,'AbsTol',1e-12)

    % A later cumulative investment starts from the last accepted topology,
    % preserving its probabilities and mapping the existing contingencies once.
    secondNewBranch = zeros(1,13);
    secondNewBranch(1:3) = [4 7 0.07];
    secondNewBranch(11) = 1;
    cumulativeData = data;
    cumulativeData.branch = [data.branch(1:2,:); secondNewBranch; data.branch(3:end,:)];
    cumulative = updateCentIvContingencies(cumulativeData,updated,data.branch);
    verifyEqual(testCase,cumulative.contBranchList,{{[5 4],6},{1,[]}})
    verifyEqual(testCase,cumulative.bfpList,[0.2; 0.01; 0.01; 0.4; 0.1; 0.3],'AbsTol',1e-12)

    % A changed or removed previous branch cannot safely reuse stored indices.
    changedData = data;
    changedData.branch(4,3) = 99;
    verifyError(testCase,@() updateCentIvContingencies(changedData,cp,previousBranch), 'Cascades:CentIvTopologyMismatch')

    wrongProbabilityCount = cp;
    wrongProbabilityCount.bfpList(end,:) = [];
    verifyError(testCase,@() updateCentIvContingencies(data,wrongProbabilityCount,previousBranch), 'Cascades:InvalidCentIvProbabilityList')

    invalidContingency = cp;
    invalidContingency.contBranchList{1}{1} = 5;
    verifyError(testCase,@() updateCentIvContingencies(data,invalidContingency,previousBranch), 'Cascades:InvalidCentIvContingencies')

    noBranchContingencies = cp;
    noBranchContingencies.contBranchSel = 0;
    noBranchContingencies.contBranchList = [];
    noBranchContingencies.bfpList = [];
    disabled = updateCentIvContingencies(data,noBranchContingencies,previousBranch);
    verifyEmpty(testCase,disabled.contBranchList)
    verifyEmpty(testCase,disabled.bfpList)

    reportTestFinding(['First-call CentIv investments were applied, and unchanged, expanded, ' ...
        'cumulative, and parallel-line grids preserved contingency identity in all three ' ...
        'branch-probability modes.'])
end


% Verify method/CFS source selection and their topology contracts.
function testPriorityListSourceContracts(testCase)

    announceCase

    [data,cp,cfsResults] = makePriorityFixture;
    cp.candListType = 1;

    % A current empty method contract is authoritative even without an
    % expansion. Falling back here could reintroduce deliberately filtered
    % baseline candidates.
    currentEmpty = struct( ...
        'lineDNSList',zeros(0,2), ...
        'lineFreList',zeros(0,2), ...
        'branch',data.branch, ...
        'showBran',zeros(0,size(data.branch,2)));
    currentEmptyPriority = runWithoutConsoleOutput(@() ...
        buildCentIvPriorityList(data,cp,currentEmpty,cfsResults));
    verifySize(testCase,currentEmptyPriority,[0 5])

    % Plain empty arrays have the same current meaning and remain
    % authoritative when they come from a nonempty method result.
    plainEmpty = currentEmpty;
    plainEmpty.lineDNSList = [];
    plainEmpty.lineFreList = [];
    plainEmptyPriority = runWithoutConsoleOutput(@() ...
        buildCentIvPriorityList(data,cp,plainEmpty,cfsResults));
    verifySize(testCase,plainEmptyPriority,[0 5])

    % Method list indices must be applied to the method topology, not to the
    % original data.branch ordering.
    permutation = [3 1 5 2 4];
    methodResults = struct( ...
        'lineDNSList',[1 10], ...
        'lineFreList',zeros(0,2), ...
        'branch',data.branch(permutation,:), ...
        'showBran',data.branch(permutation(1),:));
    methodPriority = runWithoutConsoleOutput(@() ...
        buildCentIvPriorityList(data,cp,methodResults,struct()));
    verifyEqual(testCase,methodPriority.LineNum,103)
    verifyEqual(testCase,methodPriority.idFromBus,30)
    verifyEqual(testCase,methodPriority.idToBus,40)

    % Hybrid selection also remains valid when only one current method list
    % contains candidates.
    cp.candListType = 3;
    hybridMethodPriority = runWithoutConsoleOutput(@() ...
        buildCentIvPriorityList(data,cp,methodResults,struct()));
    verifyEqual(testCase,hybridMethodPriority,methodPriority)

    % A nonempty method result is a producer contract. Missing fields or a
    % nonscalar value must fail clearly rather than silently use stale CFS data.
    incompleteMethod = rmfield(methodResults,'branch');
    verifyError(testCase,@() runWithoutConsoleOutput(@() ...
        buildCentIvPriorityList(data,cp,incompleteMethod,cfsResults)), ...
        'Cascades:InvalidMethodPriorityResults')
    verifyError(testCase,@() runWithoutConsoleOutput(@() ...
        buildCentIvPriorityList(data,cp,repmat(methodResults,1,2),cfsResults)), ...
        'Cascades:InvalidMethodPriorityResults')

    reportTestFinding(['Empty method lists, reordered topology, and malformed ' ...
        'method-result contracts followed the current source rules.'])
end


% Lock down stable sorting, duplicate removal, and list-size behavior.
function testPriorityListOrderingAndDeduplication(testCase)

    announceCase

    [data,cp,cfsResults] = makePriorityFixture;
    cfsResults.lineDNSList = [1 10; 2 5; 1 1; 3 5];
    cfsResults.lineFreList = [2 20; 4 20; 5 10];

    cp.candListType = 1;
    cp.candListSize = 20;
    dnsPriority = runWithoutConsoleOutput(@() ...
        buildCentIvPriorityList(data,cp,[],cfsResults));
    verifyEqual(testCase,dnsPriority.LineNum,[101; 102; 103])
    verifyEqual(testCase,dnsPriority.Rank,[1; 0.5; 0.5], ...
        'AbsTol',1e-12)

    cp.candListType = 3;
    hybridPriority = runWithoutConsoleOutput(@() ...
        buildCentIvPriorityList(data,cp,[],cfsResults));
    verifyEqual(testCase,hybridPriority.LineNum, ...
        [101; 102; 104; 103; 105])
    verifyEqual(testCase,hybridPriority.Rank, ...
        [1; 1; 1; 0.5; 0.5],'AbsTol',1e-12)

    cp.candListSize = 3;
    truncatedPriority = runWithoutConsoleOutput(@() ...
        buildCentIvPriorityList(data,cp,[],cfsResults));
    verifyEqual(testCase,truncatedPriority.LineNum,[101; 102; 104])

    reportTestFinding(['Stable ordering retained the first DNS duplicate, ' ...
        'the hybrid list retained the highest-ranked duplicate, and truncation was exact.'])
end


% Verify interconnector filtering for both CFS and method-result topologies.
function testPriorityListInterconnectorOptions(testCase)

    announceCase

    [data,cp,cfsResults] = makePriorityFixture;
    allBranches = (1:size(data.branch,1))';
    cfsResults.lineDNSList = [allBranches, ...
        (size(data.branch,1):-1:1)'];
    cfsResults.lineFreList = zeros(0,2);
    cp.candListType = 1;
    cp.candinterRem = 1;

    internalPriority = runWithoutConsoleOutput(@() ...
        buildCentIvPriorityList(data,cp,[],cfsResults));
    verifyEqual(testCase,internalPriority.LineNum,[101; 103; 105])

    crossBorderOnly = cfsResults;
    crossBorderOnly.lineDNSList = [2 10; 4 5];
    emptyPriority = runWithoutConsoleOutput(@() ...
        buildCentIvPriorityList(data,cp,[],crossBorderOnly));
    verifySize(testCase,emptyPriority,[0 5])

    % Method lists use their own topology. Reorder that topology and append
    % a cross-border parallel circuit to verify endpoint-based filtering.
    permutation = [5 4 3 2 1];
    methodBranch = [data.branch(permutation,:); data.branch(2,:)];
    methodResults = struct( ...
        'lineDNSList',[(1:6)' (6:-1:1)'], ...
        'lineFreList',zeros(0,2), ...
        'branch',methodBranch, ...
        'showBran',methodBranch(end,:));
    methodPriority = runWithoutConsoleOutput(@() ...
        buildCentIvPriorityList(data,cp,methodResults,cfsResults));
    verifyEqual(testCase,methodPriority.LineNum,[105; 103; 101])

    cp.candinterRem = 0;
    unfilteredPriority = runWithoutConsoleOutput(@() ...
        buildCentIvPriorityList(data,cp,[],cfsResults));
    verifyEqual(testCase,unfilteredPriority.LineNum,(101:105)')
    unfilteredMethodPriority = runWithoutConsoleOutput(@() ...
        buildCentIvPriorityList(data,cp,methodResults,cfsResults));
    verifyEqual(testCase,unfilteredMethodPriority.LineNum, ...
        [105; 104; 103; 102; 101; 102])

    reportTestFinding(['The option filtered CFS and reordered method ' ...
        'topologies, including an added parallel circuit.'])
end


% Verify endpoint metadata mapping, including the documented first parallel match.
function testPriorityListMetadataMapping(testCase)

    announceCase

    [data,cp,cfsResults] = makePriorityFixture;
    cp.candListType = 1;

    % Parallel branch rows share the first matching CentIv endpoint
    % identifier in the output table.
    parallelData = data;
    parallelData.branch(2,1:2) = parallelData.branch(1,1:2);
    parallelData.branchInfoTable.FromNodeNum(2) = ...
        parallelData.branchInfoTable.FromNodeNum(1);
    parallelData.branchInfoTable.ToNodeNum(2) = ...
        parallelData.branchInfoTable.ToNodeNum(1);
    parallelResults = cfsResults;
    parallelResults.lineDNSList = [2 10];
    parallelPriority = runWithoutConsoleOutput(@() ...
        buildCentIvPriorityList(parallelData,cp,[],parallelResults));
    verifyEqual(testCase,parallelPriority.LineNum,101)

    % Additional list columns are outside the interface contract and do not
    % alter the branch index or score used for the output.
    extraColumnResults = cfsResults;
    extraColumnResults.lineDNSList = [1 10 999];
    extraColumnPriority = runWithoutConsoleOutput(@() ...
        buildCentIvPriorityList(data,cp,[],extraColumnResults));
    verifyEqual(testCase,extraColumnPriority.LineNum,101)
    verifyEqual(testCase,extraColumnPriority.Rank,1)

    missingMetadataData = data;
    missingMetadataData.branch(5,1:2) = [999 1000];
    missingMetadataResults = cfsResults;
    missingMetadataResults.lineDNSList = [5 10];
    verifyError(testCase,@() runWithoutConsoleOutput(@() ...
        buildCentIvPriorityList(missingMetadataData,cp,[],missingMetadataResults)), ...
        'Cascades:MissingPriorityBranchMetadata')

    reversedData = data;
    reversedData.branch(5,1:2) = fliplr(data.branch(1,1:2));
    reversedResults = cfsResults;
    reversedResults.lineDNSList = [5 10];
    verifyError(testCase,@() runWithoutConsoleOutput(@() ...
        buildCentIvPriorityList(reversedData,cp,[],reversedResults)), ...
        'Cascades:MissingPriorityBranchMetadata')

    reportTestFinding(['Metadata mapping retained the first parallel match, ' ...
        'ignored extra list columns, and rejected absent or reversed endpoints.'])
end


% Verify clear diagnostics for invalid helper inputs.
function testPriorityListValidationErrors(testCase)

    announceCase

    [data,cp,cfsResults] = makePriorityFixture;

    invalidType = cp;
    invalidType.candListType = 4;
    verifyError(testCase,@() runWithoutConsoleOutput(@() ...
        buildCentIvPriorityList(data,invalidType,[],cfsResults)), ...
        'Cascades:InvalidCandidateListType')

    invalidLists = { ...
        1, ...
        "not numeric", ...
        strings(0,0), ...
        [1 NaN], ...
        [1 Inf]};
    for i = 1:numel(invalidLists)
        invalidResults = cfsResults;
        invalidResults.lineDNSList = invalidLists{i};
        cp.candListType = 1;
        verifyError(testCase,@() runWithoutConsoleOutput(@() ...
            buildCentIvPriorityList(data,cp,[],invalidResults)), ...
            'Cascades:InvalidPriorityList')
    end

    for branchIndex = [0 -1 1.5 size(data.branch,1)+1]
        invalidResults = cfsResults;
        invalidResults.lineDNSList = [branchIndex 10];
        verifyError(testCase,@() runWithoutConsoleOutput(@() ...
            buildCentIvPriorityList(data,cp,[],invalidResults)), ...
            'Cascades:InvalidPriorityBranchIndex')
    end

    verifyError(testCase,@() runWithoutConsoleOutput(@() ...
        buildCentIvPriorityList(data,cp,[],struct())), ...
        'Cascades:MissingPriorityLists')

    narrowMetadata = data;
    narrowMetadata.branchInfoTable = data.branchInfoTable(:,1:3);
    verifyError(testCase,@() runWithoutConsoleOutput(@() ...
        buildCentIvPriorityList(narrowMetadata,cp,[],cfsResults)), ...
        'Cascades:InvalidBranchInfoTable')

    reportTestFinding(['Invalid types, list contents, branch indices, CFS ' ...
        'contracts, and metadata tables all produced specific diagnostics.'])
end


% Verify the producer/helper chain when interconnector filtering removes all lists.
function testEPlistInterconnectorFilteringToEmpty(testCase)

    announceCase

    [data,cp,cfsResults] = makePriorityFixture;
    cp.bfp = 0;
    cp.budget = 0;
    cp.noUpgs = [];
    cp.strategy = 1;
    cp.numNB = 1;
    cp.contType = 1;
    cp.simHours = 1;
    cp.Ref = struct('dnsNo',1,'dnsMw',1);
    cp.candinterRem = 1;
    cp.candListType = 1;

    cfsResults.disDiff = [1 1];
    cfsResults.lineDNSList = [2 10; 4 5];
    cfsResults.lineFreList = [4 7];

    methodResults = runWithoutConsoleOutput(@() ...
        runEPlist(data,cp,cfsResults,[],[]));
    verifySize(testCase,methodResults.lineDNSList,[0 2])
    verifySize(testCase,methodResults.lineFreList,[0 2])
    verifySize(testCase,methodResults.showBran, ...
        [0 size(data.branch,2)])

    % The same post-filter empty-list path must retain an unmet mean-CVaR
    % assessment and its exact stopping reason without running a candidate.
    meanCVaRCp = cp;
    meanCVaRCp.epRiskPolicy = 'mean-cvar';
    meanCVaRCp.dnsResType = 2;
    meanCVaRCp.Ref = struct('dnsNo',ones(100,1),'dnsMw',ones(100,1), ...
        'numC',100,'zeroDNSOmitted',false);
    meanCVaRResults = cfsResults;
    meanCVaRResults.dnsNo = 2*ones(100,1);
    meanCVaRResults.dnsMw = 2*ones(100,1);
    exhaustedMeanCVaR = runWithoutConsoleOutput(@() ...
        runEPlist(data,meanCVaRCp,meanCVaRResults,[],[]));
    verifyFalse(testCase,exhaustedMeanCVaR.epRisk.targetMet)
    verifyEqual(testCase,exhaustedMeanCVaR.epRisk.stopReason, ...
        "importance lists are empty")

    priority = runWithoutConsoleOutput(@() ...
        buildCentIvPriorityList(data,cp,methodResults,cfsResults));
    verifySize(testCase,priority,[0 5])

    % Plain [] inputs follow the early no-list route and are canonicalized.
    noLists = cfsResults;
    noLists.lineDNSList = [];
    noLists.lineFreList = [];
    noListResults = runWithoutConsoleOutput(@() ...
        runEPlist(data,cp,noLists,[],[]));
    verifySize(testCase,noListResults.lineDNSList,[0 2])
    verifySize(testCase,noListResults.lineFreList,[0 2])

    % Endpoint orientation is irrelevant to the metadata classification.
    reversedMetadata = data;
    reversedMetadata.branchInfoTable.FromNodeNum = ...
        data.branchInfoTable.ToNodeNum;
    reversedMetadata.branchInfoTable.ToNodeNum = ...
        data.branchInfoTable.FromNodeNum;
    reversedResults = runWithoutConsoleOutput(@() ...
        runEPlist(reversedMetadata,cp,cfsResults,[],[]));
    verifySize(testCase,reversedResults.lineDNSList,[0 2])
    verifySize(testCase,reversedResults.lineFreList,[0 2])

    % Invalid, misaligned, or contradictory metadata must fail before an
    % expansion is evaluated. These checks run only when candinterRem is enabled.
    missingMetadata = rmfield(data,'branchInfoTable');
    verifyError(testCase,@() runEPlist( ...
        missingMetadata,cp,cfsResults,[],[]), ...
        'Cascades:InvalidCrossBorderMetadata')

    misalignedMetadata = data;
    misalignedMetadata.branchInfoTable.FromNodeNum(1) = 999999;
    verifyError(testCase,@() runEPlist( ...
        misalignedMetadata,cp,cfsResults,[],[]), ...
        'Cascades:InvalidCrossBorderMetadata')

    invalidFlag = data;
    invalidFlag.branchInfoTable.Ind_CrossBorder = double( ...
        invalidFlag.branchInfoTable.Ind_CrossBorder);
    invalidFlag.branchInfoTable.Ind_CrossBorder(1) = 2;
    verifyError(testCase,@() runEPlist( ...
        invalidFlag,cp,cfsResults,[],[]), ...
        'Cascades:InvalidCrossBorderMetadata')

    conflictingParallel = data;
    conflictingParallel.branch(2,1:2) = conflictingParallel.branch(1,1:2);
    conflictingParallel.branchInfoTable.FromNodeNum(2) = ...
        conflictingParallel.branchInfoTable.FromNodeNum(1);
    conflictingParallel.branchInfoTable.ToNodeNum(2) = ...
        conflictingParallel.branchInfoTable.ToNodeNum(1);
    verifyError(testCase,@() runEPlist( ...
        conflictingParallel,cp,cfsResults,[],[]), ...
        'Cascades:ConflictingCrossBorderMetadata')

    reportTestFinding(['runEPlist retained authoritative 0-by-2 lists, ' ...
        'accepted reversed endpoints, and rejected missing, misaligned, ' ...
        'invalid, or contradictory cross-border metadata.'])
end


% Verify independent importance rankings and strict ranked-prefix budgets.
function testPotentialSystemIndependentStrategiesAndBudget(testCase)

    announceCase

    branch = zeros(6,23);
    branch(:,1:2) = [10 11; 20 21; 30 31; 40 41; 50 51; 60 61];
    branch(:,6:8) = 100;
    branch(:,11) = 1;
    branch(:,22) = [10; 20; 5; 7; 11; 13];
    branch(:,23) = 1;

    dnsList = [5 60; 2 50; 4 40; 1 30];
    frequencyList = [3 20; 5 10];
    [systemS,systemF,systemSF,branchS,branchF,branchSF, ...
        mapS,mapF,mapSF] = ...
        potentialSystem(branch,dnsList,frequencyList,3);

    % DNS and frequency retain their independent sizes. The hybrid follows
    % importance order S1,F1,S2 and is sorted only for topology insertion.
    verifyEqual(testCase,branchS,[2;4;5])
    verifyEqual(testCase,branchF,[3;5])
    verifyEqual(testCase,branchSF,[2;3;5])
    verifySize(testCase,systemS,[size(branch,1)+3 size(branch,2)])
    verifySize(testCase,systemF,[size(branch,1)+2 size(branch,2)])
    verifySize(testCase,systemSF,[size(branch,1)+3 size(branch,2)])
    verifyEqual(testCase,systemS(mapS.oldToNew,:),branch)
    verifyEqual(testCase,systemF(mapF.oldToNew,:),branch)
    verifyEqual(testCase,systemSF(mapSF.oldToNew,:),branch)

    % Complete overlap must not shrink any source strategy.
    overlapList = [5 40; 2 30; 4 20; 1 10];
    [~,~,~,overlapS,overlapF,overlapSF] = ...
        potentialSystem(branch,overlapList,overlapList,4);
    verifyEqual(testCase,overlapS,[1;2;4;5])
    verifyEqual(testCase,overlapF,[1;2;4;5])
    verifyEqual(testCase,overlapSF,[1;2;4;5])

    % A sparse or empty list cannot reduce the better supplied strategy.
    sparseFrequency = [3 10];
    [~,~,~,sparseS,sparseF,sparseSF] = potentialSystem( ...
        branch,[4 30; 2 20; 1 10],sparseFrequency,3);
    verifyEqual(testCase,sparseS,[1;2;4])
    verifyEqual(testCase,sparseF,3)
    verifyEqual(testCase,sparseSF,[2;3;4])
    [~,~,~,emptyS,emptyF,emptySF] = potentialSystem( ...
        branch,zeros(0,2),[3 20; 1 10],3);
    verifyEmpty(testCase,emptyS)
    verifyEqual(testCase,emptyF,[1;3])
    verifyEqual(testCase,emptySF,[1;3])

    % Strategy 0 compares all independently sized candidates. Fixed
    % strategies do not use another list merely because their own leading
    % ranked branch is unaffordable.
    candidateSystems = {systemS systemF systemSF};
    candidateBranches = {branchS branchF branchSF};
    candidateMaps = {mapS mapF mapSF};
    [allSystems,allBranches,allMaps] = ...
        selectListExpansionCandidates(0,candidateSystems, ...
            candidateBranches,candidateMaps,[true true]);
    verifyEqual(testCase,allSystems,candidateSystems)
    verifyEqual(testCase,allBranches,candidateBranches)
    verifyEqual(testCase,allMaps,candidateMaps)

    [hybridSystem,hybridBranches,hybridMap] = ...
        selectListExpansionCandidates(3,candidateSystems, ...
            candidateBranches,candidateMaps,[true true]);
    verifyEqual(testCase,hybridSystem,candidateSystems(3))
    verifyEqual(testCase,hybridBranches,candidateBranches(3))
    verifyEqual(testCase,hybridMap,candidateMaps(3))
    [emptyHybridSystem,emptyHybridBranches] = ...
        selectListExpansionCandidates(3,candidateSystems, ...
            {branchS,branchF,zeros(0,1)},candidateMaps,[true true]);
    verifyEmpty(testCase,emptyHybridSystem)
    verifyEmpty(testCase,emptyHybridBranches)

    unaffordableDNSBranches = {zeros(0,1),branchF,branchSF};
    [fixedDNSSystems,fixedDNSBranches] = ...
        selectListExpansionCandidates(1,candidateSystems, ...
            unaffordableDNSBranches,candidateMaps,[true true]);
    verifyEmpty(testCase,fixedDNSSystems)
    verifyEmpty(testCase,fixedDNSBranches)

    [fallbackSystems,fallbackBranches] = ...
        selectListExpansionCandidates(1,candidateSystems, ...
            unaffordableDNSBranches,candidateMaps,[false true]);
    verifyEqual(testCase,fallbackSystems,candidateSystems(2))
    verifyEqual(testCase,fallbackBranches,candidateBranches(2))

    unaffordableFrequencyBranches = ...
        {branchS,zeros(0,1),branchSF};
    [fixedFrequencySystems,fixedFrequencyBranches] = ...
        selectListExpansionCandidates(2,candidateSystems, ...
            unaffordableFrequencyBranches,candidateMaps,[true true]);
    verifyEmpty(testCase,fixedFrequencySystems)
    verifyEmpty(testCase,fixedFrequencyBranches)

    [frequencyFallbackSystems,frequencyFallbackBranches] = ...
        selectListExpansionCandidates(2,candidateSystems, ...
            unaffordableFrequencyBranches,candidateMaps,[true false]);
    verifyEqual(testCase,frequencyFallbackSystems,candidateSystems(1))
    verifyEqual(testCase,frequencyFallbackBranches,candidateBranches(1))

    duplicateCandidates = {branchS,branchS,branchSF};
    duplicateSystems = {systemS,systemS,systemSF};
    duplicateMaps = {mapS,mapS,mapSF};
    [deduplicatedSystems,deduplicatedBranches] = ...
        selectListExpansionCandidates(0,duplicateSystems, ...
            duplicateCandidates,duplicateMaps,[true true]);
    verifyEqual(testCase,deduplicatedSystems,candidateSystems([1 3]))
    verifyEqual(testCase,deduplicatedBranches,duplicateCandidates([1 3]))

    verifyError(testCase,@() selectListExpansionCandidates( ...
        4,candidateSystems,candidateBranches,candidateMaps,[true true]), ...
        'Cascades:InvalidExpansionStrategy')

    % Costs [10,20,5] prove that only the leading affordable prefix is
    % retained: the cheaper third item is not selected after item two fails.
    budgetList = [1 30; 2 20; 3 10];
    remaining = [9 10 11 29 30 34 35];
    expected = {zeros(0,1),1,1,1,[1;2],[1;2],[1;2;3]};
    for i = 1:numel(remaining)
        [~,~,~,budgetS] = potentialSystem( ...
            branch,budgetList,zeros(0,2),3,remaining(i));
        verifyEqual(testCase,budgetS,expected{i})
    end

    % Affordability uses importance order before numeric branch sorting.
    rankedByImportance = [3 30; 1 20; 2 10];
    [~,~,~,rankedBudgetS] = potentialSystem( ...
        branch,rankedByImportance,zeros(0,2),3,15);
    verifyEqual(testCase,rankedBudgetS,[1;3])

    verifyError(testCase,@() potentialSystem( ...
        branch,dnsList,frequencyList,0), ...
        'Cascades:InvalidExpansionBatchSize')
    verifyError(testCase,@() potentialSystem( ...
        branch,dnsList,frequencyList,1,-Inf), ...
        'Cascades:InvalidRemainingExpansionBudget')

    reportTestFinding(['DNS, frequency, and hybrid candidates retained ' ...
        'independent ranked selections, and strict budgets retained only ' ...
        'the leading affordable prefix.'])
end


% Verify that list expansion never exceeds a positive investment budget.
function testEPlistStrictBudget(testCase)

    announceCase

    data = testCase.TestData.data;
    cp = testCase.TestData.cp;
    if isfield(cp,'assignSR'), cp = rmfield(cp,'assignSR'); end
    cfsResults = testCase.TestData.acResult;
    candidateIdx = 1;

    verifyGreaterThan(testCase,min(data.branch(:,22)),0)
    verifyGreaterThan(testCase,min(data.branch(:,23)),0)
    lineCost = data.branch(candidateIdx,22)*data.branch(candidateIdx,23);
    verifyGreaterThan(testCase,lineCost,1)
    verifyGreaterThan(testCase, ...
        min(data.branch(:,22).*data.branch(:,23)),1)

    emptyPlan = zeros(0,size(data.branch,2));
    [goodRiskCondition,goodRiskBudget] = selectCondition( ...
        emptyPlan,data.branch,lineCost,[1 1],1,1,[]);
    [badRiskCondition,badRiskBudget] = selectCondition( ...
        emptyPlan,data.branch,lineCost,[-1 -1],1,1,[]);
    [exhaustedCondition,exhaustedBudget] = selectCondition( ...
        data.branch(candidateIdx,:),data.branch,lineCost,[-1 -1],1,2,[]);
    verifyTrue(testCase,goodRiskCondition)
    verifyTrue(testCase,badRiskCondition)
    verifyEqual(testCase,goodRiskBudget,lineCost)
    verifyEqual(testCase,badRiskBudget,lineCost)
    verifyFalse(testCase,exhaustedCondition)
    verifyEqual(testCase,exhaustedBudget,0,'AbsTol',1e-12)

    cp.noUpgs = [];
    cp.strategy = 1;
    cp.numNB = 1;
    cp.contType = 1;
    cp.candinterRem = 0;
    cp.bfpList = (1:size(data.branch,1))' * 1e-5;
    cp.Ref = struct( ...
        'dnsNo',cfsResults.dnsNo, ...
        'dnsMw',cfsResults.dnsMw, ...
        'Risk',cfsResults.Risk, ...
        'nlf',cfsResults.lineTripped, ...
        'numC',1);
    % Positive values indicate that the security target is already met.
    % A positive budget intentionally activates expansion nevertheless.
    cfsResults.disDiff = [1 1];
    cfsResults.lineDNSList = [candidateIdx 10];
    cfsResults.lineFreList = [candidateIdx 10];

    % With no budget or minimum-upgrade mandate, an initially met mean-CVaR
    % target returns the intact system without entering the candidate loop.
    targetMetCp = cp;
    targetMetCp.budget = 0;
    targetMet = runWithoutConsoleOutput(@() runEPlist(data,targetMetCp,cfsResults,[],[]));
    verifyEmpty(testCase,targetMet.showBran)
    verifyTrue(testCase,targetMet.epRisk.targetMet)
    verifyEqual(testCase,targetMet.disDiff,cfsResults.disDiff)
    verifyEqual(testCase,targetMet.branchProfile,cfsResults.branchProfile)
    verifyEqual(testCase,targetMet.epRisk.stopReason, ...
        "mean DNS and CVaR meet the reference target")
    verifyTrue(testCase,targetMet.epStatus.targetMet)
    verifyEqual(testCase,targetMet.epStatus.stopReason,targetMet.epRisk.stopReason)
    verifyFalse(testCase,isfield(targetMet.epRisk,'guardPassed'))
    verifyFalse(testCase,isfield(targetMet.epRisk,'policyOverridden'))

    cp.budget = lineCost-1;
    belowBudget = runWithoutConsoleOutput(@() ...
        runEPlist(data,cp,cfsResults,[],[]));
    verifyEmpty(testCase,belowBudget.showBran)
    verifyEqual(testCase,belowBudget.costEP,0)
    verifyEqual(testCase,belowBudget.branch,data.branch)
    verifyEqual(testCase,belowBudget.adjustedRating,data.adjustedRating)
    verifyEqual(testCase,belowBudget.epRisk.stopReason, ...
        "the remaining budget cannot fund the next ranked branch")
    verifyEqual(testCase,belowBudget.epStatus.stopReason,belowBudget.epRisk.stopReason)
    budgetStopOutput = evalc('PRINT(belowBudget,data,cp,1,1);');
    verifyTrue(testCase,contains(budgetStopOutput,'signed distribution difference'))
    verifyTrue(testCase,contains(budgetStopOutput,'risk target is met'))
    verifyTrue(testCase,contains(budgetStopOutput,'remaining budget cannot fund the next ranked branch'))

    % A fixed DNS strategy must not switch to a cheaper frequency line
    % merely because the first DNS line is unaffordable. Such a switch
    % would bypass the strict leading-prefix rule.
    lineCosts = data.branch(:,22).*data.branch(:,23);
    cheapIdx = find(lineCosts == min(lineCosts),1,'first');
    expensiveIdx = find(lineCosts > lineCosts(cheapIdx),1,'first');
    verifyNotEmpty(testCase,expensiveIdx)
    cfsResults.lineDNSList = [expensiveIdx 10];
    cfsResults.lineFreList = [cheapIdx 10];
    cp.budget = lineCosts(cheapIdx);
    noBudgetBypass = runWithoutConsoleOutput(@() ...
        runEPlist(data,cp,cfsResults,[],[]));
    verifyEmpty(testCase,noBudgetBypass.showBran)
    verifyEqual(testCase,noBudgetBypass.costEP,0)

    cfsResults.lineDNSList = [candidateIdx 10];
    cfsResults.lineFreList = [candidateIdx 10];

    cp.budget = lineCost;
    exactBudget = runWithoutConsoleOutput(@() ...
        runEPlist(data,cp,cfsResults,[],[]));
    verifySize(testCase,exactBudget.showBran,[1 size(data.branch,2)])
    verifyEqual(testCase,exactBudget.showBran,data.branch(candidateIdx,:))
    verifyEqual(testCase,exactBudget.costEP,lineCost)
    verifyEqual(testCase,exactBudget.branchProfile.branch,exactBudget.branch)
    verifyEqual(testCase,height(exactBudget.branchProfile.metrics),size(exactBudget.branch,1))
    verifyEqual(testCase,exactBudget.epRisk.stopReason, ...
        "the expansion budget is exhausted")
    verifyEqual(testCase,exactBudget.epStatus.stopReason,exactBudget.epRisk.stopReason)

    % The optional distance policy retains the existing disDiff-controlled
    % expansion and does not require mean-CVaR result fields.
    distancePolicyCp = cp;
    distancePolicyCp.epRiskPolicy = 'distance';
    distancePolicy = runWithoutConsoleOutput(@() ...
        runEPlist(data,distancePolicyCp,cfsResults,[],[]));
    verifyEqual(testCase,distancePolicy.showBran,data.branch(candidateIdx,:))
    verifyEqual(testCase,distancePolicy.costEP,lineCost)
    verifyFalse(testCase,isfield(distancePolicy,'epRisk'))
    verifyEqual(testCase,distancePolicy.epStatus.policy,'distance')

    emptyDistanceResults = cfsResults;
    emptyDistanceResults.lineDNSList = zeros(0,2);
    emptyDistanceResults.lineFreList = zeros(0,2);
    distancePolicyCp.Ref = [];
    emptyDistancePlan = runWithoutConsoleOutput(@() ...
        runEPlist(data,distancePolicyCp,emptyDistanceResults,[],[]));
    verifyEmpty(testCase,emptyDistancePlan.showBran)
    verifyEqual(testCase,emptyDistancePlan.disDiff,emptyDistanceResults.disDiff)
    verifyTrue(testCase,emptyDistancePlan.epStatus.targetMet)

    cp.budget = lineCost+1;
    aboveBudget = runWithoutConsoleOutput(@() ...
        runEPlist(data,cp,cfsResults,[],[]));
    verifySize(testCase,aboveBudget.showBran,[1 size(data.branch,2)])
    verifyEqual(testCase,aboveBudget.costEP,lineCost)
    verifyLessThanOrEqual(testCase,aboveBudget.costEP,cp.budget)

    [expectedBranch,~,~,expectedMap,~,~] = ...
        updateBranchList(data.branch,candidateIdx,[],[]);
    verifyEqual(testCase,aboveBudget.branch,expectedBranch)
    verifyEqual(testCase,aboveBudget.adjustedRating, ...
        remapAdjustedRating(data.branch,data.adjustedRating, ...
            expectedBranch,expectedMap))
    verifyEqual(testCase,aboveBudget.bfpList, ...
        cp.bfpList(expectedMap.newToOld,:))

    % Exercise a genuinely risk-driven mean-CVaR expansion. Branch 93 is
    % the initiating outage in the frozen AC fixture; its added parallel
    % circuit lowers both the one-event mean and CVaR enough to meet a
    % reference set just below the initial result.
    riskDrivenCp = cp;
    riskDrivenCp.budget = 0;
    riskDrivenCp.noUpgs = [];
    riskDrivenCp.Ref.dnsMw = cfsResults.dnsMw-1;
    riskDrivenCp.Ref.dnsNo = cfsResults.dnsNo .* ...
        (riskDrivenCp.Ref.dnsMw./cfsResults.dnsMw);
    riskDrivenResults = cfsResults;
    riskDrivenResults.lineDNSList = [93 10];
    riskDrivenResults.lineFreList = zeros(0,2);
    riskDrivenExpansion = runWithoutConsoleOutput(@() ...
        runEPlist(data,riskDrivenCp,riskDrivenResults,[],[]));
    verifyEqual(testCase,riskDrivenExpansion.showBran,data.branch(93,:))
    verifyLessThan(testCase,riskDrivenExpansion.epRisk.mean.simulation, ...
        mean(cfsResults.dnsMw))
    verifyTrue(testCase,riskDrivenExpansion.epRisk.targetMet)
    verifyEqual(testCase,riskDrivenExpansion.epRisk.stopReason, ...
        "mean DNS and CVaR meet the reference target")
    verifyTrue(testCase,riskDrivenExpansion.epStatus.targetMet)
    riskPrintCp = riskDrivenCp;
    riskPrintCp.dispRe = 1;
    riskPrintOutput = evalc('PRINT(riskDrivenExpansion,data,riskPrintCp,1,1);');
    verifyTrue(testCase,contains(riskPrintOutput,'Mean DNS (MW)'))
    verifyTrue(testCase,contains(riskPrintOutput,'CVaR99 (MW)'))
    verifyTrue(testCase,contains(riskPrintOutput,'risk target is met'))
    verifyTrue(testCase,contains(riskPrintOutput,'The best expansion plan is'))
    verifyFalse(testCase,contains(riskPrintOutput,'Supporting branch profile'))
    detailedCp = riskPrintCp;
    detailedCp.dispRe = 2;
    detailedOutput = capturePrint(riskDrivenExpansion,data,detailedCp,1,4);
    verifyEqual(testCase,count(string(detailedOutput),'Supporting branch profile'),1)
    verifyGreaterThan(testCase,strfind(detailedOutput,'Supporting branch profile'), ...
        strfind(detailedOutput,'Frequency of line overload occurrence importance list:'))
    verifyLessThan(testCase,strfind(detailedOutput,'Supporting branch profile'), ...
        strfind(detailedOutput,'The most important buses for system security are:'))
    unmetRiskExpansion = riskDrivenExpansion;
    unmetRiskExpansion.epRisk.targetMet = false;
    unmetRiskExpansion.epStatus.targetMet = false;
    unmetRiskExpansion.epRisk.stopReason = "the expansion budget is exhausted";
    unmetRiskExpansion.epStatus.stopReason = unmetRiskExpansion.epRisk.stopReason;
    unmetRiskOutput = evalc('PRINT(unmetRiskExpansion,data,riskPrintCp,1,1);');
    verifyTrue(testCase,contains(unmetRiskOutput,'risk target remains unmet'))
    verifyTrue(testCase,contains(unmetRiskOutput,'expansion budget is exhausted'))
    verifyTrue(testCase,contains(unmetRiskOutput,'The best expansion plan is'))

    % The distance policy retains its established signed-distance stopping
    % logic in risk-driven mode and does not attach mean-CVaR results.
    distanceRiskCp = riskDrivenCp;
    distanceRiskCp.epRiskPolicy = 'distance';
    distanceRiskResults = riskDrivenResults;
    distanceRiskResults.disDiff(1) = -1;
    distanceRiskExpansion = runWithoutConsoleOutput(@() ...
        runEPlist(data,distanceRiskCp,distanceRiskResults,[],[]));
    verifyEqual(testCase,distanceRiskExpansion.showBran,data.branch(93,:))
    verifyGreaterThanOrEqual(testCase,distanceRiskExpansion.disDiff(1),0)
    verifyFalse(testCase,isfield(distanceRiskExpansion,'epRisk'))
    verifyTrue(testCase,distanceRiskExpansion.epStatus.targetMet)
    distancePrintCp = distanceRiskCp;
    distancePrintCp.dispRe = 1;
    distancePrintOutput = evalc('PRINT(distanceRiskExpansion,data,distancePrintCp,1,1);');
    verifyTrue(testCase,contains(distancePrintOutput,'risk target is met'))
    verifyEqual(testCase,count(string(distancePrintOutput), ...
        "The distribution difference is:"),1)
    verifyTrue(testCase,contains(distancePrintOutput,'Positive values indicate'))

    noCostBranch = data.branch(:,1:13);
    verifyError(testCase,@() selectCondition( ...
        zeros(0,13),noCostBranch,1,[1 1],1,1,[]), ...
        'Cascades:MissingExpansionCostData')
    invalidLength = data.branch;
    invalidLength(1,23) = 0;
    verifyError(testCase,@() selectCondition( ...
        zeros(0,size(invalidLength,2)),invalidLength,1, ...
        [1 1],1,1,[]), ...
        'Cascades:InvalidExpansionCostData')
    verifyError(testCase,@() selectCondition( ...
        data.branch(candidateIdx,:),data.branch,lineCost-1, ...
        [1 1],1,1,[]), ...
        'Cascades:ExpansionBudgetExceeded')
    verifyError(testCase,@() selectCondition( ...
        zeros(0,size(data.branch,2)),data.branch,NaN, ...
        [1 1],1,1,[]), ...
        'Cascades:InvalidExpansionBudget')
    invalidBudgets = {'1',1+1i,[1 2]};
    for i = 1 : numel(invalidBudgets)
        verifyError(testCase,@() selectCondition( ...
            zeros(0,size(data.branch,2)),data.branch,invalidBudgets{i}, ...
            [1 1],1,1,[]), ...
            'Cascades:InvalidExpansionBudget')
    end
    [integerBudgetCondition,integerRemainingBudget] = selectCondition( ...
        zeros(0,size(data.branch,2)),data.branch,uint32(1), ...
        [1 1],1,1,[]);
    verifyTrue(testCase,integerBudgetCondition)
    verifyEqual(testCase,integerRemainingBudget,1)

    % Roundoff at an exact decimal budget boundary must neither remove the
    % second ranked branch nor report that the mathematical total exceeds
    % the strict budget.
    fractionalBranch = data.branch(1:2,:);
    fractionalBranch(:,22) = [0.1; 0.2];
    fractionalBranch(:,23) = 1;
    [~,~,~,fractionalSelection] = potentialSystem( ...
        fractionalBranch,[1 2; 2 1],zeros(0,2),2,0.3);
    verifyEqual(testCase,fractionalSelection,[1; 2])
    [fractionalCondition,fractionalRemaining] = selectCondition( ...
        fractionalBranch,fractionalBranch,0.3,[1; 1],1,1,[]);
    verifyFalse(testCase,fractionalCondition)
    verifyEqual(testCase,fractionalRemaining,0)

    [condition,remainingBudget] = selectCondition( ...
        zeros(0,13),noCostBranch,0,[1 1],1,1,[]);
    verifyFalse(testCase,condition)
    verifyEqual(testCase,remainingBudget,Inf)

    % noUpgs is a minimum. Equality meets both the risk target and the
    % requested number of upgrades, while an unmet minimum remains active
    % after the risk-only iteration limit.
    oneUpgrade = data.branch(candidateIdx,:);
    verifyFalse(testCase,selectCondition(emptyPlan,data.branch,0,[0; 0],1,1,[]))
    verifyFalse(testCase,selectCondition(emptyPlan,data.branch,0,[],1,1,0))
    verifyError(testCase,@() selectCondition( ...
        emptyPlan,data.branch,0,[],1,1,[]), ...
        'Cascades:MissingExpansionStoppingCriterion')
    verifyTrue(testCase,selectCondition(emptyPlan,data.branch,0,[],1,1,1))
    verifyFalse(testCase,selectCondition(oneUpgrade,data.branch,0,[],1,1,1))
    verifyTrue(testCase,selectCondition(emptyPlan,data.branch,0,[1; 1],1,11,1))
    verifyTrue(testCase,selectCondition(emptyPlan,data.branch,0,[-1; -1],1,10,[]))
    verifyFalse(testCase,selectCondition(emptyPlan,data.branch,0,[-1; -1],1,11,[]))

    % Infinite values retain their existing directional meaning, while NaN
    % and malformed minimum settings receive explicit diagnostics.
    verifyFalse(testCase,selectCondition(emptyPlan,data.branch,0,[Inf; Inf],1,1,[]))
    verifyTrue(testCase,selectCondition(emptyPlan,data.branch,0,[-Inf; -Inf],1,1,[]))
    verifyError(testCase,@() selectCondition( ...
        emptyPlan,data.branch,0,[NaN; 1],1,1,[]), ...
        'Cascades:InvalidExpansionObjective')

    % An explicit mean-CVaR target status supersedes legacy disDiff without
    % changing the existing budget and minimum-upgrade conditions.
    verifyTrue(testCase,selectCondition( ...
        emptyPlan,data.branch,0,[NaN; 1],1,1,[],true))
    verifyFalse(testCase,selectCondition( ...
        emptyPlan,data.branch,0,[NaN; 1],1,1,[],false))
    verifyError(testCase,@() selectCondition( ...
        emptyPlan,data.branch,0,[1; 1],1,1,[],1), ...
        'Cascades:InvalidExpansionRiskStatus')

    % While the mean target is unmet, candidates are ranked by mean DNS,
    % then CVaR, then their stable position. A candidate is still selected
    % when all available one-step outcomes are worse than the current grid.
    currentRisk.valid = true;
    currentRisk.mean.reference = 5;
    currentRisk.mean.simulation = 10;
    currentRisk.meanTargetMet = false;
    currentRisk.cvar.reference = 50;
    currentRisk.cvar.simulation = 100;
    currentRisk.cvarTargetMet = false;
    currentRisk.targetMet = false;
    candidate1 = currentRisk;
    candidate1.mean.simulation = 12;
    candidate1.cvar.simulation = 50;
    candidate1.meanTargetMet = false;
    candidate1.cvarTargetMet = true;
    candidate1.targetMet = false;
    candidate2 = currentRisk;
    candidate2.mean.simulation = 11;
    candidate2.cvar.simulation = 130;
    candidate2.meanTargetMet = false;
    candidate2.cvarTargetMet = false;
    candidate2.targetMet = false;
    candidate3 = candidate2;
    candidate3.cvar.simulation = 120;
    [riskWinner,riskMode] = selectListEPRiskCandidate( ...
        currentRisk,{candidate1,candidate2,candidate3});
    verifyEqual(testCase,riskWinner,3)
    verifyEqual(testCase,riskMode,"mean primary")
    verifyEqual(testCase,selectListEPRiskCandidate(currentRisk,{candidate1}),1)
    verifyEqual(testCase,selectListEPRiskCandidate(currentRisk,{candidate3,candidate3}),1)

    % Once mean DNS meets its reference target, CVaR becomes the active
    % ranking quantity. The best available candidate is selected even when
    % every one-step CVaR result is temporarily worse than the current grid.
    tailCurrent = currentRisk;
    tailCurrent.mean.reference = 10;
    tailCurrent.mean.simulation = 9;
    tailCurrent.meanTargetMet = true;
    tailCurrent.cvar.reference = 100;
    tailCurrent.cvar.simulation = 110;
    tailCurrent.cvarTargetMet = false;
    tailCurrent.targetMet = false;
    tailCandidate1 = tailCurrent;
    tailCandidate1.mean.simulation = 8;
    tailCandidate1.meanTargetMet = true;
    tailCandidate1.cvar.simulation = 120;
    tailCandidate1.cvarTargetMet = false;
    tailCandidate1.targetMet = false;
    tailCandidate2 = tailCurrent;
    tailCandidate2.mean.simulation = 9.5;
    tailCandidate2.meanTargetMet = true;
    tailCandidate2.cvar.simulation = 115;
    tailCandidate2.cvarTargetMet = false;
    tailCandidate2.targetMet = false;
    [tailWinner,tailMode] = selectListEPRiskCandidate( ...
        tailCurrent,{tailCandidate1,tailCandidate2});
    verifyEqual(testCase,tailWinner,2)
    verifyEqual(testCase,tailMode,"CVaR recovery")

    unknownSettings = cp;
    unknownSettings.epRisk.cVarTolerance = 1;
    verifyError(testCase,@() epRiskSettings(unknownSettings), ...
        'Cascades:UnknownEPRiskSetting')
    verifiedDistanceSettings = epRiskSettings(struct());
    verifyEqual(testCase,verifiedDistanceSettings.policy,'distance')
    isolatedDistanceSettings = epRiskSettings(struct( ...
        'epRiskPolicy','distance','epRisk',17));
    verifyEqual(testCase,isolatedDistanceSettings.policy,'distance')

    % The shared EP assessment distinguishes the two policy components.
    % A lower mean cannot hide a worse tail, and a better tail cannot hide
    % a mean above the reference target.
    assessmentCp = cp;
    assessmentCp.dnsResType = 2;
    assessmentCp.Ref = struct('dnsNo',zeros(4,1),'dnsMw',20*ones(4,1), ...
        'nlf',zeros(4,1),'numC',4,'zeroDNSOmitted',false, ...
        'zeroNLFOmitted',false);
    assessmentSettings = epRiskSettings(assessmentCp);
    assessmentResults.dnsNo = zeros(4,1);
    assessmentResults.dnsMw = [0; 0; 0; 70];
    betterMeanWorseTail = evaluateEPRisk( ...
        assessmentCp,assessmentResults,assessmentSettings);
    verifyTrue(testCase,betterMeanWorseTail.meanTargetMet)
    verifyFalse(testCase,betterMeanWorseTail.cvarTargetMet)

    assessmentCp.Ref.dnsMw = [0; 0; 0; 100];
    assessmentResults.dnsMw = 30*ones(4,1);
    worseMeanBetterTail = evaluateEPRisk( ...
        assessmentCp,assessmentResults,assessmentSettings);
    verifyFalse(testCase,worseMeanBetterTail.meanTargetMet)
    verifyTrue(testCase,worseMeanBetterTail.cvarTargetMet)

    assessmentCp.Ref.dnsMw = 20*ones(4,1);
    assessmentResults.dnsMw = zeros(4,1);
    bothTargetsMet = evaluateEPRisk(assessmentCp,assessmentResults,assessmentSettings);
    verifyTrue(testCase,bothTargetsMet.targetMet)
    assessmentResults.dnsMw = 50*ones(4,1);
    bothTargetsMissed = evaluateEPRisk(assessmentCp,assessmentResults,assessmentSettings);
    verifyFalse(testCase,bothTargetsMissed.meanTargetMet)
    verifyFalse(testCase,bothTargetsMissed.cvarTargetMet)

    assessmentCp.dnsResType = 1;
    assessmentCp.Ref.dnsNo = [0; 0; 0.1; 0.1];
    assessmentResults.dnsNo = [0; 0; 0.05; 0.05];
    normalizedRisk = evaluateEPRisk( ...
        assessmentCp,assessmentResults,assessmentSettings);
    verifyTrue(testCase,normalizedRisk.targetMet)
    verifyEqual(testCase,normalizedRisk.units,'fraction of demand')

    % Exercise the optimization fitness through real Test_Fixture cascade
    % runs. The distance branch retains its original objective exactly;
    % mean-CVaR uses the bounded scalar for GA/Jaya and explicit
    % mean/CVaR feasibility for NSGA-II.
    optiCp = testCase.TestData.cp;
    if isfield(optiCp,'assignSR'),  optiCp = rmfield(optiCp,'assignSR');  end
    optiCp.selMethod = 1;
    optiCp.popsize = 2;
    optiCp.expType = 1;
    optiCp.contType = 1;
    optiCp.maxConnect = 1;
    optiCp.maxLines = 1;
    optiCp.penFactor1 = 10;
    optiCp.penFactor2 = 0;
    optiCp.budget = 0;
    optiCp.Ref = struct('dnsNo',cfsResults.dnsNo,'dnsMw',cfsResults.dnsMw, ...
        'Risk',cfsResults.Risk,'nlf',cfsResults.lineTripped,'numC',1, ...
        'zeroDNSOmitted',false,'zeroNLFOmitted',false);
    optiPop = zeros(2,size(data.branch,1));
    optiPop(2,candidateIdx) = 1;

    optiCp.SOA = 'GA';
    optiCp.epRiskPolicy = 'distance';
    [distanceObjective,distanceConstraint,distancePopulation] = ...
        runWithoutConsoleOutput(@() fitFunEP(data,optiPop,optiCp));
    distanceValues = cat(2,distancePopulation.disDiff)';
    verifyEqual(testCase,distanceObjective,-distanceValues(:,1))
    verifyEqual(testCase,distanceConstraint,zeros(2,1))

    optiCp.epRiskPolicy = 'mean-cvar';
    [meanCVaRObjective,meanCVaRConstraint,meanCVaRPopulation] = ...
        runWithoutConsoleOutput(@() fitFunEP(data,optiPop,optiCp));
    expectedObjective = zeros(2,1);
    for i = 1:2
        candidateRisk = meanCVaRPopulation(i).epRisk;
        if candidateRisk.targetMet
            meanScale = max(abs([candidateRisk.mean.reference candidateRisk.meanTarget 1]));
            expectedObjective(i) = candidateRisk.mean.simulation/ ...
                (meanScale+candidateRisk.mean.simulation);
        else
            violation = candidateRisk.normalizedViolation;
            expectedObjective(i) = 1+violation/(1+violation);
        end
    end
    verifyEqual(testCase,meanCVaRObjective,expectedObjective,'AbsTol',1e-12)
    verifyEqual(testCase,meanCVaRConstraint,zeros(2,1))

    [gaFitness,gaOrder] = sort(meanCVaRObjective+meanCVaRConstraint);
    gaOutput = runWithoutConsoleOutput(@() outEPgj(data,optiCp, ...
        optiPop(gaOrder,:),gaFitness,meanCVaRObjective(gaOrder), ...
        meanCVaRPopulation(gaOrder),struct()));
    verifyEqual(testCase,gaOutput.bestSolution,optiPop(gaOrder(1),:))
    verifyTrue(testCase,isfield(gaOutput,'epRisk'))
    verifyTrue(testCase,isfield(gaOutput,'dnsMetrics'))

    % A zero-line optimizer result still reports its objective and risk
    % status instead of returning through the list-EP empty-result path.
    zeroMeanOutput = runWithoutConsoleOutput(@() outEPgj(data,optiCp, ...
        optiPop(1,:),meanCVaRObjective(1),meanCVaRObjective(1), ...
        meanCVaRPopulation(1),struct()));
    verifyEmpty(testCase,zeroMeanOutput.showBran)
    zeroPrintCp = optiCp;
    zeroPrintCp.expMethod = 1;
    zeroPrintCp.dispRe = 1;
    zeroMeanPrint = evalc('PRINT(zeroMeanOutput,data,zeroPrintCp,1,1);');
    verifyTrue(testCase,contains(zeroMeanPrint,'No expansion plan was selected'))
    verifyTrue(testCase,contains(zeroMeanPrint,'best fitness function value'))
    verifyTrue(testCase,contains(zeroMeanPrint,'Mean DNS (MW)'))
    verifyFalse(testCase,contains(zeroMeanPrint,'best expansion plan is'))

    distanceOutputCp = zeroPrintCp;
    distanceOutputCp.epRiskPolicy = 'distance';
    zeroDistanceOutput = runWithoutConsoleOutput(@() outEPgj(data,distanceOutputCp, ...
        optiPop(1,:),distanceObjective(1),distanceObjective(1), ...
        distancePopulation(1),struct()));
    verifyEmpty(testCase,zeroDistanceOutput.showBran)
    zeroDistancePrint = evalc('PRINT(zeroDistanceOutput,data,distanceOutputCp,1,1);');
    verifyEqual(testCase,count(string(zeroDistancePrint),'The distribution difference is:'),1)
    verifyTrue(testCase,contains(zeroDistancePrint,'best fitness function value'))
    verifyFalse(testCase,contains(zeroDistancePrint,'best expansion plan is'))
    unknownDistanceOutput = zeroDistanceOutput;
    unknownDistanceOutput.disDiff = [];
    unknownDistancePrint = evalc('PRINT(unknownDistanceOutput,data,distanceOutputCp,1,1);');
    verifyTrue(testCase,contains(unknownDistancePrint,'risk-target status is unavailable'))
    verifyTrue(testCase,contains(unknownDistancePrint,'best fitness function value'))

    optiCp.SOA = 'NSGAII';
    [nsgaObjective,nsgaConstraint,nsgaPopulation] = ...
        runWithoutConsoleOutput(@() fitFunEP(data,optiPop,optiCp));
    nsgaMean = zeros(2,1);
    nsgaViolation = zeros(2,1);
    for i = 1:2
        nsgaMean(i) = nsgaPopulation(i).epRisk.mean.simulation;
        nsgaViolation(i) = nsgaPopulation(i).epRisk.normalizedViolation;
    end
    verifyEqual(testCase,nsgaObjective(:,1),nsgaMean,'AbsTol',1e-12)
    verifyEqual(testCase,nsgaConstraint, ...
        [nsgaViolation double(nsgaViolation>0)],'AbsTol',1e-12)
    [nsgaFitness,fronts] = ndSort(2,nsgaObjective,nsgaConstraint);
    nsgaFitness = crdDist(nsgaFitness,fronts);
    nsgaOutput = runWithoutConsoleOutput(@() outEPnsga(data,optiCp, ...
        optiPop,nsgaFitness,nsgaObjective,nsgaPopulation,struct()));
    verifyTrue(testCase,isfield(nsgaOutput,'epRisk'))
    verifyTrue(testCase,isfield(nsgaOutput,'dnsMetrics'))
    verifyTrue(testCase,isfield(nsgaOutput,'busUnderListND'))
    verifyTrue(testCase,isfield(nsgaOutput,'busOverListND'))
    verifyEqual(testCase,size(nsgaOutput.obj,2),2)
    nsgaPrintCp = optiCp;
    nsgaPrintCp.expMethod = 1;
    nsgaPrintCp.dispRe = 1;
    nsgaPrintOutput = evalc('PRINT(nsgaOutput,data,nsgaPrintCp,1,4);');
    verifyEqual(testCase,count(string(nsgaPrintOutput), ...
        "The distribution difference for the BCS is:"),1)
    verifyFalse(testCase,contains(nsgaPrintOutput, ...
        'The distribution difference for the BC is:'))
    verifyFalse(testCase,contains(nsgaPrintOutput,'Supporting branch profile'))
    nsgaPrintCp.dispRe = 2;
    nsgaDetailedOutput = capturePrint(nsgaOutput,data,nsgaPrintCp,1,4);
    verifyEqual(testCase,count(string(nsgaDetailedOutput),'Supporting branch profile'),1)
    verifyGreaterThan(testCase,strfind(nsgaDetailedOutput,'Supporting branch profile'), ...
        strfind(nsgaDetailedOutput,'Frequency of line overload occurrence importance list:'))
    verifyLessThan(testCase,strfind(nsgaDetailedOutput,'Supporting branch profile'), ...
        strfind(nsgaDetailedOutput,'The most important buses for system security are:'))

    invalidObjectiveCp = cp;
    invalidObjectiveCp.budget = 0;
    invalidObjectiveCp.noUpgs = [];
    invalidObjectiveCp.epRiskPolicy = 'distance';
    invalidObjectiveResults = cfsResults;
    invalidObjectiveResults.disDiff = [NaN; 1];
    verifyError(testCase,@() runEPlist( ...
        data,invalidObjectiveCp,invalidObjectiveResults,[],[]), ...
        'Cascades:InvalidExpansionObjective')

    emptyInvalidObjective = invalidObjectiveResults;
    emptyInvalidObjective.lineDNSList = zeros(0,2);
    emptyInvalidObjective.lineFreList = zeros(0,2);
    verifyError(testCase,@() runEPlist( ...
        data,invalidObjectiveCp,emptyInvalidObjective,[],[]), ...
        'Cascades:InvalidExpansionObjective')

    invalidEmptyBudgetCp = invalidObjectiveCp;
    invalidEmptyBudgetCp.budget = -1;
    validEmptyResults = emptyInvalidObjective;
    validEmptyResults.disDiff = [1; 1];
    verifyError(testCase,@() runEPlist( ...
        data,invalidEmptyBudgetCp,validEmptyResults,[],[]), ...
        'Cascades:InvalidExpansionBudget')

    invalidEmptyMinimumCp = invalidObjectiveCp;
    invalidEmptyMinimumCp.noUpgs = -1;
    verifyError(testCase,@() runEPlist( ...
        data,invalidEmptyMinimumCp,validEmptyResults,[],[]), ...
        'Cascades:InvalidMinimumUpgrades')

    missingCostData = data;
    missingCostData.branch = data.branch(:,1:13);
    positiveEmptyBudgetCp = invalidObjectiveCp;
    positiveEmptyBudgetCp.budget = 1;
    verifyError(testCase,@() runEPlist( ...
        missingCostData,positiveEmptyBudgetCp,validEmptyResults,[],[]), ...
        'Cascades:MissingExpansionCostData')

    unknownTargetCp = invalidObjectiveCp;
    unknownTargetCp.noUpgs = 0;
    unknownTargetResults = emptyInvalidObjective;
    unknownTargetResults.disDiff = [];
    unknownTarget = runWithoutConsoleOutput(@() ...
        runEPlist(data,unknownTargetCp,unknownTargetResults,[],[]));
    verifyEmpty(testCase,unknownTarget.epStatus.targetMet)
    verifyEqual(testCase,unknownTarget.epStatus.stopReason, ...
        "the minimum number of upgrades is reached")

    invalidMinimums = {-1,1.5,NaN,Inf,[1 2],'1',1+1i};
    for i = 1 : numel(invalidMinimums)
        verifyError(testCase,@() selectCondition( ...
            emptyPlan,data.branch,0,[1; 1],1,1,invalidMinimums{i}), ...
            'Cascades:InvalidMinimumUpgrades')
    end

    reportTestFinding(['With initially adequate risk, positive budgets below, ' ...
        'equal to, and just above the first line cost produced zero, one, and one upgrade; ' ...
        'minimum-upgrade and objective boundaries also returned the intended decisions.'])
end


% Verify exact branch identity through insertion and final topology sorting.
function testExpansionBranchLineage(testCase)

    announceCase

    branch = zeros(5,13);
    branch(:,1:2) = [30 40; 10 20; 50 60; 10 20; 20 30];
    branch(:,3) = [0.01; 0.02; 0.03; 0.04; 0.05];
    branch(:,11) = [1; 1; 1; 0; 1];
    branch(:,13) = (101:100:501)';
    branchProbability = (0.1:0.1:0.5)';

    % Row 4 is the second of two parallel circuits and has a distinct
    % electrical row and probability. It is selected by the DNS strategy.
    [systemS,systemF,systemSF,mapS,mapF,mapSF] = ...
        updateBranchList(branch,4,[1 5],2);
    systems = {systemS systemF systemSF};
    maps = {mapS mapF mapSF};
    selectedRows = {4 [1 5] 2};
    comparisonColumns = [1:10 12:13];

    for i = 1:numel(systems)
        system = systems{i};
        branchMap = maps{i};

        verifyTrue(testCase,issortedrows(system,[1 2]))
        verifyEqual(testCase,numel(unique(branchMap.oldToNew)), ...
            size(branch,1))
        verifyGreaterThanOrEqual(testCase,min(branchMap.oldToNew),1)
        verifyLessThanOrEqual(testCase,max(branchMap.oldToNew), ...
            size(system,1))

        % Every original circuit must remain exactly identifiable after the
        % sort, including the offline parallel circuit.
        verifyEqual(testCase,system(branchMap.oldToNew,:),branch)

        % Every final row retains its exact source circuit. The online status
        % is excluded because added copies are intentionally switched on.
        verifyEqual(testCase,system(:,comparisonColumns), ...
            branch(branchMap.newToOld,comparisonColumns))
        expectedProbability = 0.1*((system(:,13)-1)/100);
        verifyEqual(testCase,branchProbability(branchMap.newToOld), ...
            expectedProbability,'AbsTol',1e-12)

        for selectedRow = selectedRows{i}
            verifyEqual(testCase, ...
                sum(branchMap.newToOld == selectedRow),2)
        end
    end

    verifyEqual(testCase,sum(mapS.newToOld == 4),2)
    verifyEqual(testCase,sum(mapS.newToOld == 2),1)
    verifyEqual(testCase, ...
        branchProbability(mapS.newToOld(mapS.newToOld == 4)), ...
        repmat(branchProbability(4),2,1))

    % Compose two lineage maps exactly as consecutive runEPlist iterations
    % do. The original row must still resolve to the same physical circuit.
    currentRow3 = mapS.oldToNew(3);
    [secondSystem,~,~,secondMap,~,~] = ...
        updateBranchList(systemS,currentRow3,[],[]);
    finalRow3 = secondMap.oldToNew(currentRow3);
    verifyEqual(testCase,secondSystem(finalRow3,:),branch(3,:))

    firstProbability = branchProbability(mapS.newToOld);
    secondProbability = firstProbability(secondMap.newToOld);
    verifyEqual(testCase,secondProbability(finalRow3),branchProbability(3))

    reportTestFinding(['Unsorted, parallel, multi-strategy, and consecutive ' ...
        'expansions preserved branch and probability lineage.'])
end


% Verify exact adjusted limits for parallel, offline, and DC branches.
function testAdjustedRatingLineage(testCase)

    announceCase

    RATE_A = MPTool.brch.RATE_A;
    RATE_C = MPTool.brch.RATE_C;
    BR_STATUS = MPTool.brch.BR_STATUS;
    TYPE = MPTool.brch.TYPE;
    dcLimitColumns = MPTool.brch.PMIN:MPTool.brch.QMAXT;

    branch = zeros(5,40);
    branch(:,1:2) = [10 20; 10 20; 30 40; 50 60; 70 80];
    branch(:,RATE_A:RATE_C) = [100 100 100; 200 200 200; ...
        300 300 300; 150 150 150; 400 400 400];
    branch(:,BR_STATUS) = [1; 1; 1; 0; 1];
    branch(5,TYPE) = 1;
    branch(5,dcLimitColumns) = [-10 10 -5 5 -4 4];

    adjusted = branch;
    adjusted(:,RATE_A:RATE_C) = ...
        1.3*adjusted(:,RATE_A:RATE_C);
    adjusted(5,dcLimitColumns) = ...
        1.4*adjusted(5,dcLimitColumns);

    % Rows 1 and 2 differ only in ratings. Selecting row 2 must copy its
    % 260-MVA adjusted limits, never row 1's 130-MVA limits.
    [expanded,~,~,branchMap,~,~] = ...
        updateBranchList(branch,[2 4 5],[],[]);
    mapped = remapAdjustedRating( ...
        branch,adjusted,expanded,branchMap);
    expected = adjusted(branchMap.newToOld,:);
    expected(:,BR_STATUS) = expanded(:,BR_STATUS);
    verifyEqual(testCase,mapped,expected)
    verifyEqual(testCase, ...
        mapped(branchMap.newToOld == 2,RATE_A),[260;260])
    verifyEqual(testCase, ...
        mapped(branchMap.newToOld == 1,RATE_A),130)

    % The original offline row stays offline while its added copy is online;
    % both retain the exact source limits.
    sourceFourRows = find(branchMap.newToOld == 4);
    verifyEqual(testCase, ...
        expanded(branchMap.oldToNew(4),BR_STATUS),0)
    addedFourRow = setdiff(sourceFourRows,branchMap.oldToNew(4));
    verifyEqual(testCase,expanded(addedFourRow,BR_STATUS),1)
    verifyEqual(testCase,mapped(sourceFourRows,RATE_A),[195;195])

    % Complete adjusted DC flow limits follow the exact selected source.
    verifyEqual(testCase, ...
        mapped(branchMap.newToOld == 5,dcLimitColumns), ...
        repmat(adjusted(5,dcLimitColumns),2,1))

    % A second expansion composes the maps and creates a third exact
    % descendant of the selected rating-only parallel circuit.
    sourceTwoRows = find(branchMap.newToOld == 2);
    addedTwoRow = setdiff(sourceTwoRows,branchMap.oldToNew(2));
    [expandedTwice,~,~,secondMap,~,~] = ...
        updateBranchList(expanded,addedTwoRow,[],[]);
    mappedTwice = remapAdjustedRating( ...
        expanded,mapped,expandedTwice,secondMap);
    ancestry = branchMap.newToOld(secondMap.newToOld);
    verifyEqual(testCase,sum(ancestry == 2),3)
    verifyEqual(testCase, ...
        mappedTwice(ancestry == 2,RATE_A),repmat(260,3,1))

    verifyError(testCase,@() remapAdjustedRating( ...
        branch,adjusted(1:end-1,:),expanded,branchMap), ...
        'Cascades:InvalidAdjustedRatingShape')
    malformedMap = branchMap;
    malformedMap.oldToNew(1) = malformedMap.oldToNew(2);
    verifyError(testCase,@() remapAdjustedRating( ...
        branch,adjusted,expanded,malformedMap), ...
        'Cascades:InvalidExpansionBranchMap')
    wrongTarget = expanded;
    wrongTarget(1,3) = wrongTarget(1,3)+1;
    verifyError(testCase,@() remapAdjustedRating( ...
        branch,adjusted,wrongTarget,branchMap), ...
        'Cascades:ExpansionBranchMapMismatch')
    misalignedAdjusted = adjusted;
    misalignedAdjusted(3,3) = 1;
    verifyError(testCase,@() remapAdjustedRating( ...
        branch,misalignedAdjusted,expanded,branchMap), ...
        'Cascades:MisalignedAdjustedRating')

    reportTestFinding(['Rating-only parallel circuits, offline sources, ' ...
        'DC limits, and consecutive expansions retained exact adjusted ' ...
        'branch-limit lineage.'])
end


% Verify interconnector filtering after an actual AC expansion changes branch indices.
function testEPlistPostExpansionInterconnectorFiltering(testCase)

    announceCase

    F_BUS = 1;
    T_BUS = 2;

    data = testCase.TestData.data;
    cp = testCase.TestData.cp;
    cfsResults = testCase.TestData.acResult;
    verifyFalse(testCase,issortedrows(data.branch,[F_BUS T_BUS]))

    % The frozen AC fixture uses branch 93 as its initiating contingency.
    % Upgrading an earlier branch inserts and sorts a parallel circuit, so
    % the post-expansion CFS reports an importance index against the changed
    % topology. This exercises the same current indexing used by runEPlist.
    initiatingBranchIdx = 93;
    candidateIdx = 1;
    verifyLessThan(testCase,candidateIdx,initiatingBranchIdx)

    % Supply row-aligned branch metadata with every original branch marked
    % internal. The post-expansion scenario below changes only the metadata
    % for the endpoint pair returned by the real AC CFS.
    FromNodeNum = data.branch(:,F_BUS);
    ToNodeNum = data.branch(:,T_BUS);
    Ind_CrossBorder = false(size(data.branch,1),1);
    data.branchInfoTable = table( ...
        FromNodeNum,ToNodeNum,Ind_CrossBorder);

    cp.budget = 0;
    cp.noUpgs = 1;
    cp.strategy = 1;
    cp.numNB = 1;
    cp.contType = 1;
    cp.candinterRem = 1;
    cp.bfpList = (1:size(data.branch,1))' * 1e-5;
    cp.Ref = struct( ...
        'dnsNo',cfsResults.dnsNo, ...
        'dnsMw',cfsResults.dnsMw, ...
        'Risk',cfsResults.Risk, ...
        'nlf',cfsResults.lineTripped, ...
        'numC',1);

    % A positive initial distribution difference plus noUpgs = 1 forces
    % one expansion. First verify that filtering skips a higher-ranked
    % cross-border candidate. It also reduces the two requested upgrades to
    % one actual candidate and makes the DNS and frequency alternatives tie.
    cfsResults.disDiff = [1 1];
    branchPairs = sort(data.branch(:,[F_BUS T_BUS]),2);
    candidatePair = branchPairs(candidateIdx,:);
    candidatePairRows = ismember(branchPairs,candidatePair,'rows');
    branchRows = (1:size(data.branch,1))';
    crossBorderCandidateIdx = find( ...
        ~candidatePairRows & branchRows < initiatingBranchIdx,1,'first');
    crossBorderPair = branchPairs(crossBorderCandidateIdx,:);
    crossBorderRows = ismember(branchPairs,crossBorderPair,'rows');

    mixedCandidateData = data;
    mixedCandidateData.branchInfoTable.Ind_CrossBorder( ...
        crossBorderRows) = true;
    strategyCp = cp;
    strategyCp.strategy = 0;
    strategyCp.numNB = 2;
    mixedCandidateResults = cfsResults;
    mixedCandidateResults.lineDNSList = [ ...
        crossBorderCandidateIdx 20; candidateIdx 10];
    mixedCandidateResults.lineFreList = [ ...
        crossBorderCandidateIdx 20; candidateIdx 10];
    filteredCandidateResults = runWithoutConsoleOutput(@() ...
        runEPlist( ...
        mixedCandidateData,strategyCp,mixedCandidateResults,[],[]));
    verifySize(testCase,filteredCandidateResults.showBran, ...
        [1 size(data.branch,2)])
    verifyEqual(testCase,filteredCandidateResults.showBran, ...
        data.branch(candidateIdx,:))

    % Use the original internal candidate for the remaining post-expansion
    % checks, while the real AC CFS still applies contingency 93.
    cfsResults.lineDNSList = [candidateIdx 10];
    cfsResults.lineFreList = [candidateIdx 10];

    internalResults = runWithoutConsoleOutput(@() ...
        runEPlist(data,cp,cfsResults,[],[]));
    verifySize(testCase,internalResults.showBran, ...
        [1 size(data.branch,2)])
    expandedInitiatingIdx = ...
        internalResults.contBranchList{1}{1};
    verifyNotEqual(testCase,expandedInitiatingIdx,initiatingBranchIdx)
    verifyEqual(testCase, ...
        internalResults.branch(expandedInitiatingIdx,:), ...
        data.branch(initiatingBranchIdx,:))
    [expectedBranch,~,~,expectedMap,~,~] = ...
        updateBranchList(data.branch,candidateIdx,[],[]);
    verifyEqual(testCase,internalResults.branch,expectedBranch)
    verifyEqual(testCase,internalResults.bfpList, ...
        cp.bfpList(expectedMap.newToOld,:))
    verifySize(testCase,internalResults.bfpList, ...
        [size(internalResults.branch,1) size(cp.bfpList,2)])
    verifyEqual(testCase, ...
        internalResults.bfpList(expandedInitiatingIdx), ...
        cp.bfpList(initiatingBranchIdx))
    verifyEqual(testCase,numel(internalResults.dnsMw),1)
    verifyGreaterThan(testCase,internalResults.dnsMw(1),0)
    verifyEqual(testCase,internalResults.Risk.totalRisk, ...
        internalResults.dnsMw(1)*cp.bfpList(initiatingBranchIdx), ...
        'AbsTol',1e-10)
    verifyEqual(testCase,internalResults.lineDNSList(:,1), ...
        expandedInitiatingIdx)
    expandedLineEnds = internalResults.branch( ...
        expandedInitiatingIdx,[F_BUS T_BUS]);
    verifySize(testCase,internalResults.lineFreList,[0 2])
    originalCandidateCount = sum(ismember( ...
        sort(data.branch(:,[F_BUS T_BUS]),2),candidatePair,'rows'));
    expandedCandidateCount = sum(ismember( ...
        sort(internalResults.branch(:,[F_BUS T_BUS]),2), ...
        candidatePair,'rows'));
    verifyEqual(testCase,expandedCandidateCount, ...
        originalCandidateCount + 1)

    % Reclassify the endpoint pair reported by the post-expansion CFS.
    % Metadata do not enter the AC power-flow equations, but the current
    % post-expansion branch must inherit this cross-border classification.
    crossBorderData = data;
    metadataPairs = sort([FromNodeNum ToNodeNum],2);
    targetPair = sort(expandedLineEnds,2);
    targetMetadataRows = ismember(metadataPairs,targetPair,'rows');
    verifyTrue(testCase,any(targetMetadataRows))
    verifyFalse(testCase,targetMetadataRows(candidateIdx))
    crossBorderData.branchInfoTable.Ind_CrossBorder( ...
        targetMetadataRows) = true;

    filteredResults = runWithoutConsoleOutput(@() ...
        runEPlist(crossBorderData,cp,cfsResults,[],[]));
    verifySize(testCase,filteredResults.showBran, ...
        [1 size(data.branch,2)])
    verifySize(testCase,filteredResults.lineDNSList,[0 2])
    verifySize(testCase,filteredResults.lineFreList,[0 2])
    verifyEqual(testCase,filteredResults.bfpList, ...
        internalResults.bfpList)

    % Turning the option off leaves the expanded result unfiltered.
    cp.candinterRem = 0;
    disabledResults = runWithoutConsoleOutput(@() ...
        runEPlist(crossBorderData,cp,cfsResults,[],[]));
    disabledInitiatingIdx = disabledResults.contBranchList{1}{1};
    verifyEqual(testCase, ...
        disabledResults.branch(disabledInitiatingIdx,:), ...
        data.branch(initiatingBranchIdx,:))
    verifyEqual(testCase,disabledResults.lineDNSList(:,1), ...
        disabledInitiatingIdx)
    verifySize(testCase,disabledResults.lineFreList,[0 2])
    verifyEqual(testCase,disabledResults.bfpList, ...
        internalResults.bfpList)

    reportTestFinding(['The real AC expansion skipped a higher-ranked ' ...
        'cross-border candidate, retained internal candidates, removed a ' ...
        'reclassified expanded endpoint pair, and preserved contingency ' ...
        'and probability identity through the final topology sort.'])
end


%% Sample configuration
% Verify the standalone sample configuration and its interface guard.
function testSampleConfiguration(testCase)
% Also verify that runType = 2 gives a clear error when used through the
% interface, because sample runs are currently supported only in standalone
% mode.

    announceCase

    sample = configSampleRun();
    verifyTrue(testCase, isfield(sample, 'contBranchList'))
    verifyTrue(testCase, isfield(sample, 'contGenList'))
    verifyTrue(testCase, isfield(sample, 'contGenListDer'))
    verifyTrue(testCase, isfield(sample, 'simHours'))
    verifyEqual(testCase, size(sample.contGenListDer{1}, 1), 2)

    % The cached reference simulation was created using standalone
    % runType = 2. Shared setup then pins the frozen fixture's hour and
    % contingency lists independently of configSampleRun.
    verifyTrue(testCase, isfield(testCase.TestData.cp, 'assignSR'))
    verifyEqual(testCase, testCase.TestData.cp.dispRe, 0)
    verifyEqual(testCase,testCase.TestData.cp.epRiskPolicy,'mean-cvar')
    verifyEqual(testCase,testCase.TestData.cp.cvarLevel,0.99)
    verifyFalse(testCase,isfield(testCase.TestData.cp,'listEP'))
    verifyFalse(testCase,isfield(testCase.TestData.cp,'distM'))

    % Three constructor inputs select the interfaced path. runType = 2 is
    % intentionally unsupported there and must fail with a clear identifier.
    workspace = struct('scenId', 1, 'scenYear', 2026);
    verifyError(testCase, @() CascadesModule(workspace, [], 2), ...
        'Cascades:UnsupportedInterfacedSampleRun')

    reportTestFinding(['The standalone sample configuration is complete, ' ...
        'and unsupported interfaced sample runs return the intended error.'])
end


% A non-coupled first call can perform EP and must export its investments.
function testCentIvInvestmentExport(testCase)
    announceCase
    outputRoot = tempname;
    mkdir(outputRoot)
    addTeardown(testCase,@() rmdir(outputRoot,'s'))
    workspace = struct('scenId',1,'scenYear',2026,'rootDir',outputRoot);
    % Configuration discovery reads relative to the checkout; exports still
    % go to outputRoot. Restore the temporary working directory immediately.
    workingFolder = pwd;
    restoreFolder = onCleanup(@() cd(workingFolder));
    cd(testCase.TestData.repositoryRoot)
    cascades = CascadesModule(workspace,[],1,1);
    clear restoreFolder
    cascades.cp.dispRe = 0;
    cascades.intfa.newBranches = [];
    plan = emptyExpansionPlanTable;
    plan(1,:) = {101,10,20,"Line_10_20",1,1,"Cascades"};
    cascades.intfa.expPlanTable = plan;
    cascades.intfa.priorityList = plan(:,1:5);
    % Coupled baseline, subsequent coupled call, and a non-coupled first call.
    modes = [1 1; 1 2; 0 1];
    for k = 1:size(modes,1)
        cascades.cp.centCasIter = modes(k,1);
        cascades.cp.iter = modes(k,2);
        output = runWithoutConsoleOutput(@() cascades.sendToCentIv);
        planFile = fullfile(output.CascadesResultsFolder,'expPlanTable.csv');
        priorityFile = fullfile(output.CascadesResultsFolder,'priorityList.csv');
        if k == 1
            fileInfo = dir(planFile);
            verifyEqual(testCase,fileInfo.bytes,0)
            verifyEqual(testCase,height(readtable(priorityFile)),1)
        else
            exported = readtable(planFile,'TextType','string');
            verifyEqual(testCase,exported,plan)
            fileInfo = dir(priorityFile);
            verifyEqual(testCase,fileInfo.bytes,0)
        end
    end
    % Quiet first-call reporting must not create figure 0, and displayed
    % CFS curves must use the same five-slot numbering as runCFS.
    originalVisibility = get(groot,'DefaultFigureVisible');
    existingFigures = findall(groot,'Type','figure');
    existingNumbers = arrayfun(@(h) h.Number,existingFigures);
    cleanup = onCleanup(@() restorePrintFigures(existingNumbers,originalVisibility));
    set(groot,'DefaultFigureVisible','off')
    cascades.cp = testCase.TestData.cp;
    cascades.cp.Ref = struct('dnsNo',[],'dnsMw',[],'nlf',[]);
    cascades.cp.dispRe = 0;
    cascades.cp.iter = 1;
    cascades.cp.centCasIter = 0;
    cascades.data = testCase.TestData.data;
    cascades.res.expPlan = cascades.data.branch(93,:);
    cascades.res.meResults.showBran = cascades.res.expPlan;
    cascades.res.cfsResults = testCase.TestData.acResult;
    interData = struct('eMark',[],'CentIv',[]);
    runWithoutConsoleOutput(@() printEP(cascades,1,interData));
    verifyEqual(testCase,findall(groot,'Type','figure'),existingFigures)
    cascades.cp.dispRe = 1;
    iteration = ceil(max([existingNumbers(:); 0])/5)+1;
    runWithoutConsoleOutput(@() printEP(cascades,iteration,interData));
    figures = findall(groot,'Type','figure');
    numbers = arrayfun(@(h) h.Number,figures);
    verifyEqual(testCase,sort(setdiff(numbers(:),existingNumbers(:))), ...
        [5*iteration-4; 5*iteration-3])
    clear cleanup
    reportTestFinding('Interface exports respect coupling mode; quiet reporting creates no figures and visible curves use the correct iteration slots.')
end


% UFLS must act on the selected physical zone regardless of row ordering.
function testUFLSZoneSelectionAndStorage(testCase)
    announceCase
    PD = 3; QD = 4; ZONE = 11; PG = 2; QG = 3; DIS = 26;
    mpc.bus = zeros(4,13);
    mpc.bus(:,1) = [10; 20; 30; 40];
    mpc.bus(:,PD) = [40; 60; 100; 0];
    mpc.bus(:,QD) = [8; 12; 20; 0];
    mpc.bus(:,ZONE) = [1; 1; 2; 2];
    mpc.gen = zeros(3,35);
    mpc.gen(:,1) = [10; 30; 40];
    mpc.gen(:,PG) = [180; -20; 0];
    mpc.gen(:,QG) = [18; -2; 0];
    mpc.gen(:,DIS) = [1; 1; 0];
    mpc.UFLStable = [1 1.5 0.9; 1.5 2 0.8; 2 2.5 0.7];

    % A 40 MW deficit / 30 MW/Hz triggers the 10% shedding step.
    % Only zone 2's load and pumping unit may change.
    for ac = [false true]
        if ac
            [result,blackout] = performUFLS(mpc,2,30,1,0,PG,QG,PD,DIS,ZONE, ...
                mpc.bus(:,PD),mpc.bus(:,QD),QD,14,16,1);
        else
            [result,blackout] = performUFLS(mpc,2,30,1,0,PG,QG,PD,DIS,ZONE);
        end
        verifyEqual(testCase,result.bus(:,PD),[40; 60; 90; 0],'AbsTol',1e-12)
        verifyEqual(testCase,result.gen(:,PG),[180; 0; 0])
        verifyEqual(testCase,result.gen(:,QG),[18; 0; 0])
        verifyEqual(testCase,blackout,0)
        verifyEqual(testCase,result.genDI,result.gen(1:2,:))
        verifyEqual(testCase,result.genND,result.gen(3,:))
        if ac
            verifyEqual(testCase,result.bus(:,QD),[8; 12; 18; 0],'AbsTol',1e-12)
        end
    end

    % At a 0.5 Hz deficit, release pumping demand before shedding load.
    % The generating unit is first: storage detection must inspect all rows.
    mpc.gen(:,PG) = [200; -20; -30];
    result = performUFLS(mpc,0,100,1,0,PG,QG,PD,DIS,ZONE);
    verifyEqual(testCase,result.gen(:,PG),[200; 0; 0])
    verifyEqual(testCase,result.bus(:,PD),mpc.bus(:,PD))
    verifyEqual(testCase,sum(result.gen(:,PG)),sum(result.bus(:,PD)))

    % Storage outside the selected zone must remain untouched.
    mpc.gen(:,PG) = [-10; 210; -30];
    result = performUFLS(mpc,2,100,1,0,PG,QG,PD,DIS,ZONE);
    verifyEqual(testCase,result.gen(:,PG),[-10; 210; 0])
    verifyEqual(testCase,result.bus(:,PD),mpc.bus(:,PD))
    reportTestFinding('UFLS targets the selected zone in AC/DC and releases pumping demand across all generator rows.')
end


function testACSmallNetworkIslanding(testCase)
    announceCase
    verifySmallNetworkIslanding(testCase,@cfsAC)
end


function testDCSmallNetworkIslanding(testCase)
    announceCase
    verifySmallNetworkIslanding(testCase,@cfsDC)
end


%% Local helpers
% Independent bounds: no outage serves all demand; severing every branch
% in case9 isolates every load bus from generation and loses all 315 MW.
function verifySmallNetworkIslanding(testCase,cfs)
    data = MPTool.ensureBranchColumns(loadcase('case9'));
    options = mpoption('VERBOSE',0,'OUT_ALL',0);
    if isequal(cfs,@cfsAC)
        data = MPTool.runPF(data,options);
    else
        data = MPTool.runDcPF(data,options);
    end
    assertTrue(testCase,logical(data.success))
    data.gen(:,35) = 0;
    data.gen(:,26) = 1;
    data.gen(:,27:28) = 50;
    data.hourlyDemandBus = data.bus(:,3);
    data.hourlyDemandBusQ = data.bus(:,4);
    data.powerOutputDI = data.gen(:,2);
    data.powerOutputND = [];
    data.reserves = [];
    data.disMethod = 'AC';
    data.adjustedRating = data.branch;
    cp = testCase.TestData.cp;
    cp.simHours = 1;
    cp.rateType = 6;
    cp.fcMethod = 1;
    cp.hidFail = 0;
    cp.branTripType = 0;
    branches = {[],(1:size(data.branch,1))'};
    output = runWithoutConsoleOutput(@() cfs(data,cp,branches,{[],[]},cell(2,2),1));
    verifySize(testCase,output.dnsMwBus,[9 2])
    verifyEqual(testCase,output.dnsMwBus,[zeros(9,1) data.bus(:,3)],'AbsTol',1e-9)
    verifyEqual(testCase,sum(output.dnsMwBus,1),[0 315],'AbsTol',1e-9)
    verifyEqual(testCase,output.numLineTripped,[zeros(9,1) ones(9,1)])
    verifyEqual(testCase,output.stageTotal.outage{2}{1},branches{2})
    if isfield(output,'underVoltage')
        verifySize(testCase,output.underVoltage,[9 1])
        verifySize(testCase,output.overVoltage,[9 1])
    end
    reportTestFinding([func2str(cfs) ' preserves bus dimensions and loses exactly the isolated load in case9.'])
end


% Create a small interface fixture with nonconsecutive bus identifiers,
% internal lines, and cross-border lines.
function [data,cp,cfsResults] = makePriorityFixture

    busNumbers = [10; 20; 30; 40; 50];
    zones = ones(size(busNumbers));
    branchEnds = [10 20; 20 30; 30 40; 40 50; 10 50];

    data.bus = zeros(numel(busNumbers),13);
    data.bus(:,1) = busNumbers;
    data.bus(:,11) = zones;
    data.branch = zeros(size(branchEnds,1),13);
    data.branch(:,1:2) = branchEnds;

    LineNum = (101:105)';
    LineID = ["Line_10_20"; "Line_20_30"; "Line_30_40"; ...
        "Line_40_50"; "Line_10_50"];
    FromNodeNum = branchEnds(:,1);
    ToNodeNum = branchEnds(:,2);
    Ind_CrossBorder = logical([0; 1; 0; 1; 0]);
    data.branchInfoTable = table(LineNum,LineID,FromNodeNum, ...
        ToNodeNum,Ind_CrossBorder);

    cp.candinterRem = 0;
    cp.candListType = 3;
    cp.candListSize = 40;

    cfsResults.disDiff = [1 1];
    cfsResults.lineDNSList = [1 10; 2 8; 3 6; 4 4; 5 2];
    cfsResults.lineFreList = [5 9; 4 7; 3 5; 2 3; 1 1];
end


% Create zero-valued reserve schedules in the documented field format.
function reserves = makeReserveFields(nGen, nHours, includePrimary)

    reserves.Rtwo_pos = zeros(nGen, nHours);
    reserves.Rtwo_neg = zeros(nGen, nHours);
    reserves.Rthr_pos = zeros(nGen, nHours);
    reserves.Rthr_neg = zeros(nGen, nHours);
    if includePrimary
        reserves.Rone_pos = zeros(nGen, nHours);
        reserves.Rone_neg = zeros(nGen, nHours);
    end
end


% Build a small MATPOWER case with one explicitly controlled transformer.
function mpc = makeExplicitOLTCCase(mode, maxSteps, maxPfCalls)
% The artificial setpoint and sensitivity are deliberately simple. Their
% purpose is to test controller mechanics, not to represent verified case9
% transformer settings.

    mpc = MPTool.ensureBranchColumns(loadcase('case9'));
    i = 1;
    b = MPTool.brch;
    mpc.branch(i, b.TAP) = 1;
    mpc.branch(i, b.OLTC_ENABLED) = 1;
    mpc.branch(i, b.OLTC_REG_BUS) = mpc.branch(i, b.T_BUS);
    mpc.branch(i, b.OLTC_V_SET) = 1.2;
    mpc.branch(i, b.OLTC_DEADBAND) = 1e-4;
    mpc.branch(i, b.OLTC_TAP_STEP) = 0.01;
    mpc.branch(i, b.OLTC_TAP_MIN) = 0.9;
    mpc.branch(i, b.OLTC_TAP_MAX) = 1.1;
    mpc.branch(i, b.OLTC_DVDTAP) = 1;

    mpc.oltc.enable = 1;
    mpc.oltc.mode = mode;
    mpc.oltc.maxSteps = maxSteps;
    mpc.oltc.maxSettleSteps = maxSteps;
    mpc.oltc.maxPfCalls = maxPfCalls;
    mpc.oltc.diagnostics = 'detailed';
    mpc.oltc.blockLowHvRaise = 0;
end


% Check errors that do not provide a structured identifier.
function verifyErrorContains(testCase, functionHandle, expectedText)

    try
        functionHandle();
    catch caughtError
        verifyTrue(testCase, contains(caughtError.message, expectedText), ...
            sprintf('Expected error text containing "%s", but received "%s".', ...
            expectedText, caughtError.message))
        return
    end

    verifyFail(testCase, ...
        sprintf('Expected an error containing "%s", but no error occurred.', ...
        expectedText))
end


% Execute model code while suppressing its routine command-window output.
function varargout = runWithoutConsoleOutput(functionHandle) %#ok<INUSD>
% Cascades deliberately prints explanatory notes during normal simulations.
% Those notes are useful to users but obscure the progress of this test
% suite. evalc captures only the command-window text; returned values and
% errors continue through the test normally.

    if nargout == 0
        evalc('functionHandle();');
    else
        [~, varargout{1:nargout}] = evalc('functionHandle();');
    end
end


% Capture PRINT output without leaving figures or changing figure visibility.
function output = capturePrint(res,data,cp,selMethod,iter) %#ok<INUSD>

    originalVisibility = get(groot,'DefaultFigureVisible');
    existingFigures = findall(groot,'Type','figure');
    existingNumbers = arrayfun(@(h) h.Number,existingFigures);
    cleanup = onCleanup(@() restorePrintFigures(existingNumbers,originalVisibility));
    set(groot,'DefaultFigureVisible','off')
    output = evalc('PRINT(res,data,cp,selMethod,iter);');
    clear cleanup
end


function restorePrintFigures(existingNumbers,originalVisibility)

    figures = findall(groot,'Type','figure');
    if ~isempty(figures)
        figureNumbers = arrayfun(@(h) h.Number,figures);
        delete(figures(~ismember(figureNumbers,existingNumbers)))
    end
    set(groot,'DefaultFigureVisible',originalVisibility)
end


% Print the name of the test function that is about to run.
function announceCase

    callStack = dbstack;
    callerName = callStack(2).name;
    testName = regexp(callerName, '[^>]+$', 'match', 'once');
    fprintf('Running %s\n', testName)
end


% Print a test finding followed by a blank separator line.
function reportTestFinding(formatText, varargin)

    fprintf('  Finding: %s\n\n', sprintf(formatText, varargin{:}))
end


% Remove relative report outputs after leaving their temporary directory.
function removeWorkingFolder(folder,originalFolder)
    cd(originalFolder)
    rmdir(folder,'s')
end


% Restore the folder, path, random state, and warnings changed by the suite.
function restoreEnvironment(originalFolder, originalPath, originalRng, originalWarning)

    cd(originalFolder)
    path(originalPath)
    rng(originalRng)
    warning(originalWarning)
end
