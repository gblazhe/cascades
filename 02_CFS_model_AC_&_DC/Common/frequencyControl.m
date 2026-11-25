function [ mpcIsland, dns, powerShift, blackout ] = frequencyControl( ...
    mpcIsland, netImportMZ, aLosses, dns, powerShift, reservIn, FC, PD, PG, PMAX, PMIN, ...
    R1_POS, R1_NEG, R2_POS, R2_NEG, RUP, RDO, frequency )
% FREQUENCYCONTROL performs frequency control (FC)
%==========================================================================
% Control 1: if reserve procurement is available
% This function is used to restore the load/generation balance in the
% system.
% 1) shed load when there is potential of frequency instability due to
% large power imbalance
% 2) use secondary before tertiary, with ramp-rate participation weights
% and the supplied reserve capacities as limits.
% 3) If MW are still missing, reduce exports at original single-bus zones
% in proportion to their current exports, then curtail local demand.

%==========================================================================
% Control 2: if reserve procurement is NOT available
% 1) If there is more load than the generation, generators will
% increase generation using ramp-rate weights, limited by physical headroom.
% A unit at its limit stops participating; remaining response is redistributed.
% A remaining deficit follows the same export and demand curtailment order.
% 2) Reduce surplus generation using the selected option below. Count
% operating pumps as demand when determining how much import to retain.

%==========================================================================

% Inputs:
% mpcIsland         the mpc data structure of the current island
% netImportMZ       scheduled net imports from other control zones
% aLosses           the active power losses in the grid
% dns               the dns (initial value)
% powerShift        the amount of power used/shifted due to FC (initial value)
% reservIn          the reserve type - which sets the control strategy
% FC                external MW/Hz coefficient or bounded local droop curve
% frequency         optional [bus identifier, common AC-area frequency drop]

% Outputs:          
% mpcIsland         the updated mpc data structure of the current island
% dns               the dns, after the FC
% powerShift        the amount of power used/shifted due to FC (after FC)
% blackout          the state of the island (0 no blackout, 1 blackout)

