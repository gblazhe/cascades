function tests = testMPOptions
% MATPOWER option compatibility and selective-Q-limit notification checks.
% 01.12.2026 B.Gjorgiev: added regressions (assisted by Codex, Astra 6.0)
    tests = functiontests(localfunctions);
end

function setupOnce(testCase)
    root = fileparts(fileparts(mfilename('fullpath')));
    originalPath = path;
    addTeardown(testCase,@() path(originalPath))
    addpath(genpath(root))
end

function setup(testCase)
    folder = tempname;
    mkdir(folder)
    originalPath = path;
    addTeardown(testCase,@() restoreEnvironment(originalPath,folder))
    testCase.TestData.folder = folder;
    % These source-only fixtures must never execute a power flow.
    writeSource(folder,false,false)
    addpath(folder,'-begin')
    clear initMPOptions
end

function testStandardModesDoNotRequireExtension(testCase)
    for legacy = [1 0]
        for mode = 0:2
            output = evalc('options = initMPOptions(legacy,mode);');
            verifyEqual(testCase,options.pf.enforce_q_lims,mode)
            verifyFalse(testCase,contains(output,'Q-limit'))
        end
    end
end

function testMissingExtensionReportedOnce(testCase)
    % Comments describing mode 3 do not establish that it is implemented.
    writeSource(testCase.TestData.folder,false,true)
    for legacy = [1 0]
        clear initMPOptions
        first = evalc('options = initMPOptions(legacy,3);');
        verifyEqual(testCase,options.pf.enforce_q_lims,0)
        verifyEqual(testCase,count(first,'Selective Q-limit mode 3'),1)
        verifyTrue(testCase,contains(first,testCase.TestData.folder))
        repeated = evalc('options = initMPOptions(legacy,3);');
        verifyEqual(testCase,options.pf.enforce_q_lims,0)
        verifyFalse(testCase,contains(repeated,'Selective Q-limit'))
    end
end

function testFormattedExtensionAndActivePath(testCase)
    patched = fullfile(testCase.TestData.folder,'patched');
    mkdir(patched)
    writeSource(patched,true,true)
    for legacy = [1 0]
        evalc('options = initMPOptions(legacy,3);');
        verifyEqual(testCase,options.pf.enforce_q_lims,0)
        addpath(patched,'-begin')
        output = evalc('options = initMPOptions(legacy,3);');
        verifyEqual(testCase,options.pf.enforce_q_lims,3)
        verifyFalse(testCase,contains(output,'Selective Q-limit'))
        rmpath(patched)
    end
end

function testPreparationPassesEffectiveSettingToSimulations(testCase)
    originalFolder = pwd;
    addTeardown(testCase,@() cd(originalFolder))
    cd(fileparts(fileparts(mfilename('fullpath'))))
    [workspace,connection] = estabConn([],1);
    model = CascadesModule(workspace,connection,2,1);
    model.cp.fPath = fullfile(fileparts(mfilename('fullpath')),'Fixtures','Test_Fixture');
    model.cp.lfName = 'Test_Fixture';
    model.cp.simHours = 1;
    model.cp.contBranchList = {{93}};
    model.cp.contGenList = {{[]}};
    model.cp.contGenListDer = {{[]; []}};
    model.cp.symMod = 'AC';
    model.cp.legacyMatpower = 1;
    model.cp.enforceQLims = 3;
    model.cp.addDcLine = 1;
    model.cp.parall = 0;
    model.cp.selMethod = 0;
    model.cp.dispRe = 0;
    model.cp.saveRef.HC = 0;
    model.cp.saveRef.DL = 0;
    output = evalc('[~,cp] = createDS(model,[],2);');
    verifyEqual(testCase,cp.enforceQLims,0)
    verifyEqual(testCase,count(output,'Selective Q-limit mode 3'),1)
    % A fresh worker has no cached client notification. Passing the resolved
    % mode must nevertheless avoid another selective-extension check/note.
    clear initMPOptions
    output = evalc('options = initMPOptions(cp.legacyMatpower,cp.enforceQLims);');
    verifyEqual(testCase,options.pf.enforce_q_lims,0)
    verifyFalse(testCase,contains(output,'Selective Q-limit'))
end

function writeSource(folder,patched,commented)
    if ~isfolder(fullfile(folder,'+mp'))
        mkdir(fullfile(folder,'+mp'))
    end
    names = {'runpf','dme_gen'};
    expressions = {'qlim','mpopt.pf.enforce_q_lims'};
    files = {fullfile(folder,'runpf.m'),fullfile(folder,'+mp','dme_gen.m')};
    for k = 1:2
        fid = fopen(files{k},'w');
        closeFile = onCleanup(@() fclose(fid));
        fprintf(fid,'function %s\n',names{k});
        if commented
            fprintf(fid,'%% if %s == 3\n',expressions{k});
            fprintf(fid,'%%{\nif %s == 3\n%%}\n',expressions{k});
        end
        if patched
            fprintf(fid,'if %s==3\nend\n',expressions{k});
        end
        fprintf(fid,'error(''Cascades:SourceOnlyFixture'',''Do not execute this fixture.'')\nend\n');
        clear closeFile
    end
end

function restoreEnvironment(originalPath,folder)
    path(originalPath)
    clear initMPOptions
    rmdir(folder,'s')
end
