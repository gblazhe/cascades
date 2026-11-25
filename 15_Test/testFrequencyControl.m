function tests = testFrequencyControl
% Analytical regression of all three reduction options and shared controls.
% 14.11.2026 B.Gjorgiev (assisted by Codex, Astra 6.0)
    tests = functiontests(localfunctions);
end

function setupOnce(t)
    root = fileparts(fileparts(mfilename('fullpath')));
    oldPath = path; addTeardown(t,@() path(oldPath));
    for folder = {'02_CFS_model_AC_&_DC','08_Data_structures','14_Support_functions','15_Test'}
        addpath(genpath(fullfile(root,folder{1})))
    end
    [t.TestData.diagnostics,t.TestData.stages] = runReserveDiagnostics;
    scratch = tempname; mkdir(scratch);
    addTeardown(t,@() removeProbes(scratch));
    source = fileread(fullfile(root,'02_CFS_model_AC_&_DC','Common','frequencyControl.m'));
    assert(numel(strfind(source,'reduceGenOption = 1;')) == 1)
    for option = 1:3
        name = sprintf('frequencyControlTest%d',option);
        probe = strrep(source,'= frequencyControl(',['= ' name '(']);
        probe = strrep(probe,'reduceGenOption = 1;',sprintf('reduceGenOption = %d;',option));
        assert(strcmp(strrep(strrep(probe,['= ' name '('],'= frequencyControl('), ...
            sprintf('reduceGenOption = %d;',option),'reduceGenOption = 1;'),source))
        fid = fopen(fullfile(scratch,[name '.m']),'w'); assert(fid >= 0)
        fprintf(fid,'%s',probe); fclose(fid);
    end
    addpath(scratch)
end

function testAnalyticalBalances(t)
    d = t.TestData.diagnostics;
    verifyEqual(t,d.BalanceResidualMW,zeros(height(d),1),'AbsTol',1e-7);
    % Minima are enforced in options 1/2. Option 3 deliberately permits
    % continuous turndown below minimum; that is not a failed assertion.
    verifyTrue(t,all(d.MinimumOutputOK(d.Option<3)));
end

function testZeroRampWithScheduledCapacity(t)
    for option = 1:3
        m = fixture([50;50],[0;0],[100;100],120);
        m.genDI(:,29:32) = [20 20 0 0;0 0 0 0];
        m.genDI(:,27:28) = [0 0;100 100];
        [out,dns] = control(m,option,true,1000);
        % Only unit 1 holds procurement; the other unit's ramp is irrelevant.
        verifyEqual(t,out.genDI(:,2),[70;50],'AbsTol',1e-7);
        verifyEqual(t,dns,0,'AbsTol',1e-7);
        out.bus(1,3) = 100;
        next = control(out,option,true,1000);
        if option == 1
            verifyEqual(t,next.genDI(:,2),[50;50],'AbsTol',1e-7);
            verifyEqual(t,next.genDI(:,29:32),m.genDI(:,29:32),'AbsTol',1e-7);
        else
            verifyEqual(t,sum(next.genDI(:,2)),100,'AbsTol',1e-7);
        end
    end
end

function testZeroRampPhysicalCapacity(t)
    for option = 1:3
        m = fixture([50;50],[0;0],[100;150],130);
        m.genDI(:,27:28) = 0;
        [out,dns] = control(m,option,false,1000);
        % With no ramp weights, use the 50:100 MW available capacities.
        verifyEqual(t,out.genDI(:,2),[60;70],'AbsTol',1e-7);
        verifyEqual(t,dns,0,'AbsTol',1e-7);
    end
    % Positive-weight units can exhaust their capacity before zero-weight
    % units. Redistribute the remaining need, without losing or inventing MW.
    verifyEqual(t,distributeReserves([5;20],15,[10;0]),[5;10],'AbsTol',1e-7);
    verifyEqual(t,distributeReserves([0;20],25,[100;0]),[0;20],'AbsTol',1e-7);
    verifyEqual(t,distributeReserves([0;0],10,[0;0]),[0;0],'AbsTol',1e-7);
end

