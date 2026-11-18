function [ mpcIsland, dns, rvrTotal, ocResults ] = overloadCorrection( mpcIslandInitial, ...
    ocZones, delta_p, FC, dns, rvrTotal, reservIn, opfSolver, cfsMode, frequency, mpcIslandFC )
% OVERLOADCORRECTION corrects overloads after frequency control in AC and DC.
% The OPF minimizes the total absolute MW change from the frequency-control
% dispatch. Selected generators can move up or down within their available
% capability. Other zones retain their active-power set points, and stopped
% units remain offline. Selected zones may change their net exchanges.
%
% With reserve schedules, secondary/pooled primary is tried first, followed
% by tertiary if needed. Earlier response may be withdrawn. At a frequency
% deviation of at least 0.2 Hz, the physical capability is available.
%
% All network limits are enforced. If the correction fails, at most five
% shedding steps are tried, each equal to 20% of the original positive
% deficit. A failed correction leaves the caller's ordinary FC result in use.

% Inputs:
% mpcIslandInitial  the island before FC in the selected control zones
% ocZones           [zone identifier, correction flag]; identifier 0 selects all
% delta_p           the original power deficit (positive) or surplus (negative)
% FC                external MW/Hz coefficient or bounded local droop curve
% dns               the demand not supplied before correction (MW)
% rvrTotal          the amount of power used/shifted before correction (MW)
% reservIn          1 if reserve procurement is supplied, 0 otherwise
% opfSolver         the MATPOWER OPF options
% cfsMode           1 for AC, 2 for DC
% frequency         optional [bus identifier, common AC-area frequency drop]
% mpcIslandFC       optional ordinary FC result; defaults to mpcIslandInitial

% Outputs:
% mpcIsland         the corrected island, or the input island on failure
% dns               the demand not supplied after correction (MW)
% rvrTotal          the amount of power used/shifted after correction (MW)
% ocResults         1 for a successful correction, 0 otherwise

