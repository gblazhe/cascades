function mpcInitial = dc2acLosses(mpcInitial, ~, ~, opfSolver, PG, QG, PMAX, PMIN, R1_POS, R2_POS, GEN_STATUS, reservIn)
% DC2ACLOSSES obtains an AC-feasible starting point near the supplied dispatch.
% Called once per operating hour, before contingencies. No input profiles,
% demand or equipment limits are changed. Preserve procured reserves where
% feasible; otherwise retain only the procurement that still fits.

%% History of changes/modifications/upgrades
% 00.00.2018 B. Gjorgiev Created
% 15.11.2026 B. Gjorgiev Added bounded AC redispatch and voltage setpoints (assisted by Codex, Astra 6.0)

    %% Initialize
    if nargin < 12, reservIn = 1; end
    DIS = 26; U_TYPE = 35; VG = 6;
    R1_NEG = R1_POS+1; R2_NEG = R2_POS+1;
    originalPG = mpcInitial.gen(:,PG);

    %% Solver rounding and tolerance 
    % Remove solver roundoff without increasing any non-dispatchable schedule.
    boundedPG = min(max(originalPG,mpcInitial.gen(:,PMIN)),mpcInitial.gen(:,PMAX));
    nd = mpcInitial.gen(:,DIS)==0;
    roundoff = abs(originalPG-boundedPG)<=1e-6 & (~nd | boundedPG<=originalPG);
    originalPG(roundoff) = boundedPG(roundoff);
    online = mpcInitial.gen(:,GEN_STATUS)>0;
    adjustable = online & mpcInitial.gen(:,DIS)==1;
    storage = originalPG<0 | ismember(mpcInitial.gen(:,U_TYPE),[202 204]);
    curtailable = online & nd & ~storage;
    fixed = ~adjustable | storage;

    % Half a 0.01 MW dispatch reporting increment (5 kW per unit). Snap
    % small upward rounding down to the limit, never raise the limit.
    roundingToleranceMW = 0.005 + eps(abs(originalPG));

    % If per-unit hourly output available before curtailment becomes known,
    % it could replace scheduled MW here for curtailable units, capped at PMAX.
    ceiling = min(originalPG,mpcInitial.gen(:,PMAX));
    preferred = originalPG;
    excess = preferred-ceiling;
    rounded = curtailable & excess>0 & excess<=roundingToleranceMW;
    preferred(rounded) = ceiling(rounded);
    physical = mpcInitial;
    physical.gen(fixed,PMIN) = max(physical.gen(fixed,PMIN),preferred(fixed));
    physical.gen(fixed,PMAX) = min(physical.gen(fixed,PMAX),preferred(fixed));
    
    %% Balancing errors
    % Equal MW deviations have equal cost. The market's original costs are kept
    % in mpcInitial for subsequent corrective actions.
    physical.gencost = repmat([2 0 0 3 1 0 0],numel(originalPG),1);
    physical.gencost(:,6) = -2*originalPG;
    physical.gencost(:,7) = originalPG.^2;

    % Keep the solution just inside voltage limits: protection uses strict
    % comparisons, whereas an OPF accepts small numerical constraint errors.
    margin = min(1e-4,(physical.bus(:,12)-physical.bus(:,13))/4);
    physical.bus(:,12) = physical.bus(:,12)-margin;
    physical.bus(:,13) = physical.bus(:,13)+margin;
    opt = mpoption(opfSolver,'verbose',0,'out.all',0,'opf.flow_lim','S');

    for allowCurtailment = [false true]
        if allowCurtailment
            bounds = [max(0,mpcInitial.gen(curtailable,PMIN)), ceiling(curtailable)];
            if isequal(bounds,physical.gen(curtailable,[PMIN PMAX])), break; end
            physical.gen(curtailable,[PMIN PMAX]) = bounds;
        end
        candidate = physical;
        if reservIn == 1
            change = adjustable & ~fixed;
            candidate.gen(change,PMAX) = physical.gen(change,PMAX) ...
                - sum(mpcInitial.gen(change,[R1_POS R2_POS]),2);
            candidate.gen(change,PMIN) = physical.gen(change,PMIN) ...
                + sum(mpcInitial.gen(change,[R1_NEG R2_NEG]),2);
        end
        [solved,valid] = solveAndCheck(candidate,opt);
        if ~valid && reservIn == 1 && ~isequal(candidate.gen,physical.gen)
            [solved,valid] = solveAndCheck(physical,opt);
        end
        if valid, break; end
    end
    if ~valid
        error('Cascades:DCToACConversionFailed', ...
            'No converged, feasible AC starting point was obtained from the supplied dispatch. Check generation, voltage and network limits.')
    end

    mpcInitial.gen(:,[PG QG VG]) = solved.gen(:,[PG QG VG]);
    mpcInitial.bus(:,8:9) = solved.bus(:,8:9);
    mpcInitial.branch = solved.branch;
    up = max(mpcInitial.gen(:,PMAX)-mpcInitial.gen(:,PG),0).*online;
    down = max(mpcInitial.gen(:,PG)-max(mpcInitial.gen(:,PMIN),0),0).*online;
    if reservIn == 1
        % Preserve secondary before tertiary, matching the existing priority.
        for pair = [R1_POS R2_POS; R1_NEG R2_NEG]'
            if pair(1)==R1_POS, capability = up; else, capability = down; end
            mpcInitial.gen(:,pair(1)) = min(mpcInitial.gen(:,pair(1)),capability);
            mpcInitial.gen(:,pair(2)) = min(mpcInitial.gen(:,pair(2)), ...
                max(capability-mpcInitial.gen(:,pair(1)),0));
        end
    else
        % These columns describe physical capability when no procurement is supplied.
        mpcInitial.gen(adjustable,R1_POS) = up(adjustable);
        mpcInitial.gen(adjustable,R1_NEG) = max(mpcInitial.gen(adjustable,PG),0);
    end
    mpcInitial.genDI = mpcInitial.gen(mpcInitial.gen(:,DIS)==1,:);
    mpcInitial.genND = mpcInitial.gen(mpcInitial.gen(:,DIS)==0,:);
    mpcInitial.disMethod = 'AC';
