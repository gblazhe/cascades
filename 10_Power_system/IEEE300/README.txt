The OPF convergence is challenging for the different loading conditions.
The best convergence is achieved with IPOPT.
The solver can be chnaged in cfsAC.m (cfsDC.m) in the 02_CFS_model_AC_&_DC
""""
% Set AC OPF solver (optimizer)
    opfS = 'ipopt';
    % opf.ac.solver    'NR'   (AC PF solver)
    % [ 'mips'     - MATPOWER Interior Point Solver - DEFAULT optimizer ]
    % [ 'fmincon'  - MATLAB Optimization Toolbox ] 
    % [ 'ipopt'    - From OPTI toolbox ]
""""