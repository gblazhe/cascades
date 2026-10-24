function tests = testPlatformConsistency
% Folder isolation, configuration and saved-input replay checks.
    tests = functiontests(localfunctions);
end

function setupOnce(testCase)
    root = fileparts(fileparts(mfilename('fullpath')));
    oldPath = path; oldFolder = pwd; oldWarning = warning; oldRng = rng;
    addTeardown(testCase,@() path(oldPath))
    addTeardown(testCase,@() cd(oldFolder))
    addTeardown(testCase,@() warning(oldWarning))
    addTeardown(testCase,@() rng(oldRng))
    addpath(root)
    for folder = {'01_Run_models_&_methods','02_CFS_model_AC_&_DC', ...
            '04_Expansion_methods','06_Calibration_method','07_Optimizers', ...
            '08_Data_structures','09_Hours&contingencies','11_Post_processing', ...
            '12_Function_difference','13_Display_results','14_Support_functions'}
        addpath(genpath(fullfile(root,folder{1})))
    end
    cd(root)
    cp = configStandAlone(1);
    cp.assignSR = 1; cp.simHours = 1;
    cp.contBranchList = {{[]}}; cp.contGenList = {{[]}};
    cp.contGenListDer = {cell(2,1)};
    cp.selMethod = 0; cp.dispRe = 0; cp.parall = 0; cp.reservIn = 0;
    cp.hidFail = 0; cp.branTripType = 0; cp.btr = 1; cp.btrOPF = 0;
    cp.saveRef.HC = 0; cp.saveRef.DL = 0; cp.datSour = 1;
    cp.contBranchSel = 1; cp.contGenSel = 0; cp.contGenSelDer = 0;
    cp.zones = []; cp.comRef = {}; cp.seasonalRateType = 0;
    cp.addDcLine = 0; cp.oltc.enable = 0; cp.fcMethod = 1;
    testCase.TestData.cp = cp;
    testCase.TestData.root = root;
end

function setup(testCase)
    oldFolder = pwd; oldPath = path;
    scratch = tempname; mkdir(scratch);
    addTeardown(testCase,@() cleanup(scratch,oldFolder,oldPath))
    source = fullfile(scratch,'selected'); shadow = fullfile(scratch,'other');
    mkdir(source); mkdir(shadow); cd(shadow)
    testCase.TestData.source = source;
    testCase.TestData.shadow = shadow;
    testCase.TestData.cp.fPath = source;
end

function testSelectedMatlabSystem(testCase)
    % A current-folder System.m must not override the selected data folder.
    writeSystem(testCase.TestData.source,'case9',123)
    writeSystem(testCase.TestData.shadow,'case39',456)
    [data,~] = prepare(testCase);
    verifyEqual(testCase,data.baseMVA,123)
    verifySize(testCase,data.bus,[9 13])
end

function testMatlabSystemOutsidePath(testCase)
    writeSystem(testCase.TestData.source,'case39',123)
    [data,~] = prepare(testCase);
    verifyEqual(testCase,data.baseMVA,123)
    verifySize(testCase,data.bus,[39 13])
end

function testSelectedXlsxSystem(testCase)
    checkSpreadsheetSystem(testCase,'.xlsx')
end

function checkSpreadsheetSystem(testCase,extension)
    writeSpreadsheet(testCase.TestData.source,extension,123)
    writeSpreadsheet(testCase.TestData.shadow,extension,456)
    [data,~] = prepare(testCase);
    verifyEqual(testCase,data.baseMVA,123)
    verifyEqual(testCase,sum(data.hourlyDemandBus),315)
end

function testSelectedDefaultReference(testCase)
    checkReference(testCase,'refDL_AC',{})
end

function testSelectedNamedReference(testCase)
    checkReference(testCase,'studyTarget',{'studyTarget',''})
end

function checkReference(testCase,name,comRef)
    [data,cp] = selectionFixture(testCase);
    cp.comRef = comRef;
    Ref = struct('dnsNo',.1,'dnsMw',123,'nlf',2);
    save(fullfile(cp.fPath,[name '.mat']),'Ref')
    Ref.dnsMw = 987;
    save(fullfile(testCase.TestData.shadow,[name '.mat']),'Ref')
    evalc('out = selectHC(data,cp);');
    verifyEqual(testCase,out.Ref.dnsMw,123)
end

function testSelectedBranchProbabilityFile(testCase)
    [data,cp] = selectionFixture(testCase);
    cp = rmfield(cp,{'simHours','contBranchList','contGenList','contGenListDer'});
    cp.contBranchSel = 2; cp.contSel = 1; cp.hourSel = 1; cp.nH = 1; cp.nC = 1;
    selected = [data.branch(1,1:2) .25];
    writematrix(selected,fullfile(cp.fPath,'branchFailureParameters.xlsx'))
    writematrix([selected(1:2) .75],fullfile(testCase.TestData.shadow,'branchFailureParameters.xlsx'))
    evalc('out = selectHC(data,cp);');
    verifyEqual(testCase,out.failBranchParams,selected)
    verifyEqual(testCase,out.bfpList(1),.25)
end

function testSelectedGeneratorProbabilityFile(testCase)
    [data,cp] = selectionFixture(testCase);
    cp = rmfield(cp,{'simHours','contBranchList','contGenList','contGenListDer'});
    cp.contBranchSel = 0; cp.contGenSel = 2; cp.contGenSelDer = 0;
    cp.contSel = 1; cp.hourSel = 1; cp.nH = 1; cp.nC = 1;
    writeGeneratorProbabilities(cp.fPath,.25)
    writeGeneratorProbabilities(testCase.TestData.shadow,.75)
    evalc('out = selectHC(data,cp);');
    verifyEqual(testCase,out.gfpList,.25*ones(3,1))
    verifyEqual(testCase,out.failGenParams.failProbBySize,.25*ones(6,1))
end

function testSaveRetainedContingencies(testCase)
    [data,cp] = selectionFixture(testCase);
    cp.saveRef.HC = 1;
    evalc('out = selectHC(data,cp);');
    saved = load(fullfile(cp.fPath,'refHC.mat'));
    fields = {'simHours','contBranchList','contGenList','contGenListDer', ...
        'bfpList','gfpList','gdpList'};
    verifyTrue(testCase,all(isfield(saved,fields)))
    if all(isfield(saved,fields))
        for k = 1:numel(fields)
            verifyEqual(testCase,saved.(fields{k}),out.(fields{k}))
        end
    end
end

function testGeneratedReferenceRoundTrip(testCase)
    [data,cp] = selectionFixture(testCase);
    cp = rmfield(cp,{'simHours','contBranchList','contGenList','contGenListDer'});
    cp.saveRef.HC = 1; cp.nH = 1; cp.nC = 2; cp.contSel = 1; cp.hourSel = 1;
    evalc('first = selectHC(data,cp);');
    cp.saveRef.HC = 0; cp.hourSel = 7; cp.contSel = 3;
    evalc('loadedCp = selectHC(data,cp);');
    for field = {'simHours','contBranchList','contGenList','contGenListDer','bfpList','gfpList','gdpList'}
        verifyEqual(testCase,loadedCp.(field{1}),first.(field{1}))
    end
end

function testSystemPathPreservesWarnings(testCase)
    state = warning('query','MATLAB:rmpath:DirNotFound');
    addTeardown(testCase,@() warning(state))
    warning('on','MATLAB:rmpath:DirNotFound')
    cd(testCase.TestData.root)
    setPSpath('Test_Fixture',1);
    state = warning('query','MATLAB:rmpath:DirNotFound');
    verifyEqual(testCase,state.state,'on')
end

function testUnsupportedHybridSource(testCase)
    cp = testCase.TestData.cp; cp.datSour = 3;
    verifyError(testCase,@() createDS(struct('cp',cp),[],1), ...
        'Cascades:UnsupportedDataSource')
end

