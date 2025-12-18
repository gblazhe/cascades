function [ mpcInitial, opfLS, resultsInitial ] = corACOPF( mpcInitial, opfLS, resultsInitial, opfS, pfS, opfSolver, hr, perfLS, PD, QD )
%CORACOPF performs load shedding if the AC OPF does not converge

% Inputs:
% mpcIsland         the mpc data structure of the current island
% opfLS             the initial load shedding [Nbus x 1]
% resultsInitial    the results from the AC OPF
% opfS              the selected OPF solver
% pfS               the selected PF solver
% opfSolver         the OPF solver settings

% Outputs: 
% mpcInitial        the mpcInitial after the load shedding
% resultsInitial    the results from the AC OPF
% opfLS             the load shedding due to non-convergence

%% History of changes/modifications/upgrades
% When              % Who               % What
% 07.01.2020        B. Gjorgiev         Created

    %% Initialize
    if perfLS == 1
        if ~resultsInitial.success
            % Perform load shedding
            lsStep           = 0.05; % 5(%)
            curDemTot        = mpcInitial.bus(:,PD:QD);
            curDem           = mpcInitial.bus(:,PD:QD);
            curDem(curDem<0) = 0; % remove the imports
            for i = 1 : floor(1/lsStep)
                opfLS                   = i * lsStep * curDem;
                mpcInitial.bus(:,PD:QD) = curDemTot - opfLS;
                [ resultsInitial ]      = runSolvACOPF( mpcInitial, opfS, pfS, opfSolver );
                if resultsInitial.success,  break;  end
            end
            disp(['WARNING: Load shedding is performed at hour ', num2str(hr), ' due to AC OPF non-convergence!' ])
        end
    end
end