function testDownwardRecordsAndTable(t)
    % Hand-derived totals for the eight diagnostic scenarios, in order.
    secondary = [20 40 30 10 5 10 10 10;15 40 30 10 5 10 10 10; ...
                 35/3 40 30 10 10 10 10 10];
    tertiary = [0 20 10 22 5 10 10 0;5 20 10 22 5 10 10 0; ...
                5 20 10 22 10 10 10 0];
    d = t.TestData.diagnostics;
    for option = 1:3
        rows = find(d.Option==option & d.Scheduled);
        verifyEqual(t,d.RecordedSecondaryDownMW(rows),secondary(option,:)','AbsTol',1e-7);
        verifyEqual(t,d.RecordedTertiaryDownMW(rows),tertiary(option,:)','AbsTol',1e-7);
        for k = 1:numel(rows)
            estimate = d.ReserveNeeds{rows(k)};
            verifyEqual(t,estimate.ReserveMW([2 4]), ...
                repmat(d.RequiredDownMW(rows(k)),2,1),'AbsTol',1e-7);
        end
    end
end

function testShutdownDispatchAndPowerShift(t)
    d = t.TestData.diagnostics;
    rows = find(strcmp(d.Scenario,'Minimum-output shutdown'));
    for i = rows'
        if d.Option(i) < 3
            % Two 60 MW units with Pmin=50 and Pmax=100 must serve 90 MW.
            % Shut one down and raise the other to 90; count both movements.
            verifyEqual(t,d.GenerationMW{i},[0 90],'AbsTol',1e-7);
            verifyEqual(t,d.PowerShiftMW(i),90,'AbsTol',1e-7);
        else
            verifyEqual(t,d.GenerationMW{i},[45 45],'AbsTol',1e-7);
            verifyEqual(t,d.PowerShiftMW(i),30,'AbsTol',1e-7);
        end
    end
end

function testHeadroomBetweenActions(t)
    s = t.TestData.stages;
    verifyEqual(t,s.ActualDNS_MW,s.ExpectedDNS_MW,'AbsTol',1e-7);
    verifyEqual(t,s.StoredUpwardReserveMW(~s.Scheduled),[50;50;50],'AbsTol',1e-7);
    verifyEqual(t,s.StoredUpwardReserveMW(s.Scheduled),[10;10;10],'AbsTol',1e-7);
end

function testEmergencyDirectionalAccounting(t)
    for option = 1:3
        m = fixture([50;50],[0;0],[100;100],80);
        m.genDI(:,29:32) = repmat([2 2 3 3],2,1);
        % A 0.2 Hz rise: reduce by 10 MW/unit, consuming 2+3 procured MW
        % and 5 unprocured MW. Upward procurement remains untouched.
        out = control(m,option,true,100);
        verifyEqual(t,out.genDI(:,2),[40;40],'AbsTol',1e-7);
        verifyEqual(t,out.genDI(:,29:32),repmat([2 0 3 0],2,1),'AbsTol',1e-7);
        % Return below the threshold: withdrawing existing downward response
        % supplies the 12 MW without consuming upward procurement.
        out.bus(1,3) = 92;
        [next,dns] = control(out,option,true,100);
        verifyEqual(t,[sum(next.genDI(:,2)) dns],[92 0],'AbsTol',1e-7);
        % Full withdrawal restores only the originally activated procurement.
        out.bus(1,3) = 100;
        next = control(out,option,true,100);
        verifyEqual(t,next.genDI(:,29:32),repmat([2 2 3 3],2,1),'AbsTol',1e-7);
    end
end

function testScheduledBoundaryAndCarryover(t)
    for option = 1:3
        m = fixture([100;100],[20;20],[150;150],140);
        m.genDI(:,30) = [10;30]; m.genDI(:,32) = [20;10];
        [out,~,shift] = control(m,option,true,1000);
        verifyEqual(t,out.genDI(:,30),[0;0],'AbsTol',1e-7);
        if option == 1, remainingTertiary = [10;0];
        else, remainingTertiary = [0;10]; end
        verifyEqual(t,out.genDI(:,32),remainingTertiary,'AbsTol',1e-7);
        verifyEqual(t,shift,60,'AbsTol',1e-7);
        % A second reduction cannot reuse exhausted procurement.
        out.bus(1,3) = 120;
        next = control(out,option,true,1000);
        verifyEqual(t,next.genDI(:,[30 32]),zeros(2,2),'AbsTol',1e-7);
        verifyEqual(t,sum(next.genDI(:,2)),120,'AbsTol',1e-7);
    end
end

function testSignedExternalExchanges(t)
    for option = 1:3
        m = fixture([5;5],[0;0],[50;50],100);
        m.bus(3:4,:) = 0; m.bus(3:4,11) = [2;3];
        m.bus(3:4,3) = [-150;20]; % import and export, respectively
        m.genND = zeros(1,35); m.genND(1,2) = 10;
        [out,dns,shift] = control(m,option,true,1000,0,5);
        % 100 MW demand + 20 MW exports + 5 MW losses require 125 MW import.
        verifyEqual(t,out.bus(:,3),[100;0;-125;20],'AbsTol',1e-7);
        verifyEqual(t,[sum(out.genDI(:,2)) sum(out.genND(:,2)) dns shift], ...
            [0 0 0 20],'AbsTol',1e-7);
    end
end

function testExportPriorityAfterUpwardResponse(t)
    for scheduled = [false true]
        m = fixture(140,0,150,0);
        m.bus = zeros(5,13);
        m.bus(:,[1 11 3]) = [18 1 85; 2 1 15; 49 2 30; 87 3 60; 501 4 -10];
        m = identifyZones(m,1,0,0,2,3,14,16,11,11,1);
        m.genDI(1,1) = 18;
        if scheduled
            m.genDI(1,[9 29 31]) = [200 5 5];
        end
        % 10 MW of upward response leaves 30 MW to cut at the two exports.
        [out,dns] = control(m,1,scheduled,1000);
        verifyEqual(t,out.genDI(1,2),150,'AbsTol',1e-8);
        verifyEqual(t,out.bus(:,3),[85;15;20;40;-10],'AbsTol',1e-8);
        verifyEqual(t,dns,0,'AbsTol',1e-8);
        % A second loss removes the remaining 60 MW of exports, then 10 MW
        % of customer demand. The importing bus continues supplying 10 MW.
        out.genDI(1,[2 9]) = [80 80];
        [out,dns] = control(out,1,scheduled,1000);
        verifyEqual(t,out.bus(:,3),[76.5;13.5;0;0;-10],'AbsTol',1e-8);
        verifyEqual(t,dns,10,'AbsTol',1e-8);
    end
end

function testSurplusWithChargingStorage(t)
    for option = 1:3
        for scheduled = [false true]
            m = fixture([15;-12],[0;-40],[60;40],50);
            m.genND = m.genDI(2,:);
            m.genND(1,[2 26]) = [-8 0];
            m.bus(2,3) = -65;
            % 65 MW of imports serve 50 MW of customers and 20 MW of pumps.
            % The generating unit can still produce 5 MW.
            out = control(m,option,scheduled,1000);
            verifyEqual(t,out.genDI(:,2),[5;-12],'AbsTol',1e-8);
            verifyEqual(t,out.genND(:,2),-8,'AbsTol',1e-8);
            verifyEqual(t,out.bus(:,3),[50;-65],'AbsTol',1e-8);
            % With 80 MW of imports, shut the generator and remove only
            % the additional 10 MW of imports that the area cannot absorb.
            m.bus(2,3) = -80;
            [out,dns,~,blackout] = control(m,option,scheduled,1000);
            verifyEqual(t,out.genDI(:,2),[0;-12],'AbsTol',1e-8);
            verifyEqual(t,out.genND(:,2),-8,'AbsTol',1e-8);
            verifyEqual(t,out.bus(:,3),[50;-70],'AbsTol',1e-8);
            verifyEqual(t,dns,0);
            verifyFalse(t,logical(blackout));
        end
    end
end

function testNegativeDemandInsideControlZone(t)
    for option = 1:3
        for scheduled = [false true]
            m = fixture([5;5],[0;0],[50;50],100);
            m.bus(3:5,:) = 0;
            m.bus(3:5,11) = [1;1;2];
            m.bus(3:5,3) = [-100;-50;20];
            m.genND = zeros(1,35); m.genND(1,2) = 10;
            [out,dns,shift,blackout] = control(m,option,scheduled,1000,0,5);
            % 100 MW demand, 20 MW exports and 5 MW losses need 125 MW
            % of the 150 MW injected at two buses in the same control zone.
            expected = [100;0;-250/3;-125/3;20];
            verifyEqual(t,out.bus(:,3),expected,'AbsTol',1e-7);
            verifyEqual(t,[sum(out.genDI(:,2)) sum(out.genND(:,2)) dns shift], ...
                [0 0 0 20],'AbsTol',1e-7);
            verifyFalse(t,logical(blackout));
            verifyEqual(t,sum(out.bus(:,3))+5,0,'AbsTol',1e-7);
            % A balanced repeat must not curtail another MW or shed demand.
            [again,dns,shift] = control(out,option,scheduled,1000,0,5);
            verifyEqual(t,again.bus(:,3),expected,'AbsTol',1e-7);
            verifyEqual(t,[dns shift],[0 0],'AbsTol',1e-7);
        end
    end
end

function testCompleteLoadShedding(t)
    for option = 1:3
        for scheduled = [false true]
            m = fixture([0;0],[0;0],[0;0],100);
            % With losses the deficit exceeds the total load. Count the
            % 100 MW actually shed, preserving the existing DNS accumulator.
            [out,dns,~,blackout] = control(m,option,scheduled,1000,0,5,7);
            verifyEqual(t,dns,107,'AbsTol',1e-7);
            verifyTrue(t,logical(blackout));
            verifyEqual(t,out.bus(:,3),[0;0]);
        end
    end
end

function testMinimumSelectionAndEmergencyFallback(t)
    for option = 1:2
        % Smallest-first alone can miss a feasible selection. The second
        % order keeps the flexible 10 MW minimum unit and one 100 MW unit.
        m = fixture([150;120;120],[10;100;100],[150;120;120],180);
        out = control(m,option,false,1e6);
        online = out.genDI(:,2)>1e-7;
        verifyEqual(t,sum(out.genDI(:,2)),180,'AbsTol',1e-7);
        verifyGreaterThanOrEqual(t,out.genDI(online,2),m.genDI(online,10)-1e-7);
        % No unit can serve 20 MW without operating below its 50 MW minimum.
        m = fixture(60,50,100,20);
        verifyWarningFree(t,@() control(m,option,false,1000));
        out = control(m,option,false,1000);
        verifyEqual(t,out.genDI(:,2),20,'AbsTol',1e-7);
    end
end

function testScheduledActivationAndNoAutomaticReplacement(t)
    for option = 1:3
        m = fixture([50;50],[0;0],[200;200],200);
        m.genDI(:,27) = [1;3];
        m.genDI(:,29) = [60;0]; m.genDI(:,31) = [0;80];
        % At a 0.1 Hz deficit: 60 secondary, then 40 tertiary. A later
        % balanced call does not transfer the secondary contribution.
        [first,dns] = control(m,option,true,1000);
        verifyEqual(t,first.genDI(:,2),[110;90],'AbsTol',1e-7);
        verifyEqual(t,first.genDI(:,[29 31]),[0 0;0 40],'AbsTol',1e-7);
        [later,~,shift] = control(first,option,true,1000);
        verifyEqual(t,later.genDI,first.genDI);
        verifyEqual(t,[dns shift],[0 0]);
        % Unknown schedules, or the 0.2 Hz boundary, use the same physical
        % headroom with 1:3 ramp participation: +25 MW and +75 MW.
        for setting = [0 1000;1 500]'
            out = control(m,option,setting(1),setting(2));
            verifyEqual(t,out.genDI(:,2),[75;125],'AbsTol',1e-7);
        end
    end
end

function testLargerGeneratorSets(t)
    for name = {'case39','case118'}
        base = loadcase(name{1});
        pg = max(base.gen(:,2),0);
        % Synthetic limits and schedules isolate control/accounting on the
        % larger generator sets; these are not validated operating plans.
        pmax = max(base.gen(:,9),1.2*pg);
        pmin = 0.2*pg;
        for option = 1:3
            for scheduled = [false true]
                for fraction = [0.9 0.4]
                    m = fixture(pg,pmin,pmax,fraction*sum(pg));
                    m.genDI(:,30) = 0.2*(pg-pmin);
                    m.genDI(:,32) = 0.3*(pg-pmin);
                    [out,dns,shift] = control(m,option,scheduled,1e6);
                    verifyEqual(t,sum(out.genDI(:,2)),sum(m.bus(:,3)),'AbsTol',1e-7);
                    verifyEqual(t,dns,0,'AbsTol',1e-7);
                    verifyEqual(t,shift,sum(abs(out.genDI(:,2)-pg)),'AbsTol',1e-7);
                    verifyGreaterThanOrEqual(t,out.genDI(:,2),zeros(size(pg)));
                    verifyLessThanOrEqual(t,out.genDI(:,2),pmax+1e-7);
                    if option < 3
                        online = out.genDI(:,2)>1e-7;
                        verifyGreaterThanOrEqual(t,out.genDI(online,2),pmin(online)-1e-7);
                    end
                    if scheduled
                        verifyLessThanOrEqual(t,out.genDI(:,29:32),m.genDI(:,29:32)+1e-7);
                        verifyGreaterThanOrEqual(t,out.genDI(:,29:32),zeros(numel(pg),4));
                    end
                end
            end
        end
    end
end

function m = fixture(pg,pmin,pmax,loadMW)
    m.bus = zeros(2,13); m.bus(:,11) = 1; m.bus(1,3) = loadMW;
    m.genDI = zeros(numel(pg),35); m.genND = zeros(0,35);
    m.genDI(:,2) = pg; m.genDI(:,9) = pmax; m.genDI(:,10) = pmin;
    m.genDI(:,27:28) = 1; m.genDI(:,8) = 1; m.genDI(:,26) = 1;
end

function [out,dns,shift,blackout] = control(m,option,scheduled,fc,imports,losses,dns)
    if nargin < 5, imports = 0; end
    if nargin < 6, losses = 0; end
    if nargin < 7, dns = 0; end
    f = str2func(sprintf('frequencyControlTest%d',option));
    [out,dns,shift,blackout] = f(m,imports,losses,dns,0,scheduled,fc, ...
        3,2,9,10,29,30,31,32,27,28);
end

function removeProbes(scratch)
    clear frequencyControlTest1 frequencyControlTest2 frequencyControlTest3
    rmpath(scratch)
    if isfolder(scratch), rmdir(scratch,'s'); end
end