%% History of changes/modifications/upgrades
% When              % Who                     % What
% 22.04.2021        A. Stankovski             Created AC/DC overload correction
% 18.05.2021        A. Stankovski             Extended AC correction to multiple control zones
% 18.06.2021        A. Stankovski             Extended DC correction to multiple control zones
% 22.10.2026        B.Gjorgiev                Corrected zonal masks and reserve accounting (assisted by Codex, Astra 6.0)
% 15.11.2026        B.Gjorgiev                Retained reserve activation and withdrawal (assisted by Codex, Astra 6.0)
% 16.11.2026        B.Gjorgiev                Used shared post-protection frequency (assisted by Codex, Astra 6.0)
% 18.11.2026        B.Gjorgiev                Added bounded bidirectional redispatch (assisted by Codex, Astra 6.0)
% 18.11.2026        B.Gjorgiev                Unified the AC/DC entry point and organized calculation steps (assisted by Codex, Astra 6.0)

    %% Initialize
    % Identify bus, generator and reserve-state columns.
    [~, ~, ~, ~, BUS_I, BUS_TYPE, PD, QD, ~, ~, ~, ~, ~, ~, ZONE] = idx_bus;
    [GEN_BUS, PG, QG, ~, ~, ~, ~, GEN_STATUS, PMAX, PMIN, ~, ~, ~, ~, ~, ...
        ~, ~, ~, ~, ~, ~, ~, ~, ~, ~, DIS, ~, ~, R1_POS, R1_NEG, R2_POS, R2_NEG] = idxGen;
    [ACTIVE, PEAK] = idxControlState;

    mpcIslandInitial.gen = updateReserveState(mpcIslandInitial.gen);
    mpcIsland = mpcIslandInitial;
    ocResults = 0;

    if nargin < 10
        frequency = [];
    end
    if nargin < 11 || isempty(mpcIslandFC)
        mpcIslandFC = mpcIslandInitial;
    end

    %% Select control zones and generators
    if ocZones(1,1) == 0
        busSelected = true(size(mpcIslandInitial.bus,1),1);
    else
        busSelected = ismember(mpcIslandInitial.bus(:,ZONE),ocZones(ocZones(:,2)>0,1));
    end
    genSelected = ismember(mpcIslandInitial.gen(:,GEN_BUS),mpcIslandInitial.bus(busSelected,BUS_I)) ...
        & mpcIslandInitial.gen(:,DIS) == 1 & mpcIslandInitial.gen(:,GEN_STATUS) > 0 ...
        & mpcIslandFC.gen(:,GEN_STATUS) > 0;

    PgenInitial = mpcIslandInitial.gen(:,PG);
    PgenFC = mpcIslandFC.gen(:,PG);
    PgenLower = mpcIslandInitial.gen(:,PMIN);
    PgenUpper = mpcIslandInitial.gen(:,PMAX);

    % Retain existing emergency turndown, without initiating extra charging.
    PgenLower = min(PgenLower,PgenInitial);
    PgenLower(PgenInitial>=0) = max(PgenLower(PgenInitial>=0),0);
    genSelected = genSelected & PgenInitial >= 0;

    % A fixed output must respect the equipment maximum. Allow only the
    % numerical tolerance used when checking the solved dispatch.
    if any(~genSelected & mpcIslandFC.gen(:,GEN_STATUS)>0 & PgenFC>PgenUpper+1e-4)
        return
    end

    %% Calculate available upward and downward response
    [~, cancelUp, cancelDown] = updateReserveState(mpcIslandInitial.gen);
    PupAvailable = max(PgenUpper-PgenInitial,0);
    PdownAvailable = max(PgenInitial-PgenLower,0);

    % Use the common frequency signal when supplied.
    if isempty(frequency)
        emergency = repmat(abs(frequencyDeviation(delta_p,FC))>=0.2,size(PgenInitial));
    else
        [~, rows] = ismember(mpcIslandInitial.gen(:,GEN_BUS),frequency(:,1));
        emergency = abs(frequency(rows,2)) >= 0.2;
    end
    genScheduled = reservIn == 1 & ~emergency & genSelected;

    % First allow secondary/pooled primary and withdrawal of earlier response.
    PupSecondary = PupAvailable;
    PdownSecondary = PdownAvailable;
    PupSecondary(genScheduled) = min(PupAvailable(genScheduled), ...
        cancelUp(genScheduled)+mpcIslandInitial.gen(genScheduled,R1_POS));
    PdownSecondary(genScheduled) = min(PdownAvailable(genScheduled), ...
        cancelDown(genScheduled)+mpcIslandInitial.gen(genScheduled,R1_NEG));

    % Add tertiary capability for the second attempt, if it is available.
    PupTotal = PupSecondary;
    PdownTotal = PdownSecondary;
    PupTotal(genScheduled) = min(PupAvailable(genScheduled), ...
        PupSecondary(genScheduled)+mpcIslandInitial.gen(genScheduled,R2_POS));
    PdownTotal(genScheduled) = min(PdownAvailable(genScheduled), ...
        PdownSecondary(genScheduled)+mpcIslandInitial.gen(genScheduled,R2_NEG));
    reserveStages = 1;
    if any(PupTotal>PupSecondary+1e-8 | PdownTotal>PdownSecondary+1e-8)
        reserveStages = [1 2];
    end

    %% Prepare the corrective OPF
    mpcIslandTemp = mpcIslandInitial;
    mpcIslandTemp.gen(:,PG) = PgenFC;
    mpcIslandTemp.gen(:,GEN_STATUS) = mpcIslandFC.gen(:,GEN_STATUS);
    genStopped = mpcIslandTemp.gen(:,GEN_STATUS) <= 0;
    mpcIslandTemp.gen(genStopped,PG:QG) = 0;
    PgenFC(genStopped) = 0;
    mpcIslandTemp.genDI = mpcIslandTemp.gen(mpcIslandTemp.gen(:,DIS)==1,:);
    mpcIslandTemp.genND = mpcIslandTemp.gen(mpcIslandTemp.gen(:,DIS)==0,:);
    mpcIslandTemp = refBus(mpcIslandTemp,GEN_STATUS,PG,PMAX,GEN_BUS,BUS_TYPE,BUS_I);

    % Piecewise-linear costs express the absolute MW departure from FC.
    % The three cost points cover the full available generation range.
    costSpan = max([abs(PgenFC-PgenLower),abs(PgenUpper-PgenFC),ones(size(PgenInitial))],[],2)+1;
    mpcIslandTemp.gencost = [ones(size(PgenInitial)),zeros(numel(PgenInitial),2), ...
        3*ones(size(PgenInitial)),PgenFC-costSpan,costSpan,PgenFC, ...
        zeros(size(PgenInitial)),PgenFC+costSpan,costSpan];

    %% Limit the numerical solution attempts
    opfSolver = mpoption(opfSolver,'verbose',0,'out.all',0);
    opfSolver.mips.max_it = min(opfSolver.mips.max_it,150);
    if ~isfield(opfSolver.ipopt.opts,'max_iter')
        opfSolver.ipopt.opts.max_iter = 150;
    end
    if ~isfield(opfSolver.ipopt.opts,'max_cpu_time')
        opfSolver.ipopt.opts.max_cpu_time = 30;
    end
    opfSolver.ipopt.opts.max_iter = min(opfSolver.ipopt.opts.max_iter,150);
    opfSolver.ipopt.opts.max_cpu_time = min(opfSolver.ipopt.opts.max_cpu_time,30);
    opfSolver.ipopt.opts.bound_relax_factor = 0;

    % Suppress repeated numerical warnings and restore the caller's settings.
    warningState = warning;
    cleanup = onCleanup(@() warning(warningState)); %#ok<NASGU>
    warning('off','MATLAB:nearlySingularMatrix');
    warning('off','MATLAB:singularMatrix');

    %% Attempt correction without additional load shedding
    for reserveStage = reserveStages
        if reserveStage == 1
            PupLimit = PupSecondary;
            PdownLimit = PdownSecondary;
        else
            PupLimit = PupTotal;
            PdownLimit = PdownTotal;
        end

        % Hold unselected units fixed and bound the selected units' response.
        mpcIslandTemp.gen(:,PMIN) = PgenFC;
        mpcIslandTemp.gen(:,PMAX) = PgenFC;
        mpcIslandTemp.gen(genSelected,PMIN) = PgenInitial(genSelected)-PdownLimit(genSelected);
        mpcIslandTemp.gen(genSelected,PMAX) = min(PgenUpper(genSelected), ...
            PgenInitial(genSelected)+PupLimit(genSelected));
        [OPF_results, ocResults] = solveCorrectionOPF(mpcIslandTemp,opfSolver,cfsMode);
        if ocResults == 1
            break
        end
    end

    %% Retry with limited load shedding for a positive deficit
    busLoad = busSelected & mpcIslandInitial.bus(:,PD) > 0;
    Pload = sum(mpcIslandInitial.bus(busLoad,PD));
    if ocResults == 0 && delta_p > 0 && Pload > 0
        for step = 1:5
            % Each step sheds 20% of the original deficit, capped at demand.
            loadFraction = max(1-min(step*delta_p/5,Pload)/Pload,0);
            mpcIslandTemp.bus(busLoad,PD:QD) = mpcIslandInitial.bus(busLoad,PD:QD)*loadFraction;
            [OPF_results, ocResults] = solveCorrectionOPF(mpcIslandTemp,opfSolver,cfsMode);
            if ocResults == 1 || loadFraction == 0
                break
            end
        end
    end
    if ocResults == 0
        return
    end

    %% Update the accepted dispatch and reserve accounting
    mpcIsland = OPF_results;
    mpcIsland.gencost = mpcIslandInitial.gencost;
    mpcIsland.gen(:,[PMIN PMAX]) = mpcIslandInitial.gen(:,[PMIN PMAX]);
    dns = dns + sum(mpcIslandInitial.bus(:,PD)-mpcIsland.bus(:,PD));
    rvrTotal = rvrTotal + sum(abs(mpcIsland.gen(:,PG)-PgenInitial));

    if reservIn == 1
        reserveColumns = [R1_POS R1_NEG R2_POS R2_NEG ACTIVE PEAK];
        mpcIsland.gen(:,reserveColumns) = mpcIslandInitial.gen(:,reserveColumns);
        mpcIsland.gen = updateReserveState(mpcIsland.gen,PgenInitial);
    else
        mpcIsland.gen(genSelected,R1_POS) = max(PgenUpper(genSelected)-mpcIsland.gen(genSelected,PG),0);
        mpcIsland.gen(genSelected,R1_NEG) = max(mpcIsland.gen(genSelected,PG),0);
        mpcIsland.gen(genSelected,[R2_POS R2_NEG]) = 0;
        mpcIsland.gen = updateReserveState(mpcIsland.gen);
    end
    mpcIsland.genDI = mpcIsland.gen(mpcIsland.gen(:,DIS)==1,:);
    mpcIsland.genND = mpcIsland.gen(mpcIsland.gen(:,DIS)==0,:);
