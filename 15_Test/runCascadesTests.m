% RUNCASCADESTESTS Run the automated Cascades verification suite.
%
% This is the only test entry point. The test cases and their helper
% functions are kept below as local functions so users do not have to
% choose between multiple runner scripts.
%
% The suite uses the frozen Test_Fixture for complete Cascades workflows
% and MATPOWER's bundled case9 for small input-processing and OLTC tests.
% It does not call runCascades.m,
% change configuration files, save simulation results, start a parallel
% pool, or require non-public data. A failed or incomplete test raises
% Cascades:TestsFailed, which gives MATLAB a nonzero process exit status.

executeSuite


% Discover and run all local test functions, then report the overall result.
function executeSuite

    suite = functiontests(localfunctions);
    expectedTestCount = 15;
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
    cascades.cp.reservIn = 0;
    cascades.cp.hidFail = 0;
    cascades.cp.branTripType = 0;
    cascades.cp.saveRef.HC = 0;
    cascades.cp.saveRef.DL = 0;
    cascades.cp.oltc.enable = 0;
    cascades.cp.oltc.diagnostics = 'summary';

    % Cascades.run() exercises the public class entry point but, unlike
    % runCascades.m, does not clear the workspace or save a result file.
    runWithoutConsoleOutput(@() cascades.run());

    testCase.TestData.cascades = cascades;
    testCase.TestData.data = cascades.data;
    testCase.TestData.cp = cascades.cp;
    testCase.TestData.acResult = cascades.res.cfsResults;

    fprintf('Shared test data are ready.\n\n')
end


%% Core AC and DC workflows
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
    verifyTrue(testCase, all(isfinite(result.dnsMw)))
    verifySize(testCase, result.reserveResults.reserveRiskTot, [6 1])

    % Test_Fixture retains IEEE118_RRE source hour 347 for 108 dispatchable
    % and 54 non-dispatchable units. These checks verify that the dedicated
    % one-hour fixture is loaded through the public input path.
    verifySize(testCase, data.hourlyDemandBus, [118 1])
    verifySize(testCase, data.powerOutputDI, [108 1])
    verifySize(testCase, data.powerOutputND, [54 1])
    verifyEqual(testCase, size(data.genDI, 1), 108)
    verifyEqual(testCase, size(data.genND, 1), 54)

    reportTestFinding(['AC reference reproduced: DNS = %.3f MW, normalized ' ...
        'DNS = %.6f, and %d line was tripped.'], result.dnsMw(1), ...
        result.dnsNo(1), result.lineTripped(1))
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
    verifySize(testCase, reserve.reserveRiskTot, [6 1])
    verifySize(testCase, reserve.reserveUsedGenTot, [108 7])
    verifyTrue(testCase, all(isfinite(reserve.reserveUsedAll(:))))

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

    reportTestFinding(['The shared voltage-limit preparation replaced only ' ...
        'missing zero values and reported malformed nonzero limits without ' ...
        'changing them.'])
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

    reportTestFinding(['Two non-dispatchable profiles were expanded to ' ...
        '10 MW per unit for all three hours in both supported input paths.'])
end


% Ensure dispatchable-profile rows are checked against generator rows.
function testDispatchableProfileRowValidation(testCase)
% After extension, case9 has a 3-by-35 generator matrix. A deliberately
% invalid 35-row profile could pass the former size(data.gen) vector check,
% so that exact shape is used as the regression input.

    announceCase

    defineConstants
    cp.fPath = tempname;
    raw = loadcase('case9');
    raw.hourlyDemandBus = repmat(raw.bus(:, PD), 1, 3);

    validRaw = raw;
    validRaw.powerOutputDI = repmat(raw.gen(:, PG), 1, 3);
    valid = runWithoutConsoleOutput(@() stda2CascadesLF(validRaw, cp));
    verifySize(testCase, valid.powerOutputDI, [3 3])

    invalidRaw = raw;
    invalidRaw.powerOutputDI = zeros(nargout('idxGen'), 3);
    verifyErrorContains(testCase, ...
        @() runWithoutConsoleOutput(@() stda2CascadesLF(invalidRaw, cp)), ...
        'More units exists in data.powerOutputDI')

    reportTestFinding(['A valid 3-row dispatch profile was accepted and ' ...
        'the deliberately invalid 35-row profile was rejected.'])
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

    oneEvent = computeReserve(reserveData, {eventOne});
    verifyEqual(testCase, size(oneEvent.reserveUsedAll, 3), 1)
    verifySize(testCase, oneEvent.reserveRiskTot, [6 1])
    verifyEqual(testCase, oneEvent.reserveRiskTot, sum(eventOne, 1)', ...
        'AbsTol', 1e-12)

    twoEvents = computeReserve(reserveData, {eventOne, eventTwo});
    distribution = [sum(eventOne, 1); sum(eventTwo, 1)]';
    expectedRisk = prctile(distribution, 99.9, 2);
    verifySize(testCase, twoEvents.reserveUsedAll, [2 6 2])
    verifySize(testCase, twoEvents.reserveRiskTot, [6 1])
    verifySize(testCase, twoEvents.reserveUsedGenTot, [2 7])
    verifyEqual(testCase, twoEvents.reserveRiskTot, expectedRisk, ...
        'AbsTol', 1e-12)

    reportTestFinding(['Reserve summaries retained the required dimensions ' ...
        'for both one-event and two-event inputs.'])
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

    data = testCase.TestData.data;
    cp = testCase.TestData.cp;
    cp.btr = 1;
    cp.simHours = 1;

    % Two branch events but only one generator event used to fail later as
    % an indexing error. It must now produce a configuration explanation.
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

    reportTestFinding(['Mismatched and malformed contingency inputs were ' ...
        'rejected; the valid two-hour, two-event input was accepted.'])
end


% Check the diagnostic for sparse reference data and a valid comparison.
function testSparseReferenceDiagnostic(testCase)

    announceCase

    referenceX = [1 2 3 4];
    referenceY = [1 0.8 0.4 0.1];
    sparseX = [1 2];
    sparseY = [1 0.5];
    verifyErrorContains(testCase, ...
        @() euclidean(referenceX, referenceY, sparseX, sparseY), ...
        'fewer than three points')

    validY = [1 0.7 0.2 0.05];
    distance = euclidean(referenceX, referenceY, referenceX, validY);
    verifyEqual(testCase, distance, 12.132961391400393, 'AbsTol', 1e-10)

    reportTestFinding(['Sparse reference data produced the intended error; ' ...
        'a valid comparison returned a finite distance of %.6f.'], distance)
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

    % Three constructor inputs select the interfaced path. runType = 2 is
    % intentionally unsupported there and must fail with a clear identifier.
    workspace = struct('scenId', 1, 'scenYear', 2026);
    verifyError(testCase, @() CascadesModule(workspace, [], 2), ...
        'Cascades:UnsupportedInterfacedSampleRun')

    reportTestFinding(['The standalone sample configuration is complete, ' ...
        'and unsupported interfaced sample runs return the intended error.'])
end


%% Local helpers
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


% Check errors whose legacy code does not provide a structured identifier.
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


% Restore the folder, path, random state, and warnings changed by the suite.
function restoreEnvironment(originalFolder, originalPath, originalRng, originalWarning)

    cd(originalFolder)
    path(originalPath)
    rng(originalRng)
    warning(originalWarning)
end
