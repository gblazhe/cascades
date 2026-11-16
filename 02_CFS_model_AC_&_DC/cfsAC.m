function [ results ] = cfsAC( mpcInitial, cp, contBranchListHr, contGenListHr, contGenListDerHr, hr )
% CFSACSET sets the execution of the cascading simulations using AC power 
% flows. It is executed for each loading condition.
 
% Inputs:
% mpcInitial    a data structure containing all of the power system data
% seContHr      the set of contingency for the current hour (load)
% hr            the simulation hour
% reservIn      the type of reserves input

% Outputs:
% results        a data structure containing all relevant results from the CFS at the current hour (load)

%% History of changes/modifications/upgrades
% When              % Who               % What
% 00.00.2018        B. Gjorgiev         Created (Assisted by Bing Li and Alexander David)
% 17.01.2020        B. Gjorgiev         Major restructuring to make possible parallelization based on the contingencies
% 23.04.2021        A. Stankovski       Minor modifications, added flags for frequency deviation, AFC and overload correction
% 22.06.2023        B. Gjorgiev         Update with under/over voltage frequency lists
% 05.07.2023        B. Gjorgiev         Updated with line rating adjustment for OPF
% 31.08.2023        B. Gjorgiev         Reduced the number of input arguments in the cfsACrun.m function
% 00.04.2025        B. Akbari           Updated to reflect the addition of DC lines in Cascades
% 11.05.2026        B. Gjorgiev         Added optional OLTC voltage-control initialization
% 21.10.2026        B.Gjorgiev          Sized bus results by row count (assisted by Codex, Astra 6.0)
% 22.10.2026        B.Gjorgiev          Added MIPS fallback when IPOPT is unavailable (assisted by Codex, Astra 6.0)
% 25.10.2026        B.Gjorgiev          Identified pre-event radial pockets per AC operating hour (assisted by Codex, Astra 6.0)
% 06.11.2026        B. Gjorgiev          Added observational balancing records (assisted by Codex, Astra 6.0)
% 15.11.2026        B.Gjorgiev          Refreshed hourly AC tie flows for zonal schedules (assisted by Codex, Astra 6.0)
% 16.11.2026        B.Gjorgiev          Reused dispatch recovery before initializing hourly exchanges (assisted by Codex, Astra 6.0)

    if any(cp.fcMethod == [2 3]) && cp.zoneCoeff <= 0
        error('Cascades:UnmergedZonesUnsupported', ...
            'Zonal control requires a positive zoneCoeff (recommended: 10, i.e. 10%%).')
    end

    %% Flags / Settings
    % AC convergence correction method
    corrMethod = 3;
    % 1 favorize load shedding over AC OPF (Default!)
    % 2 favorize AC OPF over load shedding
    % 3 do not use AC OPF as measure
    % 4 use Method 1 after performing AC OPF with fixed Pg
    % NOTE: More info is available in corrACPF.m

    % AC non-converged solution acceptance
    failAC = 1;
    % 1 accept the non-converged solution and proceed with the cascading simulations
    % 2 discard the non-converged solution and declare system blackout

    % Display convergence success/failure notifications
    dispCN = 0;
    % 0 do not display messages
    % 1 display massages

    % Perform load shedding if none of the available solvers for AC OPF converge
    perfLS = 1;
    % 0 do not perform load shedding
    % 1 perform load shedding

    % Account for the load shedding during AC OPF
    accLS = 1;
    % 0 do not account for the load shedding
    % 1 account for the load shedding

    % Convert DC to AC power dispatch
    convDCAC = 1;
    if isfield(cp,'convDCAC'), convDCAC = cp.convDCAC; end
    % 0 do not convert the DC to AC power dispatch. With this procedure the
    %   losses are calculated arbitrary, i.e. as a percentage from the demand
    % 1 convert the DC to AC power dispatch (RECOMMENDED). This procedure uses an
    %   AC OPF to correct dispatch and voltage setpoints within network limits.
    %
    % This function is automatically activated only if the input is given by a DC dispatch.
    % Conversion runs once for each selected hour, before the contingencies.

    % Use a method for calculating the reactive power demand when not present
    qcalMethod = 2;
    % 1 use a predefined power factor
    % 2 use the ratio between active and reactive power
    % 3 calculate the power factor from the snapshot data

    % Set power factor
    pf = 0.98;

    % Load characteristic for the load dependence on voltage
    zipPQCar = [1 0 0]; % ZIP: Z-constant impedance; I-constant current; P-constant power
    % NOTE: The orientation in Matpower is [P I Z].
    % NOTE: The default is [1 0 0] constant active and reactive power (independent from voltage).
    % NOTE: This option is only used with the PF because with the OPF the
    % results are significantly affecting system security. Also this
    % Matpower function is considered experimental and is not clear if it
    % is fully implemented and debugged.
    
    % Set AC OPF solver (optimizer)
    opfS = 'ipopt';
    if ~have_fcn(opfS)
        opfS = 'mips'; % Built-in fallback also used by corrective OPF
    end
    % opf.ac.solver    'NR'   (AC PF solver)
    % [ 'mips'     - MATPOWER Interior Point Solver - DEFAULT optimizer ]
    % [ 'fmincon'  - MATLAB Optimization Toolbox ] 
    % [ 'ipopt'    - From OPTI toolbox ]

    % Set AC PF solver
    pfS = 'NR';
    % pf.alg    'NR'   (AC PF algorithm)
    % [ 'NR'   - Newton's method             ] Additional options are available check help mpoption
    % [ 'FDXB' - Fast-Decoupled (XB version) ]
    % [ 'FDBX' - Fast-Decoupled (BX version) ]
    % [ 'GS'   - Gauss-Seidel                ]
    % NOTE: The default AC PF algorithm is NR; the default AC OPF solver is MIPS.
    
    % Set options - MATPOWER core version,  Q limits
    mpopt = initMPOptions(cp.legacyMatpower, cp.enforceQLims);

    % Set OPF options - OPF solver, PF solver
    opfSolver = mpoption(mpopt, 'opf.ac.solver', opfS, 'pf.alg', pfS);

    % Set PF options - solver
    pfSolver = mpoption(mpopt, 'pf.alg', pfS);

    % Set PF options - load dependence on voltage
    pfSolver = mpoption(pfSolver, 'exp.sys_wide_zip_loads.pw', zipPQCar, 'exp.sys_wide_zip_loads.qw', zipPQCar);

    % Initialize load shedding due to AC OPF non-convergence
    opfLS = zeros(size(mpcInitial.bus,1),2);

    %% Initiate variables
    % Get input parameters
    reservIn = cp.reservIn; 
    parall   = cp.parall;
    
    % Read the data indices
    defineConstants; % from Matpower, modified for this algorithm
    % NOTE! Avoid calling this script within for loops, it is affecting the speed significantly.

    % Set the active and reactive power demand at the selected hour (hr)
    [ mpcInitial ] = setPQD( mpcInitial, hr, qcalMethod, pf, PD, QD );

    % If dispatchable and no non-dispatchable unit power output do not exist
    if isempty(mpcInitial.powerOutputDI) && isempty(mpcInitial.powerOutputND)
        % Run AC OPF
        [ resultsInitial ] = runSolvACOPF( mpcInitial, opfS, pfS, opfSolver );

        % Perform Load shedding if AC OPF does not converge
        [ mpcInitial, opfLS, resultsInitial ] = corACOPF( mpcInitial, opfLS, resultsInitial, opfS, pfS, opfSolver, hr, perfLS, PD, QD );

        mpcInitial = updateSetpoints(mpcInitial, resultsInitial);

        % Used power flow method
        mpcInitial.disMethod = 'AC';

    % If dispatchable unit power output do not exist, and non-dispatchable unit power output exists
    elseif isempty(mpcInitial.powerOutputDI) && ~isempty(mpcInitial.powerOutputND)
        % Get the power output of non-dispatchable units
        mpcInitial.gen(mpcInitial.gen(:,DIS)==0,PG)   = mpcInitial.powerOutputND(:,hr);
        % Set the non-dispatchable units max and min equal to the current generation
        mpcInitial.gen(mpcInitial.gen(:,DIS)==0,PMAX) = mpcInitial.powerOutputND(:,hr);
        mpcInitial.gen(mpcInitial.gen(:,DIS)==0,PMIN) = mpcInitial.powerOutputND(:,hr);

        % Run AC OPF
        [ resultsInitial ] = runSolvACOPF( mpcInitial, opfS, pfS, opfSolver );

        % Perform Load shedding if AC OPF does not converge
        [ mpcInitial, opfLS, resultsInitial ] = corACOPF( mpcInitial, opfLS, resultsInitial, opfS, pfS, opfSolver, hr, perfLS, PD, QD );
        
        mpcInitial = updateSetpoints(mpcInitial, resultsInitial);
        
        % Used power flow method
        mpcInitial.disMethod = 'AC';

    % If dispatchable unit power output exists, and non-dispatchable unit power output do not exist    
    elseif ~isempty(mpcInitial.powerOutputDI) && isempty(mpcInitial.powerOutputND)
        mpcInitial.gen(mpcInitial.gen(:,DIS)==1,PG) = mpcInitial.powerOutputDI(:,hr);
        % NOTE: If load shedding due to AC OPF non convergence exists in the 
        % the creation of the dispatch, it can be assigned here!
        % e.g. opfLS = mpcInitial.opfLS;

    % If both exist
    else
         mpcInitial.gen(mpcInitial.gen(:,DIS)==1,PG) = mpcInitial.powerOutputDI(:,hr);
         mpcInitial.gen(mpcInitial.gen(:,DIS)==0,PG) = mpcInitial.powerOutputND(:,hr);
         % NOTE: If load shedding due to AC OPF non convergence exists in the 
         % the creation of the dispatch, it can be assigned here!
         % e.g. opfLS = mpcInitial.opfLS;
    end
    
    % Update genDI and genND fields
    mpcInitial.genDI = mpcInitial.gen(mpcInitial.gen(:,DIS)==1,:);
    mpcInitial.genND = mpcInitial.gen(mpcInitial.gen(:,DIS)==0,:);
    
    % Reserves
    if reservIn == 1
        % Skip primary reserves
        if cp.combReservs == 0
            %Select the reserves for the selected load demand hour
            mpcInitial.genDI(:,R1_POS) = mpcInitial.reserves.Rtwo_pos(:,hr); % secondary at the selected hour
            mpcInitial.genDI(:,R1_NEG) = mpcInitial.reserves.Rtwo_neg(:,hr); % secondary at the selected hour
            mpcInitial.genDI(:,R2_POS) = mpcInitial.reserves.Rthr_pos(:,hr); % tertiary positive
            mpcInitial.genDI(:,R2_NEG) = mpcInitial.reserves.Rthr_neg(:,hr); % tertiary negative
        % Combine primary and secondary reserves
        else
            %Select the reserves for the selected load demand hour
            mpcInitial.genDI(:,R1_POS) = mpcInitial.reserves.Rone_pos(:,hr) + ...
                mpcInitial.reserves.Rtwo_pos(:,hr); % positive primary + secondary at the selected hour
            mpcInitial.genDI(:,R1_NEG) = mpcInitial.reserves.Rone_neg(:,hr) + ...
                mpcInitial.reserves.Rtwo_neg(:,hr); % negative primary + secondary at the selected hour
            mpcInitial.genDI(:,R2_POS) = mpcInitial.reserves.Rthr_pos(:,hr); % tertiary positive
            mpcInitial.genDI(:,R2_NEG) = mpcInitial.reserves.Rthr_neg(:,hr); % tertiary negative
        end
    else
        % Assign the reserves in the mpc.genDI structure
        mpcInitial.genDI(:,R1_POS) = mpcInitial.genDI(:,PMAX) - mpcInitial.genDI(:,PG);
        mpcInitial.genDI(:,R1_NEG) = mpcInitial.genDI(:,PG);
    end
    
    % Update the generator data after the reserves are set
    mpcInitial.gen(mpcInitial.gen(:,DIS)==1,:) = mpcInitial.genDI;

    %% Convert DC to AC power dispatch
    initialRecovery = any(opfLS(:,1)>0);
    if strcmp(mpcInitial.disMethod,'DC') && convDCAC==1
        % MATPOWER OPF reads RATE_A; use this hour's selected AC rating.
        ac = ~MPTool.getBranchType(mpcInitial.branch);
        originalBranch = mpcInitial.branch;
        originalRateA = originalBranch(:,RATE_A);
        rate = cp.rateType(find(hr==cp.simHours,1));
        mpcInitial.branch(ac,RATE_A) = mpcInitial.branch(ac,rate);
        % Call the power dispatch correction function
        try
            mpcInitial = dc2acLosses(mpcInitial, opfS, pfS, opfSolver, PG, QG, PMAX, PMIN, R1_POS, R2_POS, GEN_STATUS, reservIn);
        catch conversionError
            if ~strcmp(conversionError.identifier,'Cascades:DCToACConversionFailed')
                rethrow(conversionError)
            end
            % Conversion preserves demand. If it cannot find a verified point,
            % use the same dispatch/5% shedding recovery as an internal AC OPF.
            disp(['NOTE: DC-to-AC conversion unsuccessful at hour ',num2str(hr), ...
                '. Applying AC dispatch recovery.'])
            resultsInitial = runSolvACOPF(mpcInitial,opfS,pfS,opfSolver);
            [mpcInitial,recoveryLS,resultsInitial] = corACOPF(mpcInitial, ...
                zeros(size(opfLS)),resultsInitial,opfS,pfS,opfSolver,hr,perfLS,PD,QD);
            opfLS = opfLS + recoveryLS;
            if resultsInitial.success
                mpcInitial = updateSetpoints(mpcInitial,resultsInitial);
                mpcInitial.bus(:,[VM VA]) = resultsInitial.bus(:,[VM VA]);
                mpcInitial.disMethod = 'AC';
            end
            initialRecovery = true;
        end
        [~,inputRows] = sortrows([originalBranch(:,1:2),MPTool.getBranchType(originalBranch)]);
        [~,flowRows] = sortrows([mpcInitial.branch(:,1:2),MPTool.getBranchType(mpcInitial.branch)]);
        mpcInitial.branch(inputRows,:) = mpcInitial.branch(flowRows,:);
        mpcInitial.branch(:,RATE_A) = originalRateA;
    end

    % Establish the initial operating point before any contingency. Reuse
    % Cascades' convergence correction rather than aborting on a failed PF.
    % Healthy regional runs keep their original flows and dispatch unchanged.
    if initialRecovery && ~any(mpcInitial.bus(:,PD:QD),'all')
        % Dispatch recovery has shed all demand. Do not propagate an invalid
        % solver iterate as generation or as a fictitious exchange schedule.
        mpcInitial.bus(:,PD:QD) = 0;
        mpcInitial.gen(:,PG:QG) = 0;
        mpcInitial.branch(:,PF:QT) = 0;
    else
        initialFlow = MPTool.runPFBase(mpcInitial,mpoption(pfSolver,'VERBOSE',0,'OUT_ALL',0));
        if ~initialFlow.success
            demandBefore = mpcInitial.bus(:,PD:QD);
            [recovered,initialFlow] = corrACPF(mpcInitial,initialFlow,corrMethod, ...
                failAC,pfSolver,opfSolver,hr,[],0,PD,QD,PG,QG,PMAX,PMIN);
            mpcInitial.bus(:,PD:QD) = recovered.bus(:,PD:QD);
            recoveryLS = max(demandBefore-mpcInitial.bus(:,PD:QD),0);
            opfLS = opfLS + recoveryLS;
            initialRecovery = true;
            mpcInitial.gen = recovered.gen;
            mpcInitial.bus(:,[VM VA]) = recovered.bus(:,[VM VA]);
            if initialFlow.success
                mpcInitial.disMethod = 'AC';
            elseif ~any(mpcInitial.bus(:,PD:QD),'all')
                % Full shedding leaves no served demand or scheduled exchange.
                mpcInitial.gen(:,PG:QG) = 0;
                mpcInitial.branch(:,PF:QT) = 0;
            end
            disp(['WARNING: Initial AC power-flow recovery at hour ',num2str(hr), ...
                ' shed ',num2str(sum(recoveryLS(:,1))),' MW before contingencies.'])
        end
        if (initialFlow.success || (initialRecovery && any(mpcInitial.bus(:,PD:QD),'all'))) ...
                && (cp.fcMethod>1 || initialRecovery)
            % Mixed AC/HVDC solves may reorder branches. Match endpoints/type;
            % stable ordering distinguishes parallel circuits within each type.
            [~,inputRows] = sortrows([mpcInitial.branch(:,1:2),MPTool.getBranchType(mpcInitial.branch)]);
            [~,flowRows] = sortrows([initialFlow.branch(:,1:2),MPTool.getBranchType(initialFlow.branch)]);
            mpcInitial.branch(inputRows,PF:QT) = initialFlow.branch(flowRows,PF:QT);
        end
    end
    if initialRecovery
        % Preparation is not contingency reserve activation. Retain only
        % procurement that fits the recovered dispatch; never create more.
        online = mpcInitial.gen(:,GEN_STATUS)>0;
        up = max(mpcInitial.gen(:,PMAX)-mpcInitial.gen(:,PG),0).*online;
        down = max(mpcInitial.gen(:,PG)-max(mpcInitial.gen(:,PMIN),0),0).*online;
        if reservIn == 1
            for pair = [R1_POS R2_POS;R1_NEG R2_NEG]'
                if pair(1)==R1_POS, capability=up; else, capability=down; end
                mpcInitial.gen(:,pair(1)) = min(mpcInitial.gen(:,pair(1)),capability);
                mpcInitial.gen(:,pair(2)) = min(mpcInitial.gen(:,pair(2)), ...
                    max(capability-mpcInitial.gen(:,pair(1)),0));
            end
        else
            mpcInitial.gen(:,R1_POS) = up;
            mpcInitial.gen(:,R1_NEG) = max(mpcInitial.gen(:,PG),0).*online;
        end
        mpcInitial.genDI = mpcInitial.gen(mpcInitial.gen(:,DIS)==1,:);
        mpcInitial.genND = mpcInitial.gen(mpcInitial.gen(:,DIS)==0,:);
    end

    %% Initialize OLTC voltage control
    mpcInitial = OLTCControl.initialize(mpcInitial, mpoption(pfSolver, 'VERBOSE', 0, 'OUT_ALL',0), cp);
    oltcDiagnosticsOn = OLTCDiagnostics.shouldCollect(mpcInitial);
    if oltcDiagnosticsOn,  oltcInit = OLTCDiagnostics.initialize(mpcInitial);  end

    %% Remove unnecessary fields form the mpc_initial data structure
    fields = {'hourlyDemandBus','reserves','powerOutputDI','powerOutputND'};
    mpcInitial = rmfield(mpcInitial,fields); % remove unnecessary fields

    %% Account for the load shedding due to ACOPF non-convergence
    if accLS == 0,  opfLSactive = 0;  else,  opfLSactive = opfLS(:,1);  end
    
    %% Check the line loading
    % calcBranLoading( mpcInitial, PF, PT, QF, QT, RATE_A );
    % NOTE: Use this function only for checks! Otherwise keep it commented.
    
    % Cache topology-only radial pockets once per dispatched operating hour.
    if strcmp(dnsMode(cp),'residual')
        cp.radialPockets = radialLoadPockets(mpcInitial,contBranchListHr);
    end

    %% Initialize cascading simulations
    nBranch = size(mpcInitial.branch, 1);

    nC                = size(contBranchListHr,2);            % the number of contingency sets
    dnsTotal          = zeros(size(mpcInitial.bus,1),nC);    % the load shed for each set of contingencies, total
    numLTTotal        = zeros(nBranch,nC);                   % the number of line tripped, total                      
    outStgTotal       = cell(1,nC);                          % all cascading stages, total 
    dnsStgTotal       = cell(1,nC);                          % the DNS at each stage, total
    dnsLineTotal      = zeros(nBranch,1);                    % the impact of line failures on load shedding, total
    freqLineTotal     = zeros(nBranch,1);                    % the frequency of line overloads, total
    underVoltTotal    = zeros(size(mpcInitial.bus,1),1);     % the frequency of bus undervoltage violation, total
    overVoltTotal     = zeros(size(mpcInitial.bus,1),1);     % the frequency of bus overvoltage violation, total
    rvrUsedTotal      = zeros(size(mpcInitial.genDI,1),length(R1_POS:R3_NEG),nC); % the reserve utilization due to AFC
    tieFail           = zeros(1, nC);                        % the number of failed tie lines
    cVar              = zeros(1, nC);                        % the conditional value at risk
    adjFail           = zeros(1,nC);                         % the number of failed adjacent lines
    oltcDiagTotal     = cell(1,nC);                          % OLTC diagnostics for each contingency
    contGenListDer    = contGenListDerHr(1,:);               % the index of the derated generators
    contGenListDerLvl = contGenListDerHr(2,:);               % the generator derated power factor (portion of the max)
            
    % AC cascade simulation
    reserveDemandTotal = cell(1,nC);
    if parall == 1
        % Start parpool if is not already running
        if isempty(gcp('nocreate')),  parpool(feature('numcores'));  end
        % Turn off the warning on all workers
        pctRunOnAll warning('off','MATLAB:nearlySingularMatrix')
        pctRunOnAll warning('off','MATLAB:SingularMatrix')
        parfor sn = 1 : nC
            %% Select the contingencies at the current simulation number (sn)
            contBranchListSn    = cell2mat(contBranchListHr(sn));
            contGenListSn       = cell2mat(contGenListHr(sn));
            contGenListDerSn    = cell2mat(contGenListDer(sn));
            contGenListDerLvlSn = cell2mat(contGenListDerLvl(sn));

            %% Run the cascading simulations for the current ("sn") set of contingencies
            [ dnsBusSn, numLT, dnsLine, freqLine, underVolt, overVolt, ...
                outageStage, dnsBusStage, rvrUsed, tieTrip, cVarTemp, adjTrip, oltcDiag, reserveDemand ] = ...
                cfsACrun( mpcInitial, contBranchListSn, contGenListSn, contGenListDerSn, ...
                contGenListDerLvlSn, corrMethod, failAC, dispCN, ...
                opfSolver, pfSolver, opfLSactive, sn, hr, cp );

            %% Record the DNS for each set of contingencies "sn" 
            dnsTotal(:,sn) = dnsBusSn + opfLSactive;

            %% Record tripped lines for each set of contingencies "sn"
            numLTTotal(:,sn) = numLT;

            %% Record line impact to DNS for each set of contingencies "sn"
            dnsLineTotal = dnsLineTotal + dnsLine;

            %% Record the frequency of line overload for all "sn" set of initial contingencies
            freqLineTotal = freqLineTotal + freqLine;
            
            %% Record the frequency of bus undervoltage violation for all "sn" set of initial contingencies
            underVoltTotal = underVoltTotal + underVolt;
            
            %% Record the frequency of bus overvoltage violation for all "sn" set of initial contingencies
            overVoltTotal = overVoltTotal + overVolt;
            
            %% Record the cascading stages
            % Update the stages for each set of contingencies "sn"
            outStgTotal{sn} = outageStage;
            % Update the DNS for each set of contingencies "sn"
            dnsStgTotal{sn} = dnsBusStage;

            %% The reserves utilization for each set of contingencies "sn"
            rvrUsedTotal(:,:,sn)   = rvrUsed;
            reserveDemandTotal{sn} = reserveDemand;

            %% Record the tie lines tripped for each set of contingencies "sn"
            tieFail(:,sn) = tieTrip;
            
            %% Record the conditional value at risk for each set of contingencies "sn"
            cVar(sn) = cVarTemp;
            
            %% Record the tripping of lines adjacent to tie lines for each set of contingencies "sn"
            adjFail(sn) = adjTrip;

            %% Record OLTC diagnostics for each set of contingencies "sn"
            oltcDiagTotal{sn} = oltcDiag;
            
        end
    else
        for sn = 1 : nC
            %% Select the contingencies at the current simulation number (sn)
            contBranchListSn    = cell2mat(contBranchListHr(sn));
            contGenListSn       = cell2mat(contGenListHr(sn));
            contGenListDerSn    = cell2mat(contGenListDer(sn));
            contGenListDerLvlSn = cell2mat(contGenListDerLvl(sn));

            %% Run the cascading simulations for the current ("sn") set of contingencies
            [ dnsBusSn, numLT, dnsLine, freqLine, underVolt, overVolt, ...
                outageStage, dnsBusStage, rvrUsed, tieTrip, cVarTemp, adjTrip, oltcDiag, reserveDemand ] = ...
                cfsACrun( mpcInitial, contBranchListSn, contGenListSn, contGenListDerSn, ...
                contGenListDerLvlSn, corrMethod, failAC, dispCN, ...
                opfSolver, pfSolver, opfLSactive, sn, hr, cp );

            %% Record the DNS for each set of contingencies "sn" 
            dnsTotal(:,sn) = dnsBusSn + opfLSactive;

            %% Record tripped lines for each set of contingencies "sn"
            numLTTotal(:,sn) = numLT;

            %% Record line impact to DNS for each set of contingencies "sn"
            dnsLineTotal = dnsLineTotal + dnsLine;
            
            %% Record the frequency of line overload for all "sn" set of initial contingencies
            freqLineTotal = freqLineTotal + freqLine;
            
            %% Record the frequency of bus undervoltage violation for all "sn" set of initial contingencies
            underVoltTotal = underVoltTotal + underVolt;
            
            %% Record the frequency of bus overvoltage violation for all "sn" set of initial contingencies
            overVoltTotal = overVoltTotal + overVolt;
            
            %% Record the cascading stages
            % Update the stages for each set of contingencies "sn"
            outStgTotal{sn} = outageStage;
            % Update the DNS for each set of contingencies "sn"
            dnsStgTotal{sn} = dnsBusStage;

            %% The reserves utilization for each set of contingencies "sn"
            rvrUsedTotal(:,:,sn)   = rvrUsed;
            reserveDemandTotal{sn} = reserveDemand;

            %% Record the tie lines tripped for each set of contingencies "sn"
            tieFail(:,sn) = tieTrip;
            
            %% Record the conditional value at risk for each set of contingencies "sn"
            cVar(sn) = cVarTemp;
            
            %% Record the tripping of lines adjacent to tie lines for each set of contingencies "sn"
            adjFail(sn) = adjTrip;

            %% Record OLTC diagnostics for each set of contingencies "sn"
            oltcDiagTotal{sn} = oltcDiag;
            
        end
    end

    %% Construct the results data structure
    results.dnsMwBus               = dnsTotal;         % DNS in MW, per bus
    results.numLineTripped         = numLTTotal;       % num of line tripped
    results.dnsLine                = dnsLineTotal;     % line/transformer impact to load shedded, All
    results.freqLine               = freqLineTotal;    % frequency of line/transformer overload
    results.underVoltage           = underVoltTotal;   % frequency of bus undervoltage violation
    results.overVoltage            = overVoltTotal;    % frequency of bus overvoltage violation
    results.stageTotal.outage      = outStgTotal;      % all stages for all the nC initial contingencies
    results.stageTotal.dnsBusStage = dnsStgTotal;      % all the DNS at each stage for all the nC initial contingencies
    results.reserveDemand = reserveDemandTotal;
    results.reserveReferenceUpMW = max([0;mpcInitial.gen(mpcInitial.gen(:,GEN_STATUS)==1,PG)]);
    results.rvrUsed                = rvrUsedTotal;     % the usage of reserves types
    results.tieFail                = tieFail;          % the number of failed tie lines
    results.cVar                   = cVar;             % the conditional value at risk
    results.adjFail                = adjFail;          % the number of failed adjacent lines
    if oltcDiagnosticsOn
        results.oltcDiagnostics    = OLTCDiagnostics.aggregateRuns(oltcInit, oltcDiagTotal);
    end
end
