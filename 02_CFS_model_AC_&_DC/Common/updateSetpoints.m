function mpcInitial = updateSetpoints(mpcInitial, resultsInitial)
% UPDATESETPOINTS updates mpcInitial using OPF setpoints in resultsInitial
% %% History of changes/modifications/upgrades
% When              % Who               % What
% 00.05.2025        B. Akbari           Created
% 01.12.2025        B. Gjorgiev         Modified to keeps the branch flows.
    %% Update the setpoints for PV buses corresponding to generators and DC lines
    mpcInitial.gen = resultsInitial.gen;
    mpcInitial.branch = resultsInitial.branch;

    % Fix active power flow of DC lines
    if isfield(resultsInitial, "dcline")
        mpcInitial.dcline = resultsInitial.dcline;
    end
    %isDc = MPTool.getBranchType(mpcInitial.branch);
    %if any(isDc)
    %    pCols = [MPTool.brch.PF MPTool.brch.PT];
    %    mpcInitial.branch(isDc, pCols) = resultsInitial.branch(isDc, pCols);
    %end
end