end

%% Functions

% Solve and check OPF solution
function [solved,valid] = solveAndCheck(candidate,opt)
    online = candidate.gen(:,8)>0;
    valid = false;
    solved = [];
    if any(candidate.gen(online,10)>candidate.gen(online,9)), return; end
    ndOnline = online & candidate.gen(:,26)==0;
    
    % Numerical retries are checked below; avoid repeated solver warnings
    % while preserving the caller's warning settings.
    savedWarnings = [warning('query','MATLAB:nearlySingularMatrix'); ...
        warning('query','MATLAB:singularMatrix')];
    cleanup = onCleanup(@() warning(savedWarnings));
    warning('off','MATLAB:nearlySingularMatrix')
    warning('off','MATLAB:singularMatrix')
    for attempt = 1:4
        solved = MPTool.runOPF(candidate,opt);
        valid = logical(solved.success);
        opfPoint = solved;
        if valid
            % Verify the setpoints with the PF used during cascading. OPF convergence
            % alone does not ensure that the subsequent PF respects the same bounds.
            solved = replayDispatch(solved,candidate,opt);
            online = solved.gen(:,8)>0;
            ac = ~MPTool.getBranchType(solved.branch) & solved.branch(:,11)>0;
            rated = ac & solved.branch(:,6)>0;
            valid = logical(solved.success) && all(isfinite(solved.gen(:,2:3)),'all') ...
                && all(solved.bus(:,8)>=candidate.bus(:,13)-1e-6) ...
                && all(solved.bus(:,8)<=candidate.bus(:,12)+1e-6) ...
                && all(solved.gen(online,2)>=candidate.gen(online,10)-2e-3) ...
                && all(solved.gen(online,2)<=candidate.gen(online,9)+2e-3) ...
                && all(solved.gen(ndOnline,2)<=candidate.gen(ndOnline,9)+1e-6) ...
                && all(solved.gen(online,3)>=candidate.gen(online,5)-2e-3) ...
                && all(solved.gen(online,3)<=candidate.gen(online,4)+2e-3) ...
                && all(hypot(solved.branch(rated,14),solved.branch(rated,15))<=solved.branch(rated,6)+2e-3) ...
                && all(hypot(solved.branch(rated,16),solved.branch(rated,17))<=solved.branch(rated,6)+2e-3);
        end
        if valid, return; end
        if attempt == 4, return; end
        % Retry from the last finite iterate, then rescale the same objective
        % from a fresh start. Neither changes the physical constraints.
        if ~all(isfinite(opfPoint.bus(:,8:9)),'all') || ...
                ~all(isfinite(opfPoint.gen(:,[2 3 6])),'all'), return; end
        candidate.bus(:,8:9) = opfPoint.bus(:,8:9);
        candidate.gen(:,[2 3 6]) = opfPoint.gen(:,[2 3 6]);
        opt = mpoption(opt,'opf.start',2,'opf.violation',1e-7,'mips.feastol',1e-8);
        if attempt == 2
            candidate.gencost(:,5:7) = candidate.gencost(:,5:7)*1e-3;
            opt = mpoption(opt,'opf.start',0,'opf.violation',5e-6,'mips.feastol',0);
        elseif attempt == 3
            % Use an installed alternative, as elsewhere in Cascades' AC OPF.
            % Absence of this optional solver never makes a failed point valid.
            if ~have_fcn('fmincon') || strcmpi(opt.opf.ac.solver,'FMINCON'), return; end
            candidate.gencost(:,5:7) = candidate.gencost(:,5:7)*1e3;
            opt = mpoption(opt,'opf.ac.solver','FMINCON','opf.start',0);
        end
    end
end

% Check balancing error
function solved = replayDispatch(point,candidate,opt)
    % PF assigns the remaining OPF balance error to the reference generator.
    % If it is at a limit, distribute that small error over other headroom.
    % Larger discrepancies and disconnected starting networks use the OPF
    % retry instead; this correction is limited to 1% of baseMVA.
    for k = 1:3
        solved = MPTool.runPFBase(point,opt);
        refBus = solved.bus(solved.bus(:,2)==3,1);
        if ~solved.success || numel(refBus)~=1, return; end
        online = solved.gen(:,8)>0;
        ref = online & solved.gen(:,1)==refBus;
        bounded = min(max(solved.gen(ref,2),candidate.gen(ref,10)),candidate.gen(ref,9));
        delta = sum(solved.gen(ref,2)-bounded);
        refTolerance = 2e-3;
        if any(ref & candidate.gen(:,26)==0), refTolerance = 1e-6; end
        if abs(delta)<=refTolerance || abs(delta)>.01*point.baseMVA, return; end
        if delta>0
            capability = max(candidate.gen(:,9)-solved.gen(:,2),0);
        else
            capability = max(solved.gen(:,2)-candidate.gen(:,10),0);
        end
        capability(~online | ref) = 0;
        if sum(capability)<abs(delta), return; end
        point = solved;
        point.gen(:,2) = point.gen(:,2)+delta*capability/sum(capability);
    end
end