end

function [ OPF_results, ocResults ] = solveCorrectionOPF( mpcIsland, opfSolver, cfsMode )
% Solve one correction attempt and check its generation bounds.
    [~, PG, ~, ~, ~, ~, ~, GEN_STATUS, PMAX, PMIN] = idxGen;

    %% Check the generation bounds before solving
    genOnline = mpcIsland.gen(:,GEN_STATUS) > 0;
    if any(mpcIsland.gen(genOnline,PMIN)>mpcIsland.gen(genOnline,PMAX)+1e-4)
        OPF_results = mpcIsland;
        ocResults = 0;
        return
    end
    mpcIsland.gen(genOnline,PMIN) = min(mpcIsland.gen(genOnline,PMIN),mpcIsland.gen(genOnline,PMAX));

    %% Run the selected power-flow model
    if cfsMode == 1
        OPF_results = MPTool.runOPF(mpcIsland,opfSolver);
    else
        OPF_results = MPTool.runDcOPF(mpcIsland,opfSolver);
    end
    ocResults = double(OPF_results.success);
    if ocResults == 0
        return
    end

    %% Check the solved generation against the imposed bounds
    genOnline = OPF_results.gen(:,GEN_STATUS) > 0;
    Pgen = OPF_results.gen(genOnline,PG);
    ocResults = double(all(isfinite(Pgen)) ...
        && all(Pgen>=mpcIsland.gen(genOnline,PMIN)-1e-4) ...
        && all(Pgen<=mpcIsland.gen(genOnline,PMAX)+1e-4));
end
