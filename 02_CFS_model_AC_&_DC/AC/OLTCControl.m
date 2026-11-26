classdef OLTCControl
% OLTCControl initializes and applies transformer tap voltage control.
% The class implements a quasi-static OLTC model around the AC PF:
% first solve the AC PF, then move eligible transformer taps by discrete
% steps if their regulated-bus voltages are outside the deadband, and
% rerun the PF according to the selected control mode.
%
% The code is intentionally kept outside the MATPOWER Newton-Raphson
% equations. MATPOWER is used only for PF solves and for the standard
% off-nominal transformer ratio model in the branch TAP column.
%
% The workflow does:
% 1) cfsAC calls initialize() once after the initial operating point is set.
% 2) MPTool.runPF calls runPF() during cascade AC PF calls if OLTC is enabled.
%
% Inputs:
% mpc        MATPOWER/Cascades case structure
% mpopt      MATPOWER power flow options
% cp         Cascades control parameter structure
%
% Outputs:
% mpc        updated MATPOWER/Cascades case structure
%
%% History of changes/modifications/upgrades
% When              % Who               % What
% 11.05.2026        B.Gjorgiev          Created with the help of Codex
% 13.05.2026        B.Gjorgiev          Extended comments and method descriptions
% 15.05.2026        B.Gjorgiev          Added optional HV-side tap blocking

    %% Execute methods
    methods (Static)
        %% Check if the PF wrapper should call the OLTC controller
        function enabled = isEnabled(mpc)
            % The wrapper is active only when both the global option and at
            % least one branch-level OLTC flag are enabled. This keeps the
            % default PF path unchanged when OLTC control is not requested.
            enabled = false;
            if ~isstruct(mpc) || ~isfield(mpc, "oltc") || ~isfield(mpc, "branch")
                return
            end
            if ~isfield(mpc.oltc, "enable") || mpc.oltc.enable ~= 1
                return
            end
            if size(mpc.branch, 2) < MPTool.brch.OLTC_ENABLED
                return
            end
            enabled = any(mpc.branch(:, MPTool.brch.OLTC_ENABLED) == 1);
        end

        %% Initialize OLTC data after the initial operating point is prepared
        function mpc = initialize(mpc, mpopt, cp)
            % Initialization fills missing branch columns, identifies OLTC
            % candidates, assigns regulated buses and voltage setpoints,
            % and estimates tap sensitivities around the solved pre-event
            % operating point. No tap movement is performed here.
            mpc = MPTool.ensureBranchColumns(mpc);
            opt = OLTCControl.options(cp);
            mpc.oltc = opt;
            if opt.enable ~= 1
                return
            end

            % Remember which OLTCs were explicitly provided by the input
            % data. They are treated more conservatively than inferred
            % candidates when finite-difference sensitivity is weak.
            providedMask = mpc.branch(:, MPTool.brch.OLTC_ENABLED) == 1;
            mpc.oltc.providedMask = providedMask;
            mpc.oltc.weakProvided = [];
            mpc.oltc.weakInferred = [];

            % Add defaults and infer missing candidate data from the branch
            % matrix. If no branch remains enabled, the PF wrapper will stay
            % on the normal MATPOWER path.
            mpc = OLTCControl.fillCandidateData(mpc, opt);
            if ~any(mpc.branch(:, MPTool.brch.OLTC_ENABLED) == 1)
                return
            end

            % Use a base PF solution as the local reference for setpoints
            % and finite-difference sensitivities. If the base PF fails,
            % leave the candidates marked but do not complete control data.
            baseResults = MPTool.runPFBase(mpc, mpopt);
            if ~baseResults.success
                return
            end

            mpc = OLTCControl.setRegulatedBuses(mpc, baseResults, opt, mpopt);
            mpc = OLTCControl.setVoltageSetpoints(mpc, baseResults, opt);
            mpc = OLTCControl.setSensitivities(mpc, baseResults, opt, mpopt, providedMask);
        end

        %% Run AC PF with optional iterative OLTC tap movement
        function results = runPF(mpc, varargin)
            % One iteration means:
            % 1) inspect the latest PF voltage solution
            % 2) move all eligible taps at most one discrete step
            % 3) rerun the PF if at least one tap moved
            %
            % This simultaneous-step rule avoids ordering dependence between
            % transformers inside the same PF call.
            opt = OLTCControl.options(mpc);
            maxSteps = OLTCControl.maxSteps(opt);
            maxPfCalls = OLTCControl.maxPfCalls(opt);
            maxSteps = min(maxSteps, maxPfCalls - 1);
            totalMoves = 0;
            collectEvents = OLTCDiagnostics.shouldCollectEvents(opt);
            previousEvents = [];
            if collectEvents && isfield(mpc, 'oltcEventLog')
                previousEvents = mpc.oltcEventLog;
            end
            previousBlockedEvents = [];
            if collectEvents && isfield(mpc, 'oltcBlockedLog')
                previousBlockedEvents = mpc.oltcBlockedLog;
            end
            eventBlocks = cell(max(maxSteps, 1), 1);

            % Always start with a normal AC PF. The first result is the
            % voltage state used by the OLTC deadband checks.
            results = MPTool.runPFBase(mpc, varargin{:});
            results.oltcStats.pfCalls = 1;
            results.oltcStats.iterations = 0;
            results.oltcStats.tapMoves = 0;
            results.oltcStats.blockedMoves = 0;
            results.oltcStats.maxPfCalls = maxPfCalls;
            if collectEvents
                results.oltcEventLog = previousEvents;
                results.oltcBlockedLog = previousBlockedEvents;
            end

            if maxSteps == 0 || ~results.success
                return
            end

            totalBlocked = 0;
            blockedBlocks = cell(max(maxSteps, 1), 1);
            for i = 1:maxSteps
                % Apply at most one tap step per enabled transformer.
                [results, nMoves, tapEvents, blockedEvents, nBlocked] = OLTCControl.applyTapStep(results, opt, collectEvents, i);
                totalMoves = totalMoves + nMoves;
                totalBlocked = totalBlocked + nBlocked;
                results.oltcStats.iterations = i;
                results.oltcStats.tapMoves = totalMoves;
                results.oltcStats.blockedMoves = totalBlocked;
                if collectEvents
                    eventBlocks{i} = tapEvents;
                    blockedBlocks{i} = blockedEvents;
                    results.oltcEventLog = OLTCDiagnostics.combineEventLog(previousEvents, eventBlocks(1:i));
                    results.oltcBlockedLog = OLTCDiagnostics.combineEventLog(previousBlockedEvents, blockedBlocks(1:i));
                end

                if nMoves == 0
                    break
                end

                results = MPTool.runPFBase(results, varargin{:});
                results.oltcStats.pfCalls = i + 1;
                results.oltcStats.iterations = i;
                results.oltcStats.tapMoves = totalMoves;
                results.oltcStats.blockedMoves = totalBlocked;
                if collectEvents
                    results.oltcEventLog = OLTCDiagnostics.combineEventLog(previousEvents, eventBlocks(1:i));
                    results.oltcBlockedLog = OLTCDiagnostics.combineEventLog(previousBlockedEvents, blockedBlocks(1:i));
                end

                % If a tap move drives the case to non-convergence, return
                % the failed MATPOWER result so the existing CFS correction
                % logic can handle it.
                if ~results.success
                    break
                end
            end
        end
    end

    methods (Static, Access=private)
        %% Create a complete OLTC option structure with defaults
        function opt = options(data)
            % Accept either the full cp/mpc structure containing .oltc or
            % the OLTC option structure itself. Missing fields are filled
            % here so all downstream methods can use one complete structure.
            opt.enable = 0;
            opt.mode = 'limited';
            opt.maxSteps = 2;
            opt.maxSettleSteps = 20;
            opt.maxPfCalls = Inf;
            opt.diagnostics = 'summary';
            opt.candidateMode = 'tap_nonunit';
            opt.regBusMode = 'lower_voltage';
            opt.vSetMode = 'initial_voltage';
            opt.useSensitivity = 1;
            opt.minAbsDvdTap = 1e-4;
            opt.disableWeakSensitivity = 1;
            opt.useFallbackSensitivity = 1;
            opt.strictProvidedSensitivity = 0;
            opt.blockLowHvRaise = 0;

            if isstruct(data) && isfield(data, "oltc")
                userOpt = data.oltc;
            elseif isstruct(data) && isfield(data, "enable")
                userOpt = data;
            else
                return
            end

            fields = fieldnames(opt);
            for i = 1:length(fields)
                if isfield(userOpt, fields{i})
                    opt.(fields{i}) = userOpt.(fields{i});
                end
            end
        end

        %% Determine the number of OLTC iterations
        function n = maxSteps(opt)
            % The mode controls how much delayed OLTC action is represented
            % inside one quasi-static AC PF call.
            mode = lower(char(opt.mode));
            switch mode
                case 'one_step'
                    n = 1;
                case 'limited'
                    n = max(0, opt.maxSteps);
                case 'settle'
                    n = max(0, opt.maxSettleSteps);
                otherwise
                    n = max(0, opt.maxSteps);
            end
        end

        %% Determine the PF-call cap for one OLTC wrapper call
        function n = maxPfCalls(opt)
            % The first PF call is always needed to observe voltages.
            % Additional calls are allowed only after tap movements. This
            % guard bounds OLTC cost independently of the selected mode.
            n = opt.maxPfCalls;
            if isempty(n) || isnan(n) || n < 1
                n = 1;
            end

            if isinf(n)
                return
            end
            n = floor(n);
        end

        %% Fill candidate OLTC branches and typical engineering values
        function mpc = fillCandidateData(mpc, opt)
            % Candidate selection only decides which branches may be
            % controlled. Branches may still be filtered later if their
            % voltage sensitivity is too weak or unusable.
            tv = typicalValues.oltcValues();
            idx = OLTCControl.candidateMask(mpc, opt);
            branch = mpc.branch;

            % MATPOWER interprets TAP = 0 as a line or nominal transformer.
            % Controlled transformers need an explicit tap ratio for updates.
            branch(idx, MPTool.brch.OLTC_ENABLED) = 1;
            branch(idx & branch(:, MPTool.brch.TAP) == 0, MPTool.brch.TAP) = 1;

            % Fill missing engineering values only for active candidates.
            % Transformer-specific input data are preserved when provided.
            branch(idx & branch(:, MPTool.brch.OLTC_DEADBAND) <= 0, MPTool.brch.OLTC_DEADBAND) = tv.deadband;
            branch(idx & branch(:, MPTool.brch.OLTC_TAP_STEP) <= 0, MPTool.brch.OLTC_TAP_STEP) = tv.tapStep;
            branch(idx & branch(:, MPTool.brch.OLTC_TAP_MIN) <= 0, MPTool.brch.OLTC_TAP_MIN) = tv.tapMin;
            branch(idx & branch(:, MPTool.brch.OLTC_TAP_MAX) <= 0, MPTool.brch.OLTC_TAP_MAX) = tv.tapMax;

            % If the current tap lies outside the default range, expand the
            % corresponding limit to include the existing operating point.
            tap = branch(:, MPTool.brch.TAP);
            branch(idx & tap < branch(:, MPTool.brch.OLTC_TAP_MIN), MPTool.brch.OLTC_TAP_MIN) = tap(idx & tap < branch(:, MPTool.brch.OLTC_TAP_MIN));
            branch(idx & tap > branch(:, MPTool.brch.OLTC_TAP_MAX), MPTool.brch.OLTC_TAP_MAX) = tap(idx & tap > branch(:, MPTool.brch.OLTC_TAP_MAX));

            % Reset movement counters at the beginning of one prepared CFS
            % operating point.
            branch(idx, MPTool.brch.OLTC_TAP_MOVES) = 0;
            branch(idx, MPTool.brch.OLTC_LAST_MOVE) = 0;
            mpc.branch = branch;
        end

        %% Identify controlled transformer candidates
        function idx = candidateMask(mpc, opt)
            % Public test systems often do not distinguish fixed off-nominal
            % ratios from true OLTCs. The modes below allow conservative or
            % broader candidate inference while preserving explicitly
            % provided OLTC_ENABLED flags.
            [~, ~, ~, ~, BUS_I, ~, ~, ~, ~, ~, ~, ~, ~, BASE_KV] = idx_bus;
            branch = mpc.branch;
            isAc = ~MPTool.getBranchType(branch);
            inService = branch(:, MPTool.brch.BR_STATUS) == 1;
            tap = branch(:, MPTool.brch.TAP);
            nonUnitTap = tap > 0 & abs(tap - 1) > 1e-6;

            % Base-kV difference is used only as a transformer-like indicator.
            % It does not prove that the transformer has an on-load tap changer.
            [~, fIdx] = ismember(branch(:, MPTool.brch.F_BUS), mpc.bus(:, BUS_I));
            [~, tIdx] = ismember(branch(:, MPTool.brch.T_BUS), mpc.bus(:, BUS_I));
            fKv = zeros(size(fIdx));
            tKv = zeros(size(tIdx));
            fKv(fIdx > 0) = mpc.bus(fIdx(fIdx > 0), BASE_KV);
            tKv(tIdx > 0) = mpc.bus(tIdx(tIdx > 0), BASE_KV);
            diffBaseKv = fKv > 0 & tKv > 0 & abs(fKv - tKv) > 1e-6;

            provided = branch(:, MPTool.brch.OLTC_ENABLED) == 1;
            mode = lower(char(opt.candidateMode));
            switch mode
                case 'provided_columns'
                    idx = provided;
                case 'diff_basekv'
                    idx = provided | diffBaseKv;
                case 'tap_nonunit_and_diff_basekv'
                    idx = provided | (nonUnitTap & diffBaseKv);
                otherwise
                    idx = provided | nonUnitTap;
            end
            idx = idx & isAc & inService;
        end

        %% Set the regulated bus for each controlled branch
        function mpc = setRegulatedBuses(mpc, baseResults, opt, mpopt)
            % If the input data already defines OLTC_REG_BUS, use it.
            % Otherwise infer it either from voltage level or by comparing
            % endpoint voltage response to a small tap perturbation.
            idx = find(mpc.branch(:, MPTool.brch.OLTC_ENABLED) == 1);
            for k = 1:length(idx)
                i = idx(k);
                if mpc.branch(i, MPTool.brch.OLTC_REG_BUS) ~= 0
                    continue
                end

                if strcmpi(char(opt.regBusMode), 'sensitivity')
                    mpc.branch(i, MPTool.brch.OLTC_REG_BUS) = OLTCControl.sensitivityRegBus(mpc, baseResults, i, mpopt);
                else
                    mpc.branch(i, MPTool.brch.OLTC_REG_BUS) = OLTCControl.lowerVoltageBus(mpc, i);
                end
            end
        end

        %% Set the target voltage for each controlled branch
        function mpc = setVoltageSetpoints(mpc, baseResults, opt)
            % The default target is the pre-contingency regulated-bus
            % voltage. This avoids artificial tap movement in the base case
            % when no explicit setpoint data are available.
            idx = find(mpc.branch(:, MPTool.brch.OLTC_ENABLED) == 1);
            for k = 1:length(idx)
                i = idx(k);
                if strcmpi(char(opt.vSetMode), 'branch_column') && mpc.branch(i, MPTool.brch.OLTC_V_SET) > 0
                    continue
                elseif strcmpi(char(opt.vSetMode), 'fixed_1pu')
                    mpc.branch(i, MPTool.brch.OLTC_V_SET) = 1;
                else
                    regBus = mpc.branch(i, MPTool.brch.OLTC_REG_BUS);
                    mpc.branch(i, MPTool.brch.OLTC_V_SET) = OLTCControl.busVoltage(baseResults, regBus);
                end
            end
        end

        %% Estimate local voltage sensitivity to tap movement
        function mpc = setSensitivities(mpc, baseResults, opt, mpopt, providedMask)
            % OLTC_DVDTAP defines the tap movement direction. Provided
            % values are used first; missing values are estimated by finite
            % difference when requested. The fallback sign convention is
            % used only when no usable direction is otherwise available.
            idx = find(mpc.branch(:, MPTool.brch.OLTC_ENABLED) == 1);
            for k = 1:length(idx)
                i = idx(k);
                isProvided = providedMask(i);
                dVdTap = mpc.branch(i, MPTool.brch.OLTC_DVDTAP);
                sensitivityFound = OLTCControl.hasTapDirection(dVdTap);
                weakHandled = false;

                % Estimate missing direction around the solved initial
                % operating point. This avoids relying on a universal TAP
                % sign convention across transformer orientations.
                if ~sensitivityFound && opt.useSensitivity == 1
                    [dVdTap, sensitivityFound] = OLTCControl.finiteDifferenceSensitivity(mpc, baseResults, i, mpopt);
                end

                % Near-zero sensitivity means the inferred local voltage
                % controller is ineffective in this operating point. Inferred
                % candidates are disabled by default; provided OLTCs are only
                % disabled when strictProvidedSensitivity is enabled.
                if sensitivityFound && abs(dVdTap) < opt.minAbsDvdTap
                    mpc.branch(i, MPTool.brch.OLTC_DVDTAP) = dVdTap;
                    [mpc, disabled] = OLTCControl.handleWeakCandidate(mpc, i, opt, isProvided, dVdTap);
                    weakHandled = true;
                    if disabled
                        continue
                    end
                end

                % If the finite-difference attempt failed, or if a kept weak
                % candidate has exactly zero direction, use the configured
                % side-based fallback if allowed.
                if (~sensitivityFound || dVdTap == 0) && opt.useFallbackSensitivity == 1
                    dVdTap = OLTCControl.fallbackSensitivity(mpc, i);
                    sensitivityFound = true;
                end

                % Store the final direction or diagnostic weak value.
                if ~sensitivityFound || ~OLTCControl.hasTapDirection(dVdTap)
                    mpc.branch(i, MPTool.brch.OLTC_DVDTAP) = dVdTap;
                    if ~weakHandled
                        [mpc, ~] = OLTCControl.handleWeakCandidate(mpc, i, opt, isProvided, dVdTap);
                    end
                else
                    mpc.branch(i, MPTool.brch.OLTC_DVDTAP) = dVdTap;
                end
            end
        end

        %% Flag or disable a candidate if the tap has no usable voltage response
        function [mpc, disabled] = handleWeakCandidate(mpc, i, opt, isProvided, dVdTap)
            % Diagnostics are kept even when the candidate is disabled so
            % the initialization decision can be inspected after the run.
            mpc = OLTCControl.flagWeakCandidate(mpc, i, isProvided, dVdTap);

            disabled = OLTCControl.shouldDisableWeakCandidate(opt, isProvided);
            if disabled
                mpc.branch(i, MPTool.brch.OLTC_ENABLED) = 0;
            end
        end

        %% Decide whether a weak candidate is filtered from active control
        function disabled = shouldDisableWeakCandidate(opt, isProvided)
            if isProvided
                disabled = opt.disableWeakSensitivity == 1 && opt.strictProvidedSensitivity == 1;
            else
                disabled = opt.disableWeakSensitivity == 1;
            end
        end

        %% Store weak sensitivity diagnostics
        function mpc = flagWeakCandidate(mpc, i, isProvided, dVdTap)
            % Each diagnostic row is [branchIndex, dVdTap].
            entry = [i, dVdTap];
            if isProvided
                mpc.oltc.weakProvided = [mpc.oltc.weakProvided; entry];
            else
                mpc.oltc.weakInferred = [mpc.oltc.weakInferred; entry];
            end
        end

        %% Apply one simultaneous tap step to all branches outside deadband
        function [mpc, nMoves, tapEvents, blockedEvents, nBlocked] = applyTapStep(mpc, opt, collectEvents, iteration)
            % The deadband is interpreted as a half-band:
            % abs(Vset - Vreg) <= deadband means no tap movement.
            if nargin < 2,  opt = OLTCControl.options(mpc);  end
            if nargin < 3,  collectEvents = false;  end
            if nargin < 4,  iteration = 0;  end
            nMoves = 0;
            nBlocked = 0;
            branch = mpc.branch;
            idx = find(branch(:, MPTool.brch.OLTC_ENABLED) == 1 & branch(:, MPTool.brch.BR_STATUS) == 1);
            if collectEvents
                tapEvents = zeros(numel(idx), OLTCDiagnostics.nEventColumns());
                blockedEvents = zeros(numel(idx), OLTCDiagnostics.nEventColumns());
            else
                tapEvents = zeros(0, OLTCDiagnostics.nEventColumns());
                blockedEvents = zeros(0, OLTCDiagnostics.nEventColumns());
            end
            nEvents = 0;

            % LAST_MOVE is local to the current tap-step attempt.
            branch(:, MPTool.brch.OLTC_LAST_MOVE) = 0;

            for k = 1:length(idx)
                i = idx(k);
                regBus = branch(i, MPTool.brch.OLTC_REG_BUS);
                vSet = branch(i, MPTool.brch.OLTC_V_SET);
                deadband = branch(i, MPTool.brch.OLTC_DEADBAND);
                dVdTap = branch(i, MPTool.brch.OLTC_DVDTAP);

                % Skip incomplete or unusable control records. This keeps
                % partially initialized cases robust after islanding.
                if regBus == 0 || vSet == 0 || deadband <= 0 || ~OLTCControl.hasTapDirection(dVdTap)
                    continue
                end

                vReg = OLTCControl.busVoltage(mpc, regBus);
                vError = vSet - vReg;
                if isnan(vReg) || abs(vError) <= deadband
                    continue
                end

                % Positive dVdTap means increasing TAP raises Vreg; negative
                % dVdTap means increasing TAP lowers Vreg.
                move = sign(vError * dVdTap);
                if move == 0
                    continue
                end
                tapStep = branch(i, MPTool.brch.OLTC_TAP_STEP);
                tapMin = branch(i, MPTool.brch.OLTC_TAP_MIN);
                tapMax = branch(i, MPTool.brch.OLTC_TAP_MAX);
                tap = branch(i, MPTool.brch.TAP);

                % Enforce mechanical tap limits and ignore saturated taps.
                newTap = min(max(tap + move * tapStep, tapMin), tapMax);
                if abs(newTap - tap) <= 1e-10
                    continue
                end

                % Optional blocking represents LTC behavior under a weak
                % source: a voltage-raising tap move is withheld if the
                % high-voltage side is already below its threshold.
                if OLTCControl.blockedByLowHv(mpc, branch, i, opt, vError, deadband)
                    nBlocked = nBlocked + 1;
                    if collectEvents
                        blockedEvents(nBlocked, :) = OLTCDiagnostics.createTapEvent(mpc, branch, i, move, newTap, iteration);
                    end
                    continue
                end

                if collectEvents
                    nEvents = nEvents + 1;
                    tapEvents(nEvents, :) = OLTCDiagnostics.createTapEvent(mpc, branch, i, move, newTap, iteration);
                end
                branch(i, MPTool.brch.TAP) = newTap;
                branch(i, MPTool.brch.OLTC_TAP_MOVES) = branch(i, MPTool.brch.OLTC_TAP_MOVES) + 1;
                branch(i, MPTool.brch.OLTC_LAST_MOVE) = move;
                nMoves = nMoves + 1;
            end
            if collectEvents
                tapEvents = tapEvents(1:nEvents, :);
                blockedEvents = blockedEvents(1:nBlocked, :);
            end
            mpc.branch = branch;
        end

        %% Check if a voltage-raising tap move should be blocked
        function blocked = blockedByLowHv(mpc, branch, i, opt, vError, deadband)
            % This optional rule is intentionally narrow. It only blocks tap
            % moves requested to raise the regulated-side voltage.
            blocked = false;
            if opt.blockLowHvRaise ~= 1 || vError <= deadband
                return
            end

            [~, hvVm, hvThreshold] = OLTCControl.hvSideState(mpc, branch, i);
            if isnan(hvVm) || isnan(hvThreshold)
                return
            end
            blocked = hvVm < hvThreshold;
        end

        %% Return HV-side bus, voltage, and blocking threshold
        function [hvBus, hvVm, hvThreshold] = hvSideState(mpc, branch, i)
            [~, ~, ~, ~, BUS_I, ~, ~, ~, ~, ~, ~, VM, ~, BASE_KV, ~, ~, VMIN] = idx_bus;
            fBus = branch(i, MPTool.brch.F_BUS);
            tBus = branch(i, MPTool.brch.T_BUS);
            fIdx = find(mpc.bus(:, BUS_I) == fBus, 1);
            tIdx = find(mpc.bus(:, BUS_I) == tBus, 1);

            fKv = 0;  tKv = 0;
            if ~isempty(fIdx),  fKv = mpc.bus(fIdx, BASE_KV);  end
            if ~isempty(tIdx),  tKv = mpc.bus(tIdx, BASE_KV);  end

            if fKv >= tKv
                hvBus = fBus;
                hvIdx = fIdx;
            else
                hvBus = tBus;
                hvIdx = tIdx;
            end

            hvVm = NaN;
            hvThreshold = NaN;
            if isempty(hvIdx)
                return
            end

            hvVm = mpc.bus(hvIdx, VM);
            hvThreshold = OLTCControl.validBlockingThreshold(mpc.bus(hvIdx, VMIN));
        end

        %% Validate a voltage threshold used for tap blocking
        function threshold = validBlockingThreshold(value)
            threshold = NaN;
            if isempty(value) || ~isnumeric(value) || ~isscalar(value) || ~isfinite(value) || value <= 0
                return
            end
            threshold = value;
        end

        %% Check whether dV/dTap can define a tap-move direction
        function tf = hasTapDirection(dVdTap)
            % The magnitude threshold is handled during initialization.
            % During control, any finite nonzero value provides a direction.
            tf = isfinite(dVdTap) && dVdTap ~= 0;
        end

        %% Select lower-voltage endpoint; use T_BUS for equal/unknown voltage
        function regBus = lowerVoltageBus(mpc, i)
            % This is the default inference rule when regulated-side data
            % are unavailable. If voltage levels are equal or missing, T_BUS
            % is used as a stable convention.
            [~, ~, ~, ~, BUS_I, ~, ~, ~, ~, ~, ~, ~, ~, BASE_KV] = idx_bus;
            fBus = mpc.branch(i, MPTool.brch.F_BUS);
            tBus = mpc.branch(i, MPTool.brch.T_BUS);
            fIdx = find(mpc.bus(:, BUS_I) == fBus, 1);
            tIdx = find(mpc.bus(:, BUS_I) == tBus, 1);

            if isempty(fIdx) || isempty(tIdx)
                regBus = tBus;
                return
            end

            if mpc.bus(fIdx, BASE_KV) > 0 && mpc.bus(tIdx, BASE_KV) > 0 && mpc.bus(fIdx, BASE_KV) < mpc.bus(tIdx, BASE_KV)
                regBus = fBus;
            else
                regBus = tBus;
            end
        end

        %% Select endpoint with stronger voltage response to a small tap move
        function regBus = sensitivityRegBus(mpc, baseResults, i, mpopt)
            % This optional rule is useful for testing, but it requires one
            % extra PF solve per candidate. If the perturbation fails, the
            % lower-voltage endpoint rule is used.
            fBus = mpc.branch(i, MPTool.brch.F_BUS);
            tBus = mpc.branch(i, MPTool.brch.T_BUS);
            dTap = OLTCControl.perturbationStep(mpc, i);
            if dTap == 0
                regBus = OLTCControl.lowerVoltageBus(mpc, i);
                return
            end

            trial = mpc;
            trial.branch(i, MPTool.brch.TAP) = trial.branch(i, MPTool.brch.TAP) + dTap;
            trialResults = MPTool.runPFBase(trial, mpopt);
            if ~trialResults.success
                regBus = OLTCControl.lowerVoltageBus(mpc, i);
                return
            end

            fResp = abs(OLTCControl.busVoltage(trialResults, fBus) - OLTCControl.busVoltage(baseResults, fBus));
            tResp = abs(OLTCControl.busVoltage(trialResults, tBus) - OLTCControl.busVoltage(baseResults, tBus));
            if fResp > tResp
                regBus = fBus;
            else
                regBus = tBus;
            end
        end

        %% Calculate dV/dTap by finite difference at the regulated bus
        function [dVdTap, success] = finiteDifferenceSensitivity(mpc, baseResults, i, mpopt)
            % The perturbation uses one discrete tap step if it is feasible.
            % The returned sensitivity has units p.u. voltage per p.u. TAP.
            dVdTap = 0;
            success = false;
            regBus = mpc.branch(i, MPTool.brch.OLTC_REG_BUS);
            dTap = OLTCControl.perturbationStep(mpc, i);
            if dTap == 0 || regBus == 0
                return
            end

            trial = mpc;
            trial.branch(i, MPTool.brch.TAP) = trial.branch(i, MPTool.brch.TAP) + dTap;
            trialResults = MPTool.runPFBase(trial, mpopt);
            if ~trialResults.success
                return
            end

            v0 = OLTCControl.busVoltage(baseResults, regBus);
            v1 = OLTCControl.busVoltage(trialResults, regBus);
            if isnan(v0) || isnan(v1)
                return
            end
            dVdTap = (v1 - v0) / dTap;
            success = true;
        end

        %% Choose a feasible tap perturbation direction
        function dTap = perturbationStep(mpc, i)
            % Prefer a positive perturbation. If the current tap is already
            % at the upper limit, try one negative step instead.
            step = mpc.branch(i, MPTool.brch.OLTC_TAP_STEP);
            tap = mpc.branch(i, MPTool.brch.TAP);
            tapMin = mpc.branch(i, MPTool.brch.OLTC_TAP_MIN);
            tapMax = mpc.branch(i, MPTool.brch.OLTC_TAP_MAX);

            dTap = 0;
            if step <= 0
                return
            elseif tap + step <= tapMax
                dTap = step;
            elseif tap - step >= tapMin
                dTap = -step;
            end
        end

        %% Last-resort sensitivity convention when finite difference fails
        function dVdTap = fallbackSensitivity(mpc, i)
            % This is only a direction convention. It should not be treated
            % as a calibrated sensitivity magnitude.
            regBus = mpc.branch(i, MPTool.brch.OLTC_REG_BUS);
            if regBus == mpc.branch(i, MPTool.brch.F_BUS)
                dVdTap = 1;
            else
                dVdTap = -1;
            end
        end

        %% Return bus voltage magnitude from an mpc/results structure
        function v = busVoltage(mpc, busNo)
            % Inputs use external bus numbers, so look up the BUS_I row.
            [~, ~, ~, ~, BUS_I, ~, ~, ~, ~, ~, ~, VM] = idx_bus;
            idx = find(mpc.bus(:, BUS_I) == busNo, 1);
            if isempty(idx)
                v = NaN;
            else
                v = mpc.bus(idx, VM);
            end
        end
    end
end