%% History of changes/modifications/upgrades
% When              % Who                     % What
% 00.00.2018        B.Gjorgiev / B.Li         Created
% 15.05.2021        A.Stankovski              Updated: Inclusion of initial power deviation (control zones)
% 13.11.2025        B.Gjorgiev                Updated: Small updates, without functional difference in code operation
% 30.11.2025        B.Gjorgiev                Updated: Option 3 improved. The identification of import/export nodes identified correctly.
% 22.10.2026        B.Gjorgiev                Used emergency headroom and retained unused procured reserves (assisted by Codex, Astra 6.0)
% 26.10.2026        B.Gjorgiev                Prevented duplicate upward reserves after excess generation (assisted by Codex, Astra 6.0)
% 14.11.2026        B.Gjorgiev                Corrected all reduction options, balances and reserve carryover (assisted by Codex, Astra 6.0)
% 16.11.2026        B.Gjorgiev                Used AC-area frequency for emergency capability (assisted by Codex, Astra 6.0)
% 17.11.2026        B.Gjorgiev                Included negative-demand injections in surplus reduction (assisted by Codex, Astra 6.0)
% 25.11.2026        Codex                     Reduced exports before local shedding and retained operating pumps during a surplus.

    %% Flags
    % Select the procedure for reducing generation during a surplus.
    reduceGenOption = 1;
    % Option 1: scheduled secondary, then tertiary. If insufficient or no
    % schedule applies, use physical turndown and minimum-output shutdowns.
    % Option 2: physical turndown to minimum output, then unit shutdowns.
    % Options 1/2 allocate continuous changes using ramp-rate weights.
    % Option 3: reduce toward zero using Pmax weights, redistributing any
    % reduction that would make a unit negative. Minimum output is ignored.
    % Ramp rates are participation weights; no response time is simulated.
    % Storage already charging continues to absorb power during a surplus.

    %% Initiate
    [ACTIVE, ~] = idxControlState;
    [mpcIsland.genDI,cancelUp,cancelDown] = updateReserveState(mpcIsland.genDI);
    mpcIsland.genND = updateReserveState(mpcIsland.genND);
    Pload = mpcIsland.bus(:,PD);
    if ~isempty(mpcIsland.genDI)
        Pdi       = mpcIsland.genDI(:,PG);
        PgenUpper = mpcIsland.genDI(:,PMAX);
        PgenLower = mpcIsland.genDI(:,PMIN);
        P_one_pos = mpcIsland.genDI(:,R1_POS);
        P_one_neg = mpcIsland.genDI(:,R1_NEG);
        P_two_pos = mpcIsland.genDI(:,R2_POS);
        P_two_neg = mpcIsland.genDI(:,R2_NEG);
        rampUp    = mpcIsland.genDI(:,RUP);
        rampDown  = mpcIsland.genDI(:,RDO);
        offline = mpcIsland.genDI(:,8)<=0;
        PgenUpper(offline) = 0;
        PgenLower(offline) = 0;
        rampUp(offline) = 0;
        rampDown(offline) = 0;
    else
        Pdi = 0; PgenUpper = 0; PgenLower = 0;
        P_one_pos = 0; P_one_neg = 0; P_two_pos = 0; P_two_neg = 0;
        rampUp = 0; rampDown = 0;
        cancelUp = 0; cancelDown = 0;
    end
    if ~isempty(mpcIsland.genND)
        Pnd = mpcIsland.genND(:,PG);
    else
        Pnd = 0;
    end
    Pdi_new = Pdi;
    Pnd_new = Pnd;
    % Negative PD is an injection. Positive PD is an export only at a bus
    % identified on the original network, before zones split or merge.
    busImport = Pload < 0;
    if isfield(mpcIsland,'singleBusZoneBuses')
        busImport = busImport | ismember(mpcIsland.bus(:,1),mpcIsland.singleBusZoneBuses);
    end
    netImportSZ = Pload(busImport);
    Pload_consump = Pload(~busImport);

    % Singleton zones represent external exchange nodes in this model.
    % SZ exchange is positive for exports; MZ exchange is positive for imports.
    generationTarget = sum(Pload) + aLosses - netImportMZ;
    Pdelta = generationTarget - sum(Pdi) - sum(Pnd);
    % Positive Fdelta denotes a frequency drop.
    if nargin < 18 || isempty(frequency)
        Fdelta = frequencyDeviation(Pdelta,FC);
        emergency = repmat(abs(Fdelta)>=0.2,size(Pdi));
    else
        [~,rows] = ismember(mpcIsland.genDI(:,1),frequency(:,1));
        emergency = abs(frequency(rows,2))>=0.2;
        if isempty(mpcIsland.genDI), emergency = false; end
    end
    % Retain the emergency policy: at |Fdelta| >= 200 mHz, physical
    % capability is available beyond procurement. This is a steady-state
    % approximation, not an assumption of instantaneous product delivery.
    useSchedule = reservIn == 1 && ~all(emergency);

    %% Restore the power balance
    if Pdelta > 0
        headroom = max(PgenUpper-Pdi,0);
        if useSchedule
            % Procurement cannot exceed the remaining physical headroom.
            one = min(cancelUp+max(P_one_pos,0),headroom);
            two = min(max(P_two_pos,0),max(headroom-one,0));
            % A control zone may span areas linked only by HVDC. Emergency
            % capability is available only at units in the affected area.
            one(emergency) = headroom(emergency); two(emergency) = 0;
            change = distributeReserves(one,min(Pdelta,sum(one)),rampUp);
            remaining = max(Pdelta-sum(change),0);
            change = change + distributeReserves(two,min(remaining,sum(two)),rampUp);
        else
            % Refresh physical availability on every call, including after
            % earlier reductions below the emergency threshold.
            change = distributeReserves(headroom,min(Pdelta,sum(headroom)),rampUp);
        end
        Pdi_new = Pdi + change;
        shortfall = max(Pdelta-sum(change),0);
        exports = max(netImportSZ,0);
        totalExport = sum(exports);
        exportCut = min(shortfall,totalExport);
        if exportCut > 0
            netImportSZ = netImportSZ - (exportCut/totalExport)*exports;
            shortfall = shortfall - exportCut;
        end
        positiveLoad = max(Pload_consump,0);
        shed = min(shortfall,sum(positiveLoad));
        if shed > 0
            Pload_consump = Pload_consump - shed*positiveLoad/sum(positiveLoad);
            dns = dns + shed;
        end

    elseif Pdelta < 0
        % Negative PG is charging load. Dispatch only the generating MW.
        chargingDI = min(Pdi,0);
        chargingND = min(Pnd,0);
        generationTarget = generationTarget - sum(chargingDI) - sum(chargingND);
        Pdi_new = max(Pdi,0);
        Pnd_new = max(Pnd,0);
        generatingMax = PgenUpper;
        generatingMax(Pdi<0) = 0;
        if generationTarget <= 0
            % All local generation is surplus. Reduce only importing
            % external nodes; exports and actual demand retain their signs.
            Pdi_new(:) = 0;
            Pnd_new(:) = 0;
            importing = netImportSZ < 0;
            imports = -sum(netImportSZ(importing));
            reduction = min(-generationTarget,imports);
            if reduction > 0
                netImportSZ(importing) = netImportSZ(importing) ...
                    - reduction*netImportSZ(importing)/imports;
            end
            % The zonal wrapper must reduce this scheduled import. A normal
            % outcome here would report an unsatisfied power balance as solved.
            if generationTarget + reduction < -1e-7
                error('Cascades:UnresolvedImportSurplus', ...
                    ['Local generation is zero; %.6g MW of surplus remains. ' ...
                     'The zonal controller must reduce scheduled imports.'], ...
                    -generationTarget-reduction)
            end
        elseif sum(Pnd_new) >= generationTarget
            % Curtail non-dispatchable generation only after dispatchable
            % generation reaches zero. Losses and exchanges remain included.
            Pdi_new(:) = 0;
            Pnd_new = Pnd_new*generationTarget/sum(Pnd_new);
        else
            reduction = -Pdelta;
            if reduceGenOption == 1
                if useSchedule
                    turndown = max(Pdi_new-max(PgenLower,0),0);
                    one = min(cancelDown+max(P_one_neg,0),turndown);
                    two = min(max(P_two_neg,0),max(turndown-one,0));
                    one(emergency) = turndown(emergency); two(emergency) = 0;
                    change = distributeReserves(one,min(reduction,sum(one)),rampDown);
                    remaining = max(reduction-sum(change),0);
                    change = change + distributeReserves(two,min(remaining,sum(two)),rampDown);
                    Pdi_new = Pdi_new-change;
                    reduction = max(reduction-sum(change),0);
                end
                if reduction > 1e-7
                    Pdi_new = reduceToMinimum(Pdi_new,reduction,PgenLower,generatingMax,rampUp,rampDown);
                end
            elseif reduceGenOption == 2
                Pdi_new = reduceToMinimum(Pdi_new,reduction,PgenLower,generatingMax,rampUp,rampDown);
            elseif reduceGenOption == 3
                Pdi_new = proportionalReduce(Pdi_new,-reduction,generatingMax);
            end
        end
        Pdi_new = Pdi_new + chargingDI;
        Pnd_new = Pnd_new + chargingND;
    end

    %% Reserve accounting
    if reservIn ~= 1
        P_one_pos = max(PgenUpper-Pdi_new,0);
        P_one_neg = max(Pdi_new,0);
        P_two_pos = zeros(size(Pdi));
        P_two_neg = zeros(size(Pdi));
    end
    % Count generation redispatch once, including curtailment and the
    % increases sometimes needed on surviving units after a shutdown.
    powerShift = powerShift + sum(abs(Pdi_new-Pdi)) + sum(abs(Pnd_new-Pnd));

    %% Blackout and structure update
    Pload(~busImport) = Pload_consump;
    Pload(busImport) = netImportSZ;
    Pload(abs(Pload)<1e-9) = 0;
    Pdi_new(abs(Pdi_new)<1e-9) = 0;
    Pnd_new(abs(Pnd_new)<1e-9) = 0;
    blackout = ~any(Pload>0) && ~any(Pdi_new<0) && ~any(Pnd_new<0) && netImportMZ>=0;
    mpcIsland.bus(:,PD) = Pload;
    if ~isempty(mpcIsland.genDI)
        mpcIsland.genDI(:,PG) = Pdi_new;
        if reservIn == 1
            mpcIsland.genDI = updateReserveState(mpcIsland.genDI,Pdi);
        else
            mpcIsland.genDI(:,[R1_POS R1_NEG R2_POS R2_NEG]) = ...
                [P_one_pos P_one_neg P_two_pos P_two_neg];
        end
        % A minimum-output unit deliberately stopped by options 1/2 stays
        % offline. Zero output on a zero-minimum unit can remain online.
        stopped = reduceGenOption < 3 & Pdi>0 & Pdi_new==0 & PgenLower>0;
        mpcIsland.genDI(stopped,[8 3 R1_POS R1_NEG R2_POS R2_NEG ACTIVE]) = 0;
    end
    if ~isempty(mpcIsland.genND)
        mpcIsland.genND(:,PG) = Pnd_new;
    end
