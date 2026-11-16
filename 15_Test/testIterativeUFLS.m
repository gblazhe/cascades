function tests = testIterativeUFLS
% Graphics-free checks of the experimental iterative UFLS branch.
% Included by runCascadesTests; can also be run alone with:
%   results = runtests('15_Test/testIterativeUFLS.m'); assertSuccess(results)
% Uses the normal MATPOWER installation; no saved simulation, private code,
% or figures are required.
    tests = functiontests(localfunctions);
end


function setupOnce(testCase)
    root = fileparts(fileparts(mfilename('fullpath')));
    cfs = fullfile(root,'02_CFS_model_AC_&_DC');
    originalPath = path;
    addTeardown(testCase,@() path(originalPath))
    addpath(fullfile(cfs,'Common'),fullfile(cfs,'AC'))
    addpath(fullfile(root,'08_Data_structures','Processing_functions'))

    % Keep the production default unchanged. Only select method 2 and rename
    % the entry point in a temporary copy of the current production source.
    source = fileread(fullfile(cfs,'Common','performUFLS.m'));
    signature = '= performUFLS(';
    selector = 'methodUFLS = 1;';
    % Rename both the entry point and its call for a separate AC area.
    assertEqual(testCase,numel(strfind(source,signature)),2)
    assertEqual(testCase,numel(strfind(source,selector)),1)
    probe = strrep(source,signature,'= performUFLSIterativeProbe(');
    probe = strrep(probe,selector,'methodUFLS = 2;');
    assertEqual(testCase,strrep(strrep(probe, ...
        '= performUFLSIterativeProbe(',signature),'methodUFLS = 2;',selector),source)
    temporaryFolder = tempname;
    mkdir(temporaryFolder)
    addTeardown(testCase,@() removeProbe(temporaryFolder))
    probeFile = fullfile(temporaryFolder,'performUFLSIterativeProbe.m');
    writelines(probe,probeFile)
    addpath(temporaryFolder)
    assertEqual(testCase,which('performUFLSIterativeProbe'),probeFile)
    testCase.TestData.ufls = @performUFLSIterativeProbe;
end


function testSelectedZoneAndRowOrder(testCase)
    mpc = fixture;
    % 200 - (180 - 20) = 40 MW shortfall; 40/30 Hz selects 0.9.
    % Stop the zone-2 pump, then retain 100 * 0.9 * 0.95 = 85.5 MW
    % at its load bus. The remaining shortfall is 5.5 MW, below 30 MW.
    for ac = [false true]
        check(testCase,mpc,2,30,ac,[40;60;85.5;0], ...
            [180;0;0],[18;0;0],0)
        % Bus and generator storage order must not change physical results.
        busOrder = [3 1 4 2]; genOrder = [3 1 2];
        reordered = mpc;
        reordered.bus = mpc.bus(busOrder,:);
        reordered.gen = mpc.gen(genOrder,:);
        expectedLoad = [40;60;85.5;0];
        expectedGen = [180;0;0]; expectedQ = [18;0;0];
        check(testCase,reordered,2,30,ac,expectedLoad(busOrder), ...
            expectedGen(genOrder),expectedQ(genOrder),0)
    end
end


function testTwoSheddingIterations(testCase)
    mpc = fixture;
    mpc.gen(:,2:3) = [150 15;0 0;0 0];
    % First: (200-150)/25 = 2 Hz; zone load 100*0.8*0.95 = 76.
    % Second: (176-150)/25 = 1.04 Hz; 76*0.9*0.95^2 = 61.731.
    % Stop: (161.731-150)/25 = 0.46924 Hz. One step is insufficient.
    for ac = [false true]
        check(testCase,mpc,2,25,ac,[40;60;61.731;0], ...
            [150;0;0],[15;0;0],0)
    end
end


function testPumpingBeforeShedding(testCase)
    for ac = [false true]
        mpc = fixture;
        mpc.gen(:,2:3) = [200 20;-20 -2;-30 -3];
        % 0.5 Hz: releasing 20 MW then 30 MW closes the 50 MW shortfall.
        check(testCase,mpc,0,100,ac,[40;60;100;0], ...
            [200;0;0],[20;0;0],0)

        mpc.gen(:,2:3) = [-10 -1;210 21;-30 -3];
        % Only the 30 MW pump is in zone 2; keep the zone-1 pump running.
        check(testCase,mpc,2,100,ac,[40;60;100;0], ...
            [-10;210;0],[-1;21;0],0)

        mpc.gen(:,1) = [10;30;20];
        mpc.gen(:,2:3) = [170 17;-20 -2;-10 -1];
        % 60/40 = 1.5 Hz: the high-deficit branch must also spare the
        % outside-zone pump. After shedding, the deficit is 25.5/40 Hz.
        check(testCase,mpc,2,40,ac,[40;60;85.5;0], ...
            [170;0;-10],[17;0;-1],0)
    end
end


function testThresholdAndBlackout(testCase)
    mpc = fixture;
    mpc.gen(:,2:3) = [100 10;0 0;0 0];
    for ac = [false true]
        % At exactly 1 Hz, iterative load shedding does not start.
        check(testCase,mpc,0,100,ac,[40;60;100;0], ...
            [100;0;0],[10;0;0],0)
        % At exactly 2.5 Hz, retain 0.7*0.95 = 0.665 of every load.
        check(testCase,mpc,0,40,ac,[26.6;39.9;66.5;0], ...
            [100;0;0],[10;0;0],0)
        % Beyond the last table step, drop load and flag the blackout.
        check(testCase,mpc,0,30,ac,zeros(4,1), ...
            [100;0;0],[10;0;0],1)
    end
end


function mpc = fixture
    mpc.bus = zeros(4,13);
    mpc.bus(:,1) = [10;20;30;40];
    mpc.bus(:,3:4) = [40 8;60 12;100 20;0 0];
    mpc.bus(:,11) = [1;1;2;2];
    mpc.gen = zeros(3,35);
    mpc.gen(:,1:3) = [10 180 18;30 -20 -2;40 0 0];
    mpc.gen(:,26) = [1;1;0];
    mpc.UFLStable = [1 1.5 0.9;1.5 2 0.8;2 2.5 0.7];
end


function check(testCase,mpc,zone,droop,ac,load,pg,qg,blackout)
    ufls = testCase.TestData.ufls;
    args = {mpc,zone,droop,1,0,2,3,3,26,11};
    if ac
        % Loss cancellation isolates the UFLS policy from power-flow logic.
        args = [args,{mpc.bus(:,3),mpc.bus(:,4),4,14,16,1}];
    end
    [actual,flag] = ufls(args{:});
    expectedBus = mpc.bus;
    expectedBus(:,3) = load;
    if ac, expectedBus(:,4) = load/5; end  % all fixture loads have Q/P = 0.2
    expectedGen = mpc.gen;
    expectedGen(:,2:3) = [pg qg];
    label = sprintf('AC=%d, zone=%d, droop=%g',ac,zone,droop);
    verifyEqual(testCase,actual.bus,expectedBus,'AbsTol',1e-9,label)
    verifyEqual(testCase,actual.gen,expectedGen,'AbsTol',1e-9,label)
    verifyEqual(testCase,flag,blackout,label)
    verifyEqual(testCase,actual.genDI,expectedGen(expectedGen(:,26)==1,:),label)
    verifyEqual(testCase,actual.genND,expectedGen(expectedGen(:,26)==0,:),label)
end


function removeProbe(folder)
    clear performUFLSIterativeProbe
    rmpath(folder)
    rmdir(folder,'s')
end
