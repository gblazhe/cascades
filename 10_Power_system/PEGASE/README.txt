The OPF convergence is challenging for the different loading conditions.
The best convergence is achieved with IPOPT.

To avoid AC-OPF redispatch convergence issues, in cfsAC.m chnage chnage 
the flag to 3 as in the example:
""""
% AC convergence correction method
    corrMethod = 3;
    % 1 favorize load shedding over AC OPF (Default!)
    % 2 favorize AC OPF over load shedding
    % 3 do not use AC OPF as measure
    % 4 use Method 1 after performing AC OPF with fixed Pg
    % NOTE: More info is available in corrACPF.m
""""

The solver can be chnaged in cfsAC.m (cfsDC.m) in the 02_CFS_model_AC_&_DC
""""
% Set AC OPF solver (optimizer)
    opfS = 'ipopt';
    % opf.ac.solver    'NR'   (AC PF solver)
    % [ 'mips'     - MATPOWER Interior Point Solver - DEFAULT optimizer ]
    % [ 'fmincon'  - MATLAB Optimization Toolbox ] 
    % [ 'ipopt'    - From OPTI toolbox ]
""""