function testStandaloneWrapperAndSavedReplay(testCase)
    oldFolder = pwd; cd(testCase.TestData.root)
    workspace = struct('scenId',[],'scenYear',[]);
    model = CascadesModule(workspace,[],2,1);
    cd(oldFolder)
    writeSystem(testCase.TestData.source,'case9',100)
    cp = testCase.TestData.cp; cp.runType = 2;
    cp.contBranchList = {{[],[]}};
    cp.contGenList = {{[],(1:3)'}}; cp.contGenListDer = {cell(2,2)};
    cp.contGenSel = 1; cp.gfp = .1;
    for mode = {'AC','DC'}
        cp.symMod = mode{1}; model.cp = cp;
        evalc('model.run();');
        verifyEqual(testCase,model.res.cfsResults.dnsMw(:),[0;315],'AbsTol',1e-6)
        verifyEqual(testCase,model.res.cfsResults.branch,model.data.branch)
        data = model.data; settings = model.cp; results = model.res;
        file = fullfile(testCase.TestData.source,'snapshot.mat');
        save(file,'data','settings','results')
        loaded = load(file);
        evalc('replayed = runCFS(loaded.data,loaded.settings);');
        verifyEqual(testCase,replayed.dnsMw,loaded.results.cfsResults.dnsMw,'AbsTol',1e-6)
        verifyEqual(testCase,replayed.Risk,loaded.results.cfsResults.Risk)
    end
end

function testLargerSavedInputReplay(testCase)
    for name = {'case39','case118'}
        writeSystem(testCase.TestData.source,name{1},100)
        cp = testCase.TestData.cp; cp.symMod = 'DC';
        raw = loadcase(name{1}); nGen = size(raw.gen,1);
        cp.contGenSel = 1; cp.gfp = .1;
        cp.contBranchList = {{[],[]}};
        cp.contGenList = {{[],(1:nGen)'}}; cp.contGenListDer = {cell(2,2)};
        clear System; rehash
        evalc('[data,cp] = createDS(struct(''cp'',cp),[],1);');
        % Synthetic high ratings isolate input/replay integrity from congestion.
        data.branch(:,6:8) = 1e5; data.adjustedRating(:,6:8) = 1e5;
        evalc('first = runCFS(data,cp);');
        file = fullfile(testCase.TestData.source,'snapshot.mat');
        save(file,'data','cp','first'); loaded = load(file);
        evalc('replayed = runCFS(loaded.data,loaded.cp);');
        verifyEqual(testCase,first.dnsMw(:),[0;sum(raw.bus(:,3))],'AbsTol',1e-5)
        verifyEqual(testCase,replayed.dnsMw,first.dnsMw,'AbsTol',1e-5)
        verifyEqual(testCase,replayed.Risk,first.Risk)
        fprintf('%s saved-input replay: DNS %s MW\n',name{1},mat2str(first.dnsMw(:)',8))
    end
end

function testSavedExpansionSelection(testCase)
    for method = [5 7]
        checkSavedExpansion(testCase,false,method)
    end
end

function testOlderSavedExpansionSelection(testCase)
    for method = [5 7]
        checkSavedExpansion(testCase,true,method)
    end
end

function checkSavedExpansion(testCase,originalRatings,method)
    data = MPTool.ensureBranchColumns(loadcase('case9'));
    data.branch(:,22:23) = 10;
    data.branch(9,11) = 0;
    data.adjustedRating = data.branch;
    data.adjustedRating(:,6:8) = 2*data.branch(:,6:8);
    cp = rmfield(testCase.TestData.cp,'assignSR');
    cp.selMethod = 1; cp.expType = 1; cp.symMod = 'DC'; cp.SOA = 'NSGAII';
    cp.epRiskPolicy = 'distance';
    cp.distM = method;
    cp.nH = 1; cp.nC = 2; cp.dnsResType = 2;
    cp.Ref = struct('dnsNo',[0;.2],'dnsMw',[0;20],'nlf',[0;1], ...
        'numC',2,'zeroDNSOmitted',false,'zeroNLFOmitted',false);
    r = struct('dnsNo',[0;.2],'dnsMw',[0;20],'lineTripped',[0;1], ...
        'Risk',struct('totalRisk',1),'riskDiff',[], ...
        'lineDNSList',zeros(0,2),'lineFreList',zeros(0,2), ...
        'stageTotal',struct(),'wos',1,'wds',2);
    samples = repmat(r,2,1); samples(2).dnsMw = [0;10];
    pop = zeros(2,9); pop(1,1) = 2; pop(2,2) = 1;
    if ~originalRatings
        % Different topologies and consequences must survive selecting a
        % different saved ND plan. The older-file test has no profile field.
        lineage = {[1 1 1 2:9],[1 2 2 3:9]};
        stages.outage = {{1},{[]}};
        for k = 1:2
            samples(k).branchProfile = branchImportanceProfile(data.branch(lineage{k},:), ...
                {{1,[]}},samples(k).dnsMw,stages,zeros(0,2),zeros(0,2),1,[]);
        end
    end
    obj = [0 200;20 100];
    [fitness,fronts] = ndSort(2,obj,zeros(2,2)); fitness = crdDist(fitness,fronts);
    meResults = outEPnsga(data,cp,pop,fitness,obj,samples,struct());
    verifyEqual(testCase,meResults.posBCS(1),1)
    if originalRatings
        % Files saved before rating-lineage fixes retained original rows.
        meResults.data.adjustedRating = data.adjustedRating;
    end
    script = fileread(fullfile(testCase.TestData.root, ...
        '14_Support_functions','Display_Saved_Results','EP','dispExpansionRes.m'));
    % Match the user's documented solution selector. Suppress only the final
    % display call so the actual saved-result preparation runs without figures.
    script = strrep(script,'posBCS = [];','posBCS = 2;');
    script = strrep(script,'PRINT(res,data,cp,1,iter)','');
    cfsResults = r; %#ok<NASGU>
    expectedBranch = data.branch([1 2 2 3:9],:);
    expectedRatings = data.adjustedRating([1 2 2 3:9],:);
    evalc(script);
    verifyEqual(testCase,res.branch,expectedBranch)
    verifyEqual(testCase,res.data.adjustedRating,expectedRatings)
    verifyEqual(testCase,res.branchWOL,expectedBranch(expectedBranch(:,11)==1,:))
    verifyEqual(testCase,res.data.branchWOL,res.branchWOL)
    verifyEqual(testCase,res.BCS,pop(2,:))
    verifyEqual(testCase,res.objBCS,obj(2,:))
    verifyEqual(testCase,res.dnsMw,[0;10])
    if ~originalRatings
        verifyEqual(testCase,res.branchProfile,samples(2).branchProfile)
        verifyEqual(testCase,res.branchProfile.branch,expectedBranch)
    end
    verifyEqual(testCase,res.dnsMetrics.mean.simulation,5)
    verifyEqual(testCase,res.dnsMetrics.cvar.simulation,10)
    % [0;20] versus [0;10]: Wasserstein distance is 5 MW. JS shares
    % half its mass at zero; the other half occupies distinct bins.
    if method == 7, expectedDistance = 5; else, expectedDistance = sqrt(.5); end
    verifyEqual(testCase,res.disDiff,[expectedDistance;0],'AbsTol',1e-12)
    verifyEqual(testCase,res.dnsMetrics.distance.method,method)
    verifyEqual(testCase,res.dnsMetrics.distance.signed,expectedDistance,'AbsTol',1e-12)
end

function [data,cp] = prepare(testCase)
    cp = testCase.TestData.cp;
    rehash; clear System
    evalc('[data,cp] = createDS(struct(''cp'',cp),[],1);');
end

function [data,cp] = selectionFixture(testCase)
    raw = loadcase('case9'); raw.hourlyDemandBus = raw.bus(:,3);
    cp = rmfield(testCase.TestData.cp,'assignSR');
    data = stda2CascadesLF(raw,cp);
    cp.symMod = 'AC'; cp.zones = 1; cp.nH = 1; cp.nC = 1;
    cp.contType = 1; cp.contGeog = 0;
    cp.bfpList = .1*ones(9,1); cp.gfpList = .2*ones(3,1); cp.gdpList = zeros(3,1);
    cp.contBranchList = {{[1;2]}};
end

function writeSystem(folder,name,base)
    f = fopen(fullfile(folder,'System.m'),'w');
    done = onCleanup(@() fclose(f)); %#ok<NASGU>
    fprintf(f,'function mpc = System\nmpc = loadcase(''%s'');\nmpc.baseMVA = %g;\nmpc.hourlyDemandBus = mpc.bus(:,3);\nend\n',name,base);
end

function writeSpreadsheet(folder,extension,base)
    raw = loadcase('case9'); raw.baseMVA = base; raw.hourlyDemandBus = raw.bus(:,3);
    for field = {'baseMVA','bus','branch','gen','gencost','hourlyDemandBus'}
        writetable(array2table(raw.(field{1})),fullfile(folder,['System' extension]),'Sheet',field{1})
    end
end

function writeGeneratorProbabilities(folder,p)
    file = fullfile(folder,'generatorFailureParameters.xlsx');
    for sheet = {'failure_prob_size','failure_prob_size_type','derated_prob_size','derated_prob_size_type'}
        writematrix(p*ones(6,6),file,'Sheet',sheet{1},'Range','B2')
    end
    writematrix([(1000:1000:6000)' (1:6)'],file,'Sheet','gen_size_type_descrpt','Range','B2')
    writematrix([(0.1:0.1:1)' (0.1:0.1:1)'],file,'Sheet','derated_cdf','Range','A2')
end

function cleanup(scratch,oldFolder,oldPath)
    cd(oldFolder); path(oldPath); rmdir(scratch,'s')
end