end

%% Reduce output without restarting a selected shutdown below minimum
function Pnew = reduceToMinimum(P,reduction,Pmin,Pmax,rampUp,rampDown)
    target = sum(P)-reduction;
    online = P > 0;
    lower = min(max(Pmin,0),P);
    lower(~online) = 0;
    turndown = max(P-lower,0);
    if sum(turndown) >= reduction
        Pnew = P-distributeReserves(turndown,reduction,rampDown);
        return
    end

    % Select shutdowns before redispatching. Shut the smallest minimum-output
    % units first, provided the remaining units can still supply the target.
    [~,order] = sort(lower);
    for i = order(:)'
        if sum(lower(online)) <= target+1e-7, break, end
        if online(i) && sum(Pmax(online))-Pmax(i) >= target-1e-7
            online(i) = false;
        end
    end
    if sum(lower(online)) > target+1e-7
        % The smallest-first heuristic can miss another feasible selection.
        % Try the opposite order before relaxing minimum output.
        online = P > 0;
        for i = fliplr(order(:)')
            if sum(lower(online)) <= target+1e-7, break, end
            if online(i) && sum(Pmax(online))-Pmax(i) >= target-1e-7
                online(i) = false;
            end
        end
    end
    if sum(lower(online)) > target+1e-7
        % Emergency approximation: retain balance when neither shutdown
        % order finds a feasible selection. Routine fallback is silent.
        Pnew = proportionalReduce(P,-reduction,Pmax);
        return
    end
    Pnew = lower;
    Pnew(~online) = 0;
    % Restore output on retained units first, then use their extra headroom.
    % A shut unit is excluded from both steps, so it cannot reappear below Pmin.
    capacity = max(P-Pnew,0);
    capacity(~online) = 0;
    remaining = max(target-sum(Pnew),0);
    Pnew = Pnew + distributeReserves(capacity,min(remaining,sum(capacity)),rampUp);
    capacity = max(Pmax-Pnew,0);
    capacity(~online) = 0;
    remaining = max(target-sum(Pnew),0);
    Pnew = Pnew + distributeReserves(capacity,remaining,rampUp);
end

%% Capacity-weighted reduction with redistribution after reaching zero
function P = proportionalReduce(P,Pdelta,weights)
    if sum(P) <= 0 || sum(weights) <= 0
        P = max(P,0);
        return
    end
    P = P + Pdelta*weights/sum(weights);
    negative = P < 0;
    excess = -sum(P(negative));
    P(negative) = 0;
    if excess > 0 && sum(P) > 0
        P = P - excess*P/sum(P);
    end
    P = max(P,0);
end
