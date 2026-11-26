classdef OLTCDiagnostics
% OLTCDiagnostics stores summary data for OLTC activity in AC CFS runs.
% The diagnostics use the OLTC branch columns that are already updated by
% the PF wrapper. They do not change tap decisions or any CFS logic.
%
% Inputs:
% mpc        MATPOWER/Cascades case structure
% runCell    cell array with one OLTC diagnostic structure per contingency
% hourCell   cell array with one OLTC diagnostic structure per simulated hour
%
% Outputs:
% init/hour/total  structures with aggregated OLTC diagnostic quantities
%
%% History of changes/modifications/upgrades
% When              % Who               % What
% 14.05.2026        B.Gjorgiev          Created with the help of Codex
% 15.05.2026        B.Gjorgiev          Added compact and detailed storage modes
% 15.05.2026        B.Gjorgiev          Added optional tap-move event log
% 15.05.2026        B.Gjorgiev          Added blocked tap-attempt event log

    %% Execute methods
    methods (Static)
        %% Check if OLTC diagnostics should be collected
        function collect = shouldCollect(data)
            mode = OLTCDiagnostics.mode(data);
            collect = ~strcmp(mode, 'off');

            if isstruct(data) && isfield(data, 'oltc') && ...
                    isfield(data.oltc, 'enable') && data.oltc.enable ~= 1
                collect = false;
            elseif isstruct(data) && isfield(data, 'enable') && data.enable ~= 1
                collect = false;
            end
        end

        %% Check if detailed tap-move event rows should be stored
        function collect = shouldCollectEvents(data)
            collect = OLTCDiagnostics.shouldCollect(data) && strcmp(OLTCDiagnostics.mode(data), 'detailed');
        end

        %% Return column indices for the OLTC tap-move event matrix
        function cols = eventColumns()
            cols = struct( ...
                'HOUR',            1, ...
                'CONTINGENCY',     2, ...
                'STAGE',           3, ...
                'OLTC_ITERATION',  4, ...
                'BRANCH',          5, ...
                'LOCAL_BRANCH',    6, ...
                'F_BUS',           7, ...
                'T_BUS',           8, ...
                'REG_BUS',         9, ...
                'HV_BUS',         10, ...
                'LV_BUS',         11, ...
                'F_KV',           12, ...
                'T_KV',           13, ...
                'REG_KV',         14, ...
                'HV_KV',          15, ...
                'LV_KV',          16, ...
                'F_VM',           17, ...
                'T_VM',           18, ...
                'REG_VM',         19, ...
                'HV_VM',          20, ...
                'LV_VM',          21, ...
                'V_SET',          22, ...
                'DEADBAND',       23, ...
                'DVDTAP',         24, ...
                'TAP_BEFORE',     25, ...
                'TAP_AFTER',      26, ...
                'MOVE',           27, ...
                'TAP_STEP',       28, ...
                'TAP_MIN',        29, ...
                'TAP_MAX',        30, ...
                'EQUAL_KV',       31);
        end

        %% Return the number of columns in the tap-move event matrix
        function n = nEventColumns()
            n = numel(fieldnames(OLTCDiagnostics.eventColumns()));
        end

        %% Combine previously stored events with events from this PF call
        function eventLog = combineEventLog(previousEvents, eventBlocks)
            eventBlocks = eventBlocks(~cellfun(@isempty, eventBlocks));
            if isempty(eventBlocks)
                eventLog = previousEvents;
            else
                eventLog = [previousEvents; vertcat(eventBlocks{:})];
            end
        end

        %% Create one diagnostic row for an OLTC tap movement
        function event = createTapEvent(mpc, branch, i, move, newTap, iteration)
            % The row is completed with hour, contingency, stage, and global
            % branch index later in cfsACrun, where island-to-system mapping
            % is available.
            cols = OLTCDiagnostics.eventColumns();
            event = zeros(1, OLTCDiagnostics.nEventColumns());
            fBus = branch(i, MPTool.brch.F_BUS);
            tBus = branch(i, MPTool.brch.T_BUS);
            regBus = branch(i, MPTool.brch.OLTC_REG_BUS);
            [fKv, fVm] = OLTCDiagnostics.busKvVm(mpc, fBus);
            [tKv, tVm] = OLTCDiagnostics.busKvVm(mpc, tBus);
            [regKv, regVm] = OLTCDiagnostics.busKvVm(mpc, regBus);

            if fKv >= tKv
                hvBus = fBus;  hvKv = fKv;  hvVm = fVm;
                lvBus = tBus;  lvKv = tKv;  lvVm = tVm;
            else
                hvBus = tBus;  hvKv = tKv;  hvVm = tVm;
                lvBus = fBus;  lvKv = fKv;  lvVm = fVm;
            end

            event(cols.OLTC_ITERATION) = iteration;
            event(cols.LOCAL_BRANCH)   = i;
            event(cols.F_BUS)          = fBus;
            event(cols.T_BUS)          = tBus;
            event(cols.REG_BUS)        = regBus;
            event(cols.HV_BUS)         = hvBus;
            event(cols.LV_BUS)         = lvBus;
            event(cols.F_KV)           = fKv;
            event(cols.T_KV)           = tKv;
            event(cols.REG_KV)         = regKv;
            event(cols.HV_KV)          = hvKv;
            event(cols.LV_KV)          = lvKv;
            event(cols.F_VM)           = fVm;
            event(cols.T_VM)           = tVm;
            event(cols.REG_VM)         = regVm;
            event(cols.HV_VM)          = hvVm;
            event(cols.LV_VM)          = lvVm;
            event(cols.V_SET)          = branch(i, MPTool.brch.OLTC_V_SET);
            event(cols.DEADBAND)       = branch(i, MPTool.brch.OLTC_DEADBAND);
            event(cols.DVDTAP)         = branch(i, MPTool.brch.OLTC_DVDTAP);
            event(cols.TAP_BEFORE)     = branch(i, MPTool.brch.TAP);
            event(cols.TAP_AFTER)      = newTap;
            event(cols.MOVE)           = move;
            event(cols.TAP_STEP)       = branch(i, MPTool.brch.OLTC_TAP_STEP);
            event(cols.TAP_MIN)        = branch(i, MPTool.brch.OLTC_TAP_MIN);
            event(cols.TAP_MAX)        = branch(i, MPTool.brch.OLTC_TAP_MAX);
            event(cols.EQUAL_KV)       = abs(fKv - tKv) <= 1e-6;
        end

        %% Return the selected OLTC diagnostics mode
        function mode = mode(data)
            mode = 'summary';
            if isstruct(data) && isfield(data, 'oltc') && isfield(data.oltc, 'diagnostics')
                mode = data.oltc.diagnostics;
            elseif isstruct(data) && isfield(data, 'diagnostics')
                mode = data.diagnostics;
            elseif ischar(data) || isstring(data)
                mode = data;
            end

            mode = lower(char(mode));
            if ~ismember(mode, {'off', 'summary', 'detailed'})
                mode = 'summary';
            end
        end

        %% Store OLTC initialization data for one simulated operating point
        function init = initialize(mpc)
            branch = mpc.branch;
            hasOltcCols = size(branch, 2) >= MPTool.brch.OLTC_LAST_MOVE;
            if hasOltcCols
                active = branch(:, MPTool.brch.OLTC_ENABLED) == 1;
                regBus = branch(active, MPTool.brch.OLTC_REG_BUS);
                regBus = unique(regBus(regBus > 0));
            else
                active = false(size(branch, 1), 1);
                regBus = [];
            end

            init.mode = OLTCDiagnostics.mode(mpc);
            init.enabled = isfield(mpc, 'oltc') && isfield(mpc.oltc, 'enable') && mpc.oltc.enable == 1;
            init.nBranch = size(branch, 1);
            init.nCandidate = sum(active);
            init.candidateBranch = find(active);
            init.nRegBus = numel(regBus);
            init.regBus = regBus;
            init.nProvided = OLTCDiagnostics.countProvided(mpc);
            init.weakProvided = OLTCDiagnostics.getOltcField(mpc, 'weakProvided');
            init.weakInferred = OLTCDiagnostics.getOltcField(mpc, 'weakInferred');
        end

        %% Create an empty diagnostic structure for one contingency run
        function run = newRun(nBranch, data)
            if nargin < 2
                data = 'summary';
            end
            if ~OLTCDiagnostics.shouldCollect(data)
                run = [];
                return
            end

            run.mode = OLTCDiagnostics.mode(data);
            run.tapMoves = 0;
            run.nMovedBranch = 0;
            run.movedBranch = [];
            run.branchTapMoves = zeros(nBranch, 1);
            run.stageTapMoves = zeros(0, 1);
            run.stagesWithTapMoves = [];
            if OLTCDiagnostics.shouldCollectEvents(data)
                run.tapEvents = zeros(0, OLTCDiagnostics.nEventColumns());
                run.blockedEvents = zeros(0, OLTCDiagnostics.nEventColumns());
            end
            if strcmp(run.mode, 'detailed')
                run.finalTapDelta = zeros(nBranch, 1);
            end
        end

        %% Record tap movements observed during one cascade stage
        function run = recordStage(run, stageCount, stageMoves)
            if isempty(run) || isempty(stageMoves)
                return
            end

            stageMoves(~isfinite(stageMoves) | stageMoves < 0) = 0;
            nMoves = sum(stageMoves);
            if numel(run.stageTapMoves) < stageCount
                run.stageTapMoves(stageCount, 1) = 0;
            end

            run.stageTapMoves(stageCount) = run.stageTapMoves(stageCount) + nMoves;
            run.branchTapMoves = run.branchTapMoves + stageMoves;
            run.tapMoves = run.tapMoves + nMoves;

            if nMoves > 0
                run.stagesWithTapMoves = unique([run.stagesWithTapMoves, stageCount]);
            end
        end

        %% Record OLTC tap-move events from one island and cascade stage
        function run = recordEvents(run, hour, contingency, stage, events, localToGlobal)
            run = OLTCDiagnostics.recordEventMatrix(run, 'tapEvents', hour, contingency, stage, events, localToGlobal);
        end

        %% Record blocked OLTC tap attempts from one island and cascade stage
        function run = recordBlockedEvents(run, hour, contingency, stage, events, localToGlobal)
            run = OLTCDiagnostics.recordEventMatrix(run, 'blockedEvents', hour, contingency, stage, events, localToGlobal);
        end

        %% Store final tap-position changes for one contingency run
        function run = finalizeRun(run, mpcInitial, mpcFinal)
            if isempty(run)
                return
            end

            if strcmp(run.mode, 'detailed')
                nBranch = size(mpcInitial.branch, 1);
                run.finalTapDelta = zeros(nBranch, 1);
                if size(mpcInitial.branch, 2) >= MPTool.brch.TAP && size(mpcFinal.branch, 2) >= MPTool.brch.TAP
                    run.finalTapDelta = mpcFinal.branch(:, MPTool.brch.TAP) - mpcInitial.branch(:, MPTool.brch.TAP);
                end
            end
            run.movedBranch = find(run.branchTapMoves > 0);
            run.nMovedBranch = numel(run.movedBranch);
        end

        %% Aggregate OLTC diagnostics for all contingencies in one hour
        function hour = aggregateRuns(init, runCell)
            mode = init.mode;
            if strcmp(mode, 'off')
                hour = [];
                return
            end

            nC = numel(runCell);
            nBranch = init.nBranch;
            hour.mode = mode;
            hour.init = init;
            hour.tapMoves = 0;
            hour.contingenciesWithTapMoves = 0;
            hour.branchTapMoves = zeros(nBranch, 1);
            hour.stageTapMoves = zeros(0, 1);
            hour.maxTapMovesPerContingency = 0;

            if strcmp(mode, 'detailed')
                hour.tapMovesByContingency = zeros(nC, 1);
                hour.finalTapDelta = zeros(nBranch, nC);
            end
            if OLTCDiagnostics.hasEventLog(runCell, 'tapEvents')
                hour.tapEvents = zeros(0, OLTCDiagnostics.nEventColumns());
                hour.eventColumns = OLTCDiagnostics.eventColumns();
            end
            if OLTCDiagnostics.hasEventLog(runCell, 'blockedEvents')
                hour.blockedEvents = zeros(0, OLTCDiagnostics.nEventColumns());
                hour.blockedEventColumns = OLTCDiagnostics.eventColumns();
            end

            for i = 1:nC
                run = runCell{i};
                if isempty(run)
                    continue
                end

                hour.tapMoves = hour.tapMoves + run.tapMoves;
                hour.branchTapMoves = hour.branchTapMoves + run.branchTapMoves;
                hour.maxTapMovesPerContingency = max(hour.maxTapMovesPerContingency, run.tapMoves);

                if strcmp(mode, 'detailed')
                    hour.tapMovesByContingency(i) = run.tapMoves;
                    hour.finalTapDelta(:, i) = run.finalTapDelta;
                end

                if run.tapMoves > 0
                    hour.contingenciesWithTapMoves = hour.contingenciesWithTapMoves + 1;
                end

                hour.stageTapMoves = OLTCDiagnostics.addStageMoves(hour.stageTapMoves, run.stageTapMoves);
                if isfield(hour, 'tapEvents') && isfield(run, 'tapEvents')
                    hour.tapEvents = [hour.tapEvents; run.tapEvents];
                end
                if isfield(hour, 'blockedEvents') && isfield(run, 'blockedEvents')
                    hour.blockedEvents = [hour.blockedEvents; run.blockedEvents];
                end
            end

            hour.movedBranch = find(hour.branchTapMoves > 0);
            hour.nMovedBranch = numel(hour.movedBranch);
            hour.stagesWithTapMoves = find(hour.stageTapMoves > 0);
            if isfield(hour, 'tapEvents')
                hour.nTapEvents = size(hour.tapEvents, 1);
            end
            if isfield(hour, 'blockedEvents')
                hour.nBlockedEvents = size(hour.blockedEvents, 1);
            end
        end

        %% Aggregate OLTC diagnostics across all simulated hours
        function total = aggregateHours(hourCell)
            hourCell = hourCell(~cellfun(@isempty, hourCell));
            if isempty(hourCell)
                total = [];
                return
            end

            nH = numel(hourCell);
            nBranch = hourCell{1}.init.nBranch;
            mode = hourCell{1}.mode;

            total.mode = mode;
            total.nCandidateByHour = zeros(nH, 1);
            total.nRegBusByHour = zeros(nH, 1);
            total.nProvidedByHour = zeros(nH, 1);
            total.nWeakProvidedByHour = zeros(nH, 1);
            total.nWeakInferredByHour = zeros(nH, 1);
            total.tapMovesByHour = zeros(nH, 1);
            total.contingenciesWithTapMovesByHour = zeros(nH, 1);
            total.maxTapMovesPerContingencyByHour = zeros(nH, 1);
            total.branchTapMoves = zeros(nBranch, 1);
            total.stageTapMoves = zeros(0, 1);
            total.candidateBranch = [];
            total.regBus = [];
            total.weakProvided = [];
            total.weakInferred = [];
            if OLTCDiagnostics.hasEventLog(hourCell, 'tapEvents')
                total.tapEvents = zeros(0, OLTCDiagnostics.nEventColumns());
                total.eventColumns = OLTCDiagnostics.eventColumns();
            end
            if OLTCDiagnostics.hasEventLog(hourCell, 'blockedEvents')
                total.blockedEvents = zeros(0, OLTCDiagnostics.nEventColumns());
                total.blockedEventColumns = OLTCDiagnostics.eventColumns();
            end

            for i = 1:nH
                hour = hourCell{i};
                total.nCandidateByHour(i) = hour.init.nCandidate;
                total.nRegBusByHour(i) = hour.init.nRegBus;
                total.nProvidedByHour(i) = hour.init.nProvided;
                total.nWeakProvidedByHour(i) = size(hour.init.weakProvided, 1);
                total.nWeakInferredByHour(i) = size(hour.init.weakInferred, 1);
                total.tapMovesByHour(i) = hour.tapMoves;
                total.contingenciesWithTapMovesByHour(i) = hour.contingenciesWithTapMoves;
                total.maxTapMovesPerContingencyByHour(i) = hour.maxTapMovesPerContingency;
                total.branchTapMoves = total.branchTapMoves + hour.branchTapMoves;
                total.stageTapMoves = OLTCDiagnostics.addStageMoves(total.stageTapMoves, hour.stageTapMoves);
                total.candidateBranch = unique([total.candidateBranch; hour.init.candidateBranch(:)]);
                total.regBus = unique([total.regBus; hour.init.regBus(:)]);
                total.weakProvided = OLTCDiagnostics.uniqueRows([total.weakProvided; hour.init.weakProvided]);
                total.weakInferred = OLTCDiagnostics.uniqueRows([total.weakInferred; hour.init.weakInferred]);
                if isfield(total, 'tapEvents') && isfield(hour, 'tapEvents')
                    total.tapEvents = [total.tapEvents; hour.tapEvents];
                end
                if isfield(total, 'blockedEvents') && isfield(hour, 'blockedEvents')
                    total.blockedEvents = [total.blockedEvents; hour.blockedEvents];
                end
            end

            total.nCandidate = numel(total.candidateBranch);
            total.nRegBus = numel(total.regBus);
            total.nProvided = max(total.nProvidedByHour);
            total.tapMoves = sum(total.tapMovesByHour);
            total.contingenciesWithTapMoves = sum(total.contingenciesWithTapMovesByHour);
            total.maxTapMovesPerContingency = max(total.maxTapMovesPerContingencyByHour);
            total.movedBranch = find(total.branchTapMoves > 0);
            total.nMovedBranch = numel(total.movedBranch);
            total.stagesWithTapMoves = find(total.stageTapMoves > 0);
            if isfield(total, 'tapEvents')
                total.nTapEvents = size(total.tapEvents, 1);
            end
            if isfield(total, 'blockedEvents')
                total.nBlockedEvents = size(total.blockedEvents, 1);
            end

            if strcmp(mode, 'detailed')
                total.byHour = hourCell;
            end
        end
    end

    methods (Static, Access=private)
        %% Count explicitly provided OLTC rows
        function nProvided = countProvided(mpc)
            nProvided = 0;
            if isfield(mpc, 'oltc') && isfield(mpc.oltc, 'providedMask')
                nProvided = sum(mpc.oltc.providedMask);
            end
        end

        %% Read an optional field from mpc.oltc
        function value = getOltcField(mpc, fieldName)
            value = [];
            if isfield(mpc, 'oltc') && isfield(mpc.oltc, fieldName)
                value = mpc.oltc.(fieldName);
            end
        end

        %% Record one event matrix after island-to-system branch mapping
        function run = recordEventMatrix(run, fieldName, hour, contingency, stage, events, localToGlobal)
            if isempty(run) || isempty(events) || ~isfield(run, fieldName)
                return
            end

            cols = OLTCDiagnostics.eventColumns();
            events(:, cols.HOUR) = hour;
            events(:, cols.CONTINGENCY) = contingency;
            events(:, cols.STAGE) = stage;

            localBranch = events(:, cols.LOCAL_BRANCH);
            valid = localBranch >= 1 & localBranch <= numel(localToGlobal);
            events(valid, cols.BRANCH) = localToGlobal(localBranch(valid));
            events(~valid, cols.BRANCH) = NaN;

            run.(fieldName) = [run.(fieldName); events];
        end

        %% Add stage-move vectors with different lengths
        function a = addStageMoves(a, b)
            if isempty(b)
                return
            end
            if numel(a) < numel(b)
                a(numel(b), 1) = 0;
            end
            a(1:numel(b)) = a(1:numel(b)) + b(:);
        end

        %% Return unique rows for optional diagnostic matrices
        function rows = uniqueRows(rows)
            if isempty(rows)
                return
            end
            rows = unique(rows, 'rows');
        end

        %% Read base-kV and voltage magnitude for one bus
        function [baseKv, vm] = busKvVm(mpc, busNo)
            [~, ~, ~, ~, BUS_I, ~, ~, ~, ~, ~, ~, VM, ~, BASE_KV] = idx_bus;
            baseKv = 0;
            vm = NaN;
            idx = find(mpc.bus(:, BUS_I) == busNo, 1);
            if isempty(idx)
                return
            end

            baseKv = mpc.bus(idx, BASE_KV);
            vm = mpc.bus(idx, VM);
        end

        %% Check whether any diagnostic structure contains event rows
        function hasLog = hasEventLog(dataCell, fieldName)
            if nargin < 2
                fieldName = 'tapEvents';
            end
            hasLog = false;
            for i = 1:numel(dataCell)
                item = dataCell{i};
                if isstruct(item) && isfield(item, fieldName)
                    hasLog = true;
                    return
                end
            end
        end
    end
end
