classdef MPTool
% A wrapper for MATPOWER PF and OPF functions, handling AC and DC branches
% The warper also contains other support function, notations, and
% codification of plants per type/technology

%% History of changes/modifications/upgrades
% When              % Who                     % What
% 00.05.2025        B.Akbari                  Created
% 11.05.2026        B.Gjorgiev                Added OLTC branch columns and preserved branch extensions during MATPOWER calls
% 22.10.2026        B.Gjorgiev                Cleared offline converter flows and DC callbacks after joining (assisted by Codex, Astra 6.0)

    %% Set methods and properties
    methods (Static)
        % Run AC PF
        function mpc = runPF(mpc, varargin)
            if exist('OLTCControl', 'class') == 8 && OLTCControl.isEnabled(mpc)
                % With OLTC
                mpc = OLTCControl.runPF(mpc, varargin{:});
            else
                % Without OLTC
                mpc = MPTool.runPFBase(mpc, varargin{:});
            end
        end
        
        % Run the baseline AC PF (no OLTC)
        function mpc = runPFBase(mpc, varargin)
            mpc = MPTool.runMatpower(mpc, @runpf, varargin{:});
        end
        
        % Run DC PF
        function mpc = runDcPF(mpc, varargin)
            mpc = MPTool.runMatpower(mpc, @rundcpf, varargin{:});
        end
        
        % Run AC OPF
        function mpc = runOPF(mpc, varargin)
            mpc = MPTool.runMatpower(mpc, @runopf, varargin{:});
        end
        
        % Run DC OPF
        function mpc = runDcOPF(mpc, varargin)
            mpc = MPTool.runMatpower(mpc, @rundcopf, varargin{:});
        end
        
        % Split AC and DC branches into two matrices
        function mpc = splitBranches(mpc) 
            mpc = MPTool.ensureBranchColumns(mpc);
            isDc = MPTool.getBranchType(mpc.branch);
            if any(isDc)
                Branch = MPTool.tabulate(mpc.branch, MPTool.brch); % Convert branch matrix to a table
                AcBranch = Branch(~isDc, :);
                mpc.branch = AcBranch{:, :};

                DcBranch = Branch(isDc, :);

                % Rearrange DcBranch according to the column order of the dcline branch matrix
                DcLine = MPTool.tabulate(DcBranch, MPTool.dcl);  % Convert dcline matrix to a table

                if isfield(mpc, "dcline")
                    DcLine0 = MPTool.tabulate(mpc.dcline, MPTool.dcl); % Convert existing dcline matrix to a table
                    DcLine = [DcLine0; DcLine]; % Concatenate DC lines found in dcline and branch
                end

                mpc.dcline = DcLine{:, :};
            end
            if isfield(mpc, "dcline") && ~toggle_dcline(mpc, 'status')
                mpc = toggle_dcline(mpc, 'on'); % Activate DC lines for MATPOWER simulation
            end
        end
        
        % Join AC and DC branches into a single matrix
        function [mpc,idx] = joinBranches(mpc) 
            % Initialize
            idx = [];
            %Join the AC and DC branches
            if isfield(mpc, "dcline")
                % Convert branch matrix to a table
                AcBranch = MPTool.tabulate(mpc.branch, MPTool.brch); 
                % Convert dcline matrix to a table
                DcLine   = MPTool.tabulate(mpc.dcline, MPTool.dcl);  

                % Rearrange DcLine according to the column order of the AC-DC branch matrix
                DcBranch = MPTool.tabulate(DcLine, MPTool.brch);
                DcBranch.TYPE(:) = 1;
                
                % Combine the candidates
                Branch = [AcBranch; DcBranch];
                
                % Sort branches based on bus numbers, as expected by functions such as findIndex 
                [Branch,idx] = sortrows(Branch, ["F_BUS", "T_BUS"]);
                
                % Assign the combined candidates to the mpc
                mpc.branch = Branch{:, :};
                
                % Remove the dcline
                if toggle_dcline(mpc, 'status')
                    mpc = toggle_dcline(mpc, 'off');
                end
                mpc = rmfield(mpc, 'dcline');
            end
        end

        % Join the AC and DC candidate branches into a single matrix
        function mpc = joinBranchesCand(mpc)
            if isfield(mpc, "branchCand") && isfield(mpc, "dclineCand")
                % Convert branch matrix to a table
                AcBranchCand = MPTool.tabulate(mpc.branchCand, MPTool.brch);
                % Convert dcline matrix to a table
                DcLineCand   = MPTool.tabulate(mpc.dclineCand, MPTool.dcl);  
                % Rearrange DcLine according to the column order of the AC-DC branch matrix
                DcBranchCand = MPTool.tabulate(DcLineCand, MPTool.brch);
                DcBranchCand.TYPE(:) = 1;
                
                % Combine the candidates
                BranchCand = [AcBranchCand; DcBranchCand];

                % Sort branches based on bus numbers, as expected by functions such as findIndex 
                BranchCand = sortrows(BranchCand, ["F_BUS", "T_BUS"]);
                
                % Assign the combined candidates to the mpc
                mpc.branchCand = BranchCand{:, :};
                
                % Remove the dclineCand
                mpc = rmfield(mpc, 'dclineCand');

            elseif ~isfield(mpc, "branchCand") && isfield(mpc, "dclineCand")
                % Convert dcline matrix to a table
                DcLineCand   = MPTool.tabulate(mpc.dclineCand, MPTool.dcl);  
                % Rearrange DcLine according to the column order of the AC-DC branch matrix
                DcBranchCand = MPTool.tabulate(DcLineCand, MPTool.brch);
                DcBranchCand.TYPE(:) = 1;

                % Sort branches based on bus numbers, as expected by functions such as findIndex 
                BranchCand = sortrows(DcBranchCand, ["F_BUS", "T_BUS"]);
                
                % Assign the combined candidates to the mpc
                mpc.branchCand = BranchCand{:, :};
                
                % Remove the dclineCand
                mpc = rmfield(mpc, 'dclineCand');
            end
        end
        
        % Remove the DC lines from the branch matrix
        function mpc = removeDcBranches(mpc)
            removedDc = false;

            if isfield(mpc, "dcline")
                mpc = rmfield(mpc, 'dcline');
                removedDc = true;
            end

            Branch = MPTool.tabulate(mpc.branch, MPTool.brch); % Convert branch matrix to a table
            isDc = logical(Branch.TYPE);
            AcBranch = Branch(~isDc, :);
            mpc.branch = AcBranch{:, :};
            if any(isDc)
                removedDc = true;
            end

            if removedDc
                disp("NOTE: The DC lines in the network data are neglected.")
            end
        end

        function isDc = getBranchType(branch)
            if size(branch, 2) >= MPTool.brch.TYPE
                isDc = branch(:, MPTool.brch.TYPE) == 1; % is DC
            else
                isDc = false(size(branch, 1), 1);
            end
        end

        function mpc = ensureBranchColumns(mpc)
            % Ensure that all Cascades branch columns exist in the mpc.
            % Missing columns are initialized to zero.
            nCol = MPTool.nBranchColumns();
            if isfield(mpc, "branch") && size(mpc.branch, 2) < nCol
                mpc.branch(:, nCol) = 0;
            end
            if isfield(mpc, "branchCand") && size(mpc.branchCand, 2) < nCol
                mpc.branchCand(:, nCol) = 0;
            end
        end
    end

    methods (Static, Access=private)
        function mpc = runMatpower(mpc, solver, varargin)
            hasOltc = isfield(mpc, "oltc");
            if hasOltc
                oltc = mpc.oltc;
            end
            mpc = MPTool.splitBranches(mpc);
            extCols = MPTool.getBranchExtensions(mpc.branch);
            mpc = solver(mpc, varargin{:});
            if hasOltc
                mpc.oltc = oltc;
            end
            mpc.branch = MPTool.restoreBranchExtensions(mpc.branch, extCols);
            [mpc,~] = MPTool.joinBranches(mpc);
            mpc = MPTool.ensureBranchColumns(mpc);
            % MATPOWER retains input setpoints for offline DC lines.
            mpc.branch(mpc.branch(:,MPTool.brch.BR_STATUS)==0, ...
                MPTool.brch.PF:MPTool.brch.QT) = 0;
        end

        function extCols = getBranchExtensions(branch)
            % Keep columns that are not modified by MATPOWER PF/OPF solvers.
            firstExtCol = MPTool.brch.MU_ANGMAX + 1;
            if size(branch, 2) >= firstExtCol
                extCols = branch(:, firstExtCol:end);
            else
                extCols = [];
            end
        end

        function branch = restoreBranchExtensions(branch, extCols)
            firstExtCol = MPTool.brch.MU_ANGMAX + 1;
            if isempty(extCols) || size(branch, 1) ~= size(extCols, 1)
                return
            end

            lastExtCol = firstExtCol + size(extCols, 2) - 1;
            if size(branch, 2) < lastExtCol
                branch(:, lastExtCol) = 0;
            end
            branch(:, firstExtCol:lastExtCol) = extCols;
        end

        function nCol = nBranchColumns()
            nCol = numel(fieldnames(MPTool.brch));
        end

        function Table = tabulate(matrix, Struct)
            % If "matrix" is a double, convert it to a table with columns specified in "Struct"
            % If "matrix" is a table,  rearrange the columns according to the column order of "Struct"
            [nRow, nCol] = size(matrix);

            varNames = fieldnames(Struct);
            nVar = numel(varNames);
            data = zeros(nRow, nVar);

            if isa(matrix, "double")
                nCopy = min(nCol, nVar);
                data(:, 1:nCopy) = matrix(:, 1:nCopy);
            elseif isa(matrix, "table")
                [~, i1, i2] = intersect(varNames, matrix.Properties.VariableNames);
                data(:, i1) = matrix{:, i2};
            end
            Table = array2table(data, 'VariableNames', varNames);
        end
    end

    properties (Constant)
        brch = struct(            ... % named column indices to the AC-DC branch matrix
            'F_BUS',           1, ... % AC & DC, f, from bus number
            'T_BUS',           2, ... % AC & DC, t, to bus number
            'BR_R',            3, ... % Only AC, r, resistance (p.u.)
            'BR_X',            4, ... % Only AC, x, reactance (p.u.)
            'BR_B',            5, ... % Only AC, b, total line charging susceptance (p.u.)
            'RATE_A',          6, ... % Only AC, rateA, MVA rating for winter
            'RATE_B',          7, ... % Only AC, rateB, MVA rating for spring and fall
            'RATE_C',          8, ... % Only AC, rateC, MVA rating for summer
            'TAP',             9, ... % Only AC, ratio, transformer off nominal turns ratio
            'SHIFT',          10, ... % Only AC, angle, transformer phase shift angle (degrees)
            'BR_STATUS',      11, ... % AC & DC, initial branch status, 1 - in service, 0 - out of service
            'ANGMIN',         12, ... % Only AC, minimum angle difference, angle(Vf) - angle(Vt) (degrees)
            'ANGMAX',         13, ... % Only AC, maximum angle difference, angle(Vf) - angle(Vt) (degrees)
            'PF',             14, ... % AC & DC, real power injected at "from" bus end (MW)
            'QF',             15, ... % AC & DC, reactive power injected at "from" bus end (MVAr)
            'PT',             16, ... % AC & DC, real power injected at "to" bus end (MW)
            'QT',             17, ... % AC & DC, reactive power injected at "to" bus end (MVAr)
            'MU_SF',          18, ... % Only AC, Kuhn-Tucker multiplier on MVA limit at "from" bus (u/MVA)
            'MU_ST',          19, ... % Only AC, Kuhn-Tucker multiplier on MVA limit at "to" bus (u/MVA)
            'MU_ANGMIN',      20, ... % Only AC, Kuhn-Tucker multiplier lower angle difference limit (u/degree)
            'MU_ANGMAX',      21, ... % Only AC, Kuhn-Tucker multiplier upper angle difference limit (u/degree)
            'COST',           22, ... % AC & DC, Upgrade cost per length or per transformer (currency/km or currency)
            'LENGTH',         23, ... % AC & DC, Line length or transformer count (km or 1)
            'TYPE',           24, ... % AC & DC, branch type, 0 - AC, 1 - DC
            'VF',             25, ... % Only DC, voltage setpoint at "from" bus (p.u.)
            'VT',             26, ... % Only DC, voltage setpoint at  "to"  bus (p.u.)
            'PMIN',           27, ... % Only DC, lower limit on PF (MW flow at "from" end)
            'PMAX',           28, ... % Only DC, upper limit on PF (MW flow at "from" end)
            'QMINF',          29, ... % Only DC, lower limit on MVAr injection at "from" bus
            'QMAXF',          30, ... % Only DC, upper limit on MVAr injection at "from" bus
            'QMINT',          31, ... % Only DC, lower limit on MVAr injection at  "to"  bus
            'QMAXT',          32, ... % Only DC, upper limit on MVAr injection at  "to"  bus
            'LOSS0',          33, ... % Only DC, constant term of linear loss function (MW)
            'LOSS1',          34, ... % Only DC, linear term of linear loss function (MW)
            'MU_PMIN',        35, ... % Only DC, Kuhn-Tucker multiplier on lower flow lim at "from" bus (u/MW)
            'MU_PMAX',        36, ... % Only DC, Kuhn-Tucker multiplier on upper flow lim at "from" bus (u/MW)
            'MU_QMINF',       37, ... % Only DC, Kuhn-Tucker multiplier on lower VAr lim at "from" bus (u/MVAr)
            'MU_QMAXF',       38, ... % Only DC, Kuhn-Tucker multiplier on upper VAr lim at "from" bus (u/MVAr)
            'MU_QMINT',       39, ... % Only DC, Kuhn-Tucker multiplier on lower VAr lim at  "to"  bus (u/MVAr)
            'MU_QMAXT',       40, ... % Only DC, Kuhn-Tucker multiplier on upper VAr lim at  "to"  bus (u/MVAr)
            'OLTC_ENABLED',   41, ... % Only AC, 1 if transformer voltage control is enabled
            'OLTC_REG_BUS',   42, ... % Only AC, regulated bus number
            'OLTC_V_SET',     43, ... % Only AC, regulated voltage setpoint (p.u.)
            'OLTC_DEADBAND',  44, ... % Only AC, voltage control deadband (p.u.)
            'OLTC_TAP_STEP',  45, ... % Only AC, discrete tap step size (p.u. ratio)
            'OLTC_TAP_MIN',   46, ... % Only AC, minimum tap ratio
            'OLTC_TAP_MAX',   47, ... % Only AC, maximum tap ratio
            'OLTC_DVDTAP',    48, ... % Only AC, local dV/dTap sensitivity at the regulated bus
            'OLTC_TAP_MOVES', 49, ... % Only AC, cumulative tap moves in the current simulation state
            'OLTC_LAST_MOVE', 50  );  % Only AC, last tap move direction (-1, 0, 1)

        dcl = struct(         ... % named column indices to the dcline matrix
            'F_BUS',       1, ... % f, "from" bus number
            'T_BUS',       2, ... % t,  "to"  bus number
            'BR_STATUS',   3, ... % initial dcline status, 1 - in service, 0 - out of service
            'PF',          4, ... % MW flow at "from" bus ("from" -> "to")
            'PT',          5, ... % MW flow at  "to"  bus ("from" -> "to")
            'QF',          6, ... % MVAr injection at "from" bus ("from" -> "to")
            'QT',          7, ... % MVAr injection at  "to"  bus ("from" -> "to")
            'VF',          8, ... % voltage setpoint at "from" bus (p.u.)
            'VT',          9, ... % voltage setpoint at  "to"  bus (p.u.)
            'PMIN',       10, ... % lower limit on PF (MW flow at "from" end)
            'PMAX',       11, ... % upper limit on PF (MW flow at "from" end)
            'QMINF',      12, ... % lower limit on MVAr injection at "from" bus
            'QMAXF',      13, ... % upper limit on MVAr injection at "from" bus
            'QMINT',      14, ... % lower limit on MVAr injection at  "to"  bus
            'QMAXT',      15, ... % upper limit on MVAr injection at  "to"  bus
            'LOSS0',      16, ... % constant term of linear loss function (MW)
            'LOSS1',      17, ... % linear term of linear loss function (MW)
            'MU_PMIN',    18, ... % Kuhn-Tucker multiplier on lower flow lim at "from" bus (u/MW)
            'MU_PMAX',    19, ... % Kuhn-Tucker multiplier on upper flow lim at "from" bus (u/MW)
            'MU_QMINF',   20, ... % Kuhn-Tucker multiplier on lower VAr lim at "from" bus (u/MVAr)
            'MU_QMAXF',   21, ... % Kuhn-Tucker multiplier on upper VAr lim at "from" bus (u/MVAr)
            'MU_QMINT',   22, ... % Kuhn-Tucker multiplier on lower VAr lim at  "to"  bus (u/MVAr)
            'MU_QMAXT',   23, ... % Kuhn-Tucker multiplier on upper VAr lim at  "to"  bus (u/MVAr)
            'COST',       24, ... % Upgrade cost per length (currency/km)
            'LENGTH',     25  );  % Line length (km)
    end

end
