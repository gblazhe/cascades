function [diagnostics, stages] = runReserveDiagnostics
% RUNRESERVEDIAGNOSTICS Compare all three generation-reduction options.
% Synthetic schedules fit each unit's headroom and turndown capability.
% Returns physical/accounting diagnostics; testFrequencyControl checks the
% expected results. Option 3 intentionally permits output below minimum.
% These checks do not establish operational reserve requirements.
% The second output checks reserve availability after load loss followed by
% a generator trip, distinguishing physical headroom from procurement.
% Temporary copies change only the selector and function name. Production
% frequencyControl, its emergency rule and its selected option are unchanged.
% 14.11.2026 B.Gjorgiev (assisted by Codex, Astra 6.0)

    root = fileparts(fileparts(mfilename('fullpath')));
    common = fullfile(root,'02_CFS_model_AC_&_DC','Common');
    originalPath = path;
    scratch = tempname; mkdir(scratch);
    cleanup = onCleanup(@() restore(originalPath,scratch)); %#ok<NASGU>
    addpath(common,scratch,fullfile(root,'11_Post_processing','Risk_vulnerability_resilience'))
    source = fileread(fullfile(common,'frequencyControl.m'));
    assert(numel(strfind(source,'reduceGenOption = 1;')) == 1)
    for option = 1:3
        name = sprintf('frequencyControlDiagnostic%d',option);
        probe = strrep(source,'= frequencyControl(',['= ' name '(']);
        probe = strrep(probe,'reduceGenOption = 1;',sprintf('reduceGenOption = %d;',option));
        assert(strcmp(strrep(strrep(probe,['= ' name '('],'= frequencyControl('), ...
            sprintf('reduceGenOption = %d;',option),'reduceGenOption = 1;'),source))
        fid = fopen(fullfile(scratch,[name '.m']),'w');
        assert(fid >= 0)
        fprintf(fid,'%s',probe); fclose(fid);
    end

    names = {'Ordinary reduction','Tertiary used','Exactly scheduled limit', ...
        'Insufficient schedule','Minimum-output shutdown','Renewables plus losses', ...
        'Renewables plus import','Excess external import'};
    loads = [80 140 120 120 90 100 100 100];
    pg = {[80;20],[100;100],[80;80],[100;100],[60;60],[20;20],[20;20],[5;5]};
    pmin = {[30;10],[20;20],[30;30],[20;20],[50;50],[10;10],[10;10],[0;0]};
    pmax = {[100;200],[150;150],[150;150],[150;150],[100;100],[100;100],[100;100],[50;50]};
    secondary = {[30;5],[10;30],[15;15],[5;5],[5;5],[5;5],[5;5],[5;5]};
    tertiary = {[10;5],[20;10],[5;5],[20;2],[5;5],[5;5],[5;5],[0;0]};
    rows = cell(48,15); row = 0;
    for option = 1:3
        control = str2func(sprintf('frequencyControlDiagnostic%d',option));
        for scheduled = [false true]
            for c = 1:numel(names)
                assert(all(secondary{c}+tertiary{c} <= pg{c}-pmin{c}))
                m.bus = zeros(2,13); m.bus(:,11) = 1; m.bus(1,3) = loads(c);
                m.genDI = zeros(2,35); m.genND = zeros(0,35);
                m.genDI(:,2) = pg{c}; m.genDI(:,9) = pmax{c}; m.genDI(:,10) = pmin{c};
                m.genDI(:,27:28) = 1; m.genDI(:,8) = 1; m.genDI(:,26) = 1; m.genDI(:,29) = 10; m.genDI(:,31) = 10;
                m.genDI(:,30) = secondary{c}; m.genDI(:,32) = tertiary{c};
                if ~scheduled
                    m.genDI(:,29) = pmax{c}-pg{c};
                    m.genDI(:,30) = pg{c}; m.genDI(:,31:32) = 0;
                end
                if c == 3, m.genDI(:,27) = [3;1]; end
                if c == 4, m.genDI(:,27) = [7;1]; end
                losses = 0; imports = 0;
                if c == 6 || c == 7
                    m.genND = zeros(1,35); m.genND(1,2) = 120;
                end
                if c == 6, losses = 5; end
                if c == 7, imports = 10; end
                if c == 8
                    m.bus(3,:) = 0; m.bus(3,11) = 2; m.bus(3,3) = -120;
                    m.genND = zeros(1,35); m.genND(1,2) = 10;
                end
                before = m;
                [out,~,shift,~] = control(m,imports,losses,0,0,scheduled,1000, ...
                    3,2,9,10,29,30,31,32,27,28);
                % Independent conservation check, including losses and exchange.
                residual = sum(out.genDI(:,2))+sum(out.genND(:,2))+imports-sum(out.bus(:,3))-losses;
                required = sum(pg{c})+sum(before.genND(:,2))+imports-sum(before.bus(:,3))-losses;
                delivered = sum(pg{c})-sum(out.genDI(:,2))+sum(before.genND(:,2))-sum(out.genND(:,2));
                % This isolates the same final-minus-initial reserve-balance
                % convention used by CFS; no generator outages occur here.
                used = max(before.genDI(:,29:34)-out.genDI(:,29:34),0);
                if scheduled
                    [~,PEAK] = idxControlState; used(:,1:4) = out.genDI(:,PEAK);
                end
                event = struct('available',true,'peakMW',[0 required 0 delivered 0 0], ...
                    'records',zeros(0,11));
                estimate = computeReserve([],used,99,{event});
                online = out.genDI(:,2) > 1e-8;
                minimumOK = all(out.genDI(online,2) >= pmin{c}(online)-1e-8);
                row = row + 1;
                rows(row,:) = {option,scheduled,names{c},required,delivered, ...
                    sum(used(:,2)),sum(used(:,4)),residual,abs(residual)<1e-7, ...
                    minimumOK,shift,{out.genDI(:,2)'},{out.genDI(:,30)'}, ...
                    {out.genDI(:,32)'},{estimate.reserveNeeds}};
            end
        end
    end
    diagnostics = cell2table(rows,'VariableNames',{'Option','Scheduled','Scenario', ...
        'RequiredDownMW','GenerationReductionMW','RecordedSecondaryDownMW', ...
        'RecordedTertiaryDownMW','BalanceResidualMW','BalanceOK','MinimumOutputOK', ...
        'PowerShiftMW','GenerationMW','RemainingSecondaryDownMW','RemainingTertiaryDownMW','ReserveNeeds'});

    stageRows = cell(6,7); row = 0;
    for option = 1:3
        control = str2func(sprintf('frequencyControlDiagnostic%d',option));
        for scheduled = [false true]
            % Initially 180 MW load and two 90 MW units, each rated 100 MW.
            % Losing 80 MW load reduces each unit to 50 MW. Then unit 2
            % trips. The remaining unit can supply all 100 MW physically,
            % withdrawing its 40 MW downward response and using 10 MW upward.
            m.bus = zeros(2,13); m.bus(:,11) = 1; m.bus(1,3) = 100;
            m.genDI = zeros(2,35); m.genND = zeros(0,35);
            m.genDI(:,2) = 90; m.genDI(:,9) = 100;
            m.genDI(:,27:28) = 1; m.genDI(:,8) = 1; m.genDI(:,26) = 1; m.genDI(:,29) = 10;
            m.genDI(:,30) = 90-50*scheduled;
            [out,~,~,~] = control(m,0,0,0,0,scheduled,1000,3,2,9,10,29,30,31,32,27,28);
            assert(max(abs(out.genDI(:,2)-50)) < 1e-7)
            out.genDI(2,:) = 0;
            headroom = sum(out.genDI(:,9)-out.genDI(:,2));
            recorded = sum(out.genDI(:,29));
            [~,dns,~,~] = control(out,0,0,0,0,scheduled,1000,3,2,9,10,29,30,31,32,27,28);
            expectedDNS = 0; % Withdraw 40 MW downward response, then activate 10 MW upward.
            row = row + 1;
            stageRows(row,:) = {option,scheduled,headroom,recorded,expectedDNS,dns,abs(dns-expectedDNS)<1e-7};
        end
    end
    stages = cell2table(stageRows,'VariableNames',{'Option','Scheduled','PhysicalHeadroomMW', ...
        'StoredUpwardReserveMW','ExpectedDNS_MW','ActualDNS_MW','MatchesPolicy'});
end

function restore(originalPath,scratch)
    path(originalPath)
    clear frequencyControlDiagnostic1 frequencyControlDiagnostic2 frequencyControlDiagnostic3
    if isfolder(scratch), rmdir(scratch,'s'); end
end
