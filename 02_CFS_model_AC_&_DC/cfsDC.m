function [ results ] = cfsDC( mpcInitial, cp, contBranchListHr, contGenListHr, contGenListDerHr, hr )
% CFSACSET sets the execution of the cascading simulations using DC power 
% flows. It is executed for each loading condition.

% This function simulates cascading failures using DC power flow
% It performs:
% 1) DC OPF if the dispatch is not provided
% 2) DC PF
% 3) Islands detection
% 4) Frequency control: (1) using provided reserves, (2) using all available generation
% 5) Under frequency load shedding (UFLS)
% 6) Overload check

% It has two dispatch options:
% 1) Uses the power dispatch and reserves scheduling as an input
% 2) Calculates the power dispatch using runopf.m from Matpower

% Inputs:
% mpcInitial    a data structure containing all of the power system data
% seContHr      the set of contingency for the current hour (load)
% hr            the simulation hour
% reservIn      the type of reserves input

% Outputs:
% results        a data structure containing all relevant results from the CFS at the current hour (load)

%% History of changes/modifications/upgrades
% When              % Who               % What
% 00.00.2018        B. Gjorgiev         Created
% 17.01.2020        B. Gjorgiev         Major restructuring to make possible parallelization based on the contingencies
% 23.04.2021        A. Stankovski       Minor modifications, added flags for frequency deviation, AFC and overload correction
% 05.07.2023        B. Gjorgiev         Updated with line rating adjustment for OPF
% 31.08.2023        B. Gjorgiev         Reduced the number of input arguments in the cfsDCrun.m function
% 21.10.2026        B. Gjorgiev         Sized bus results by row count (assisted by Codex, Astra 6.0)
% 22.10.2026        B. Gjorgiev         Added MIPS fallback when IPOPT is unavailable (assisted by Codex, Astra 6.0)
% 25.10.2026        B. Gjorgiev         Identified pre-event radial pockets per DC operating hour (assisted by Codex, Astra 6.0)
% 06.11.2026        B. Gjorgiev         Added observational balancing records (assisted by Codex, Astra 6.0)
% 15.11.2026        B. Gjorgiev         Established scheduled exchanges once per operating hour (assisted by Codex, Astra 6.0)
% 16.11.2026        B. Gjorgiev         Honored the configured MATPOWER core in dispatch and initial flow (assisted by Codex, Astra 6.0)
    
    %% Check zone merging consistency
    if any(cp.fcMethod == [2 3]) && cp.zoneCoeff <= 0
        error('Cascades:UnmergedZonesUnsupported', ...
            'Zonal control requires a positive zoneCoeff (recommended: 10, i.e. 10%%).')
    end

    %% Flags / Settings
    % Perform load shedding if non of the available solvers for DC OPF converge
    perfLS = 1;
    % 0 do not perform load shedding
    % 1 perform load shedding

    % Account for the load shedding during DC OPF
    dccLS = 1;
    % 0 do not account for the load shedding
    % 1 account for the load shedding
    
    % Perform an AC OPF to dispatch the generators, then convert it to DC
    convACDC = 0;
    % 0 do not perform AC OPF (Default)
    % 1 perform AC OPF
    % This can be beneficial in events where the DC dispatch drastically
    % differs from AC OPF.
    
    % Set AC OPF options (Only if convACDC = 1)
    mpopt = initMPOptions(cp.legacyMatpower,0);
    opfACSolver = mpoption(mpopt, 'opf.ac.solver', 'mips', 'pf.alg', 'NR');
    % Initialize load shedding due to AC OPF non-convergence
    opfLSAC = zeros(size(mpcInitial.bus,1),2);

    % Set DC OPF solver (optimizer)
    opfS = 'ipopt';
    if ~have_fcn(opfS)
        opfS = 'mips'; % Built-in fallback also used by corrective OPF
    end
    % opf.dc.solver  
    % [ 'GUROBI' - Gurobi solver                     - Academic license   ]
    % [ 'MIPS'   - DEFAULT optimizer                 - from MATPOWER      ] 
    % [ 'IPOPT'  - An interior point optimizer       - from OPTI toolbox  ]
    % [ 'CLP'    - COIN-OR Linear Programming solver - from OPTI toolbox  ]
    % [ 'GLPK'   - GNU Linear Programming Kit        - from OPTI toolbox  ] % Only for LP, not QP problems

    % Set DC OPF options
    opfSolver = mpoption(mpopt, 'opf.dc.solver', opfS);

    % Initialize load shedding due to DC OPF non-convergence
    opfLS = zeros(size(mpcInitial.bus,1),1);

    %% Initialize the mpc structure
    % Get input parameters
    reservIn = cp.reservIn;
    parall   = cp.parall;
    
    % Define constants for indexing data
    defineConstants; %from Matpower, modified for this algorithm
    % NOTE! Avoid calling this script within for loops, it is affecting the speed significantly.

    % The active load per bus at the selected hour (hr)
    mpcInitial.bus(:,PD) = mpcInitial.hourlyDemandBus(:,hr);

    % If dispatchable and no non-dispatchable unit power output do not exist
    if isempty(mpcInitial.powerOutputDI) && isempty(mpcInitial.powerOutputND)
        if convACDC == 0
            % Run DC OPF
            [ resultsInitial ] = runSolvDCOPF( mpcInitial, opfS, opfSolver );

            % Perform Load shedding if DC OPF does not converge
            [ mpcInitial, opfLS, resultsInitial ] = corDCOPF( mpcInitial, opfLS, resultsInitial, opfS, opfSolver, hr, perfLS, PD );

            mpcInitial = updateSetpoints(mpcInitial, resultsInitial);
        
            % Used power flow method
            mpcInitial.disMethod = 'DC';
        else
            % Run AC OPF
            [ resultsInitial ] = runSolvACOPF( mpcInitial, 'mips', 'NR', opfACSolver );

            % Perform Load shedding if AC OPF does not converge
            [ mpcInitial, opfLS, resultsInitial ] = corACOPF( mpcInitial, opfLSAC, resultsInitial, 'mips', 'NR', opfACSolver, hr, perfLS, PD, QD );

            mpcInitial = updateSetpoints(mpcInitial, resultsInitial);

            % Used power flow method
            mpcInitial.disMethod = 'AC';
        end

    % If dispatchable unit power output do not exist, and non-dispatchable unit power output exists
    elseif isempty(mpcInitial.powerOutputDI) && ~isempty(mpcInitial.powerOutputND)
        % Get the power output of non-dispatchable units
        mpcInitial.gen(mpcInitial.gen(:,DIS)==0,PG)   = mpcInitial.powerOutputND(:,hr);
        % Set the non-dispatchable units max and min equal to the current generation
        mpcInitial.gen(mpcInitial.gen(:,DIS)==0,PMAX) = mpcInitial.powerOutputND(:,hr);
        mpcInitial.gen(mpcInitial.gen(:,DIS)==0,PMIN) = mpcInitial.powerOutputND(:,hr);

        if convACDC == 0
            % Run DC OPF
            [ resultsInitial ] = runSolvDCOPF( mpcInitial, opfS, opfSolver );

            % Perform Load shedding if DC OPF does not converge
            [ mpcInitial, opfLS, resultsInitial ] = corDCOPF( mpcInitial, opfLS, resultsInitial, opfS, opfSolver, hr, perfLS, PD );

            mpcInitial = updateSetpoints(mpcInitial, resultsInitial);
        
            % Used power flow method
            mpcInitial.disMethod = 'DC';
        else
            % Run AC OPF
            [ resultsInitial ] = runSolvACOPF( mpcInitial, 'mips', 'NR', opfACSolver );

            % Perform Load shedding if AC OPF does not converge
            [ mpcInitial, opfLS, resultsInitial ] = corACOPF( mpcInitial, opfLSAC, resultsInitial, 'mips', 'NR', opfACSolver, hr, perfLS, PD, QD );

            mpcInitial = updateSetpoints(mpcInitial, resultsInitial);

            % Used power flow method
            mpcInitial.disMethod = 'AC';
        end
        
    % If dispatchable unit power output exists, and non-dispatchable unit power output do not exist    
    elseif ~isempty(mpcInitial.powerOutputDI) && isempty(mpcInitial.powerOutputND)
        mpcInitial.gen(mpcInitial.gen(:,DIS)==1,PG) = mpcInitial.powerOutputDI(:,hr);
        % NOTE: If load shedding due to DC OPF non convergence exists in the 
        % the creation of the dispatch, it can be assigned here!
        % e.g. opfLS = mpcInitial.opfLS;
    % If both exist
    else
         mpcInitial.gen(mpcInitial.gen(:,DIS)==1,PG) = mpcInitial.powerOutputDI(:,hr);
         mpcInitial.gen(mpcInitial.gen(:,DIS)==0,PG) = mpcInitial.powerOutputND(:,hr);
         % NOTE: If load shedding due to DC OPF non convergence exists in the 
         % the creation of the dispatch, it can be assigned here!
         % e.g. opfLS = mpcInitial.opfLS;
    end

    % Set GEN_STATUS of all units with output zero and no reserves procurement to zero
    % mpc_initial.gen((mpc_initial.gen(:,PG) + sum(mpc_initial.gen(:,R1_POS:R3_NEG),2))==0,GEN_STATUS) = 0;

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
    
    %% Convert AC to DC power dispatch
    if strcmp(mpcInitial.disMethod,'AC') && convACDC==1
        % Call the power dispatch correction function
        [ mpcInitial ] = ac2dc( mpcInitial, PD, PG, QG, PMAX, PMIN, R1_POS, R2_POS );
    end
    
    % Zonal schedules need actual pre-contingency tie flows even when the
    % supplied dispatch contains no power-flow results. Solve once per hour;
    % retain the supplied generation and procurement, not slack redispatch.
    if cp.fcMethod > 1
        initialFlow = MPTool.runDcPF(mpcInitial,mpoption(opfSolver,'VERBOSE',0,'OUT_ALL',0));
        % Mixed AC/HVDC solves may reorder branches. Match endpoints/type;
        % stable ordering distinguishes parallel circuits within each type.
        [~,inputRows] = sortrows([mpcInitial.branch(:,1:2),MPTool.getBranchType(mpcInitial.branch)]);
        [~,flowRows] = sortrows([initialFlow.branch(:,1:2),MPTool.getBranchType(initialFlow.branch)]);
        mpcInitial.branch(inputRows,PF:QT) = initialFlow.branch(flowRows,PF:QT);
    end

    %% Remove unnecessary fields form the mpc_initial data structure
    fields = {'hourlyDemandBus','reserves','powerOutputDI','powerOutputND','disMethod'};
    mpcInitial = rmfield(mpcInitial,fields); %remove unnecessary fields

    %% Account for the load shedding due to DC OPF non-convergence
    if dccLS == 0,  opfLSactive = 0;  else,  opfLSactive = opfLS(:,1);  end
    
    %% Check the line loading
    % calcBranLoading( mpcInitial, PF, PT, QF, QT, RATE_A );
    % NOTE: Use this function only for checks! Otherwise keep it commented.
    
    % Cache topology-only radial pockets once per dispatched operating hour.
    if strcmp(dnsMode(cp),'residual')
        cp.radialPockets = radialLoadPockets(mpcInitial,contBranchListHr);
    end

    %% Initialize cascading simulations
    nBranch = size(mpcInitial.branch, 1);

    nC             = size(contBranchListHr,2);            % the number of contingency sets
    dnsTotal       = zeros(size(mpcInitial.bus,1),nC);    % the load shed for each set of contingencies, total
    numLTTotal     = zeros(nBranch,nC);                   % the number of line tripped, total                      
    outStgTotal    = cell(1,nC);                          % all cascading stages, total 
    dnsStgTotal    = cell(1,nC);                          % the DNS at each stage, total
    dnsLineTotal   = zeros(nBranch,1);                    % the impact of line failures on load shedding, total
    freqLineTotal  = zeros(nBranch,1);                    % the frequency of line overloads, total
    rvrUsedTotal   = zeros(size(mpcInitial.genDI,1),length(R1_POS:R3_NEG),nC); % the reserve utilization due to AFC
    tieFail        = zeros(1, nC);                        % the number of failed tie lines
    cVar           = zeros(1, nC);                        % the conditional value at risk
    adjFail        = zeros(1,nC);                         % the number of failed adjacent lines

    % DC cascade simulation
    reserveDemandTotal = cell(1,nC);
    if parall == 1
        % Start parpool if is not already running
        if isempty(gcp('nocreate')),  parpool(feature('numcores'));  end
        % Turn off the warning on all workers
        pctRunOnAll warning('off','MATLAB:nearlySingularMatrix')
        pctRunOnAll warning('off','MATLAB:SingularMatrix')
        contGenListDerHr1 = contGenListDerHr(1,:);
        contGenListDerHr2 = contGenListDerHr(2,:);
        parfor sn = 1 : nC
            %% Select the contingencies at the current simulation number (sn)
            contBranchListSn    = cell2mat(contBranchListHr(sn));
            contGenListSn       = cell2mat(contGenListHr(sn));
            contGenListDerSn    = cell2mat(contGenListDerHr1(sn));
            contGenListDerLvlSn = cell2mat(contGenListDerHr2(sn));

            %% Run the cascading simulations for the current ("sn") set of contingencies
            [ dnsBusSn, numLT, dnsLine, freqLine, outageStage, dnsBusStage, rvrUsed, tieTrip, cVarTemp, adjTrip, reserveDemand ] = ...
                cfsDCrun( mpcInitial, contBranchListSn, contGenListSn, contGenListDerSn, contGenListDerLvlSn, opfSolver, opfLSactive, cp, hr);

            %% Record the DNS for each set of contingencies "sn"  
            dnsTotal(:,sn) = dnsBusSn + opfLSactive;

            %% Record tripped lines for each set of contingencies "sn"
            numLTTotal(:,sn) = numLT;

            %% Record line impact to DNS for each set of contingencies "sn"
            dnsLineTotal = dnsLineTotal + dnsLine;

            %% Record the frequency of line overload for all "sn" set of initial contingencies
            freqLineTotal = freqLineTotal + freqLine;

            %% Record the cascading stages
            % Update the stages for each set of contingencies "sn"
            outStgTotal{sn} = outageStage;
            % Update the dns for each set of contingencies "sn"
            dnsStgTotal{sn} = dnsBusStage;

            %% The reserves utilization for each set of contingencies "sn"
            rvrUsedTotal(:,:,sn) = rvrUsed;
            reserveDemandTotal{sn} = reserveDemand;
            
            %% Record the tie lines tripped for each set of contingencies "sn"
            tieFail(:,sn) = tieTrip;
            
            %% Record the conditional value at risk for each set of contingencies "sn"
            cVar(sn) = cVarTemp;
            
            %% Record the tripping of lines adjacent to tie lines for each set of contingencies "sn"
            adjFail(sn) = adjTrip;

        end
    else
        for sn = 1 : nC
            %% Select the contingencies at the current simulation number (sn)
            contBranchListSn    = cell2mat(contBranchListHr(sn));
            contGenListSn       = cell2mat(contGenListHr(sn));
            contGenListDerSn    = cell2mat(contGenListDerHr(1, sn));
            contGenListDerLvlSn = cell2mat(contGenListDerHr(2,sn));

            %% Run the cascading simulations for the current ("sn") set of contingencies
            [ dnsBusSn, numLT, dnsLine, freqLine, outageStage, dnsBusStage, rvrUsed, tieTrip, cVarTemp, adjTrip, reserveDemand ] = ...
                cfsDCrun( mpcInitial, contBranchListSn, contGenListSn, contGenListDerSn, contGenListDerLvlSn, opfSolver, opfLSactive, cp, hr);
            
            %% Record the DNS for each set of contingencies "sn"  
            dnsTotal(:,sn) = dnsBusSn + opfLSactive;

            %% Record tripped lines for each set of contingencies "sn"
            numLTTotal(:,sn) = numLT;

            %% Record line impact to DNS for each set of contingencies "sn"
            dnsLineTotal = dnsLineTotal + dnsLine;

            %% Record the frequency of line overload for all "sn" set of initial contingencies
            freqLineTotal = freqLineTotal + freqLine;

            %% Record the cascading stages
            % Update the stages for each set of contingencies "sn"
            outStgTotal{sn} = outageStage;
            % Update the dns for each set of contingencies "sn"
            dnsStgTotal{sn} = dnsBusStage;

            %% The reserves utilization for each set of contingencies "sn"
            rvrUsedTotal(:,:,sn) = rvrUsed;
            reserveDemandTotal{sn} = reserveDemand;
            
            %% Record the tie lines tripped for each set of contingencies "sn"
            tieFail(:,sn) = tieTrip;
            
            %% Record the conditional value at risk for each set of contingencies "sn"
            cVar(sn) = cVarTemp;
            
            %% Record the tripping of lines adjacent to tie lines for each set of contingencies "sn"
            adjFail(sn) = adjTrip;

        end
    end

    %% Construct the results data structure
    results.dnsMwBus               = dnsTotal;         % DNS in MW, per bus
    results.numLineTripped         = numLTTotal;       % num of line tripped
    results.dnsLine                = dnsLineTotal;     % line/transformer impact to load shedded, All
    results.freqLine               = freqLineTotal;    % frequency of line/transformer overload
    results.stageTotal.outage      = outStgTotal;      % all stages for all the nC initial contingencies
    results.stageTotal.dnsBusStage = dnsStgTotal;      % all the DNS at each stage for all the nC initial contingencies
    results.reserveDemand = reserveDemandTotal;
    results.reserveReferenceUpMW = max([0;mpcInitial.gen(mpcInitial.gen(:,GEN_STATUS)==1,PG)]);
    results.rvrUsed                = rvrUsedTotal;     % the usage of reserves types
    results.tieFail                = tieFail;          % the number of failed tie lines
    results.cVar                   = cVar;             % the conditional value at risk
    results.adjFail                = adjFail;          % the number of failed adjacent lines
end
