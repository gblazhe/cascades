classdef dataValidation
% DATAVALIDATION provides shared preparation and checks for Cascades inputs.
% The static methods may apply explicit defaults to recognized missing
% values and report questionable source data. They do not repair non-missing
% values because the interface cannot infer the intended engineering limits.
% Keeping these operations in one class lets each caller apply the same
% rules.

%% History of changes/modifications/upgrades
% When              % Who                     % What
% 24.07.2026        B.Gjorgiev                Created
% 29.07.2026        B.Gjorgiev                Added generator reactive-power defaults

    methods (Static)
        %% Prepare missing generator reactive-power limits
        function gen = prepareReactivePowerLimits(gen)
            % PREPAREREACTIVEPOWERLIMITS completes missing QMAX and QMIN values.
            %
            % Input:
            %   gen          MATPOWER/Cascades generator matrix.
            %
            % Output:
            %   gen          Generator matrix with zero QMAX and QMIN values
            %                replaced using the typical power factor.
            %
            % Zero limits are treated as missing interface data. Dispatchable
            % and non-dispatchable generators use power factors of 0.80 and
            % 0.95, respectively. A missing QMIN is set symmetrically from
            % the prepared QMAX. Supplied nonzero limits are preserved.

            [~, ~, ~, QMAX, QMIN, ~, ~, ~, PMAX, ~, ~, ~, ~, ...
                ~, ~, ~, ~, ~, ~, ~, ~, ~, ~, ~, ~, DIS] = idxGen;

            missingQmax = gen(:,QMAX) == 0;
            missingQmin = gen(:,QMIN) == 0;
            missingDispatchable = missingQmax & gen(:,DIS) == 1;
            missingNonDispatchable = missingQmax & gen(:,DIS) == 0;

            pfGDI = 0.80; % power factor for dispatchable units
            pfGND = 0.95; % power factor for non-dispatchable units
            gen(missingDispatchable,QMAX) = tan(acos(pfGDI)) * ...
                gen(missingDispatchable,PMAX);
            gen(missingNonDispatchable,QMAX) = tan(acos(pfGND)) * ...
                gen(missingNonDispatchable,PMAX);
            gen(missingQmin,QMIN) = -gen(missingQmin,QMAX);
        end

        %% Prepare and validate bus voltage limits
        function bus = prepareVoltageLimits(bus, busInfoTable)
            % PREPAREVOLTAGELIMITS applies known defaults and validates the
            % resulting MATPOWER bus voltage limits.
            %
            % Inputs:
            %   bus          MATPOWER bus matrix.
            %   busInfoTable Optional metadata table containing NodeNum and
            %                NodeID for more informative warnings.
            %
            % Output:
            %   bus          Input bus matrix with only missing zero VMIN
            %                and VMAX values replaced by configured defaults.
            %
            % Nonzero limits are retained because this method cannot infer
            % whether a supplied engineering limit is correct. Structurally
            % suspicious values are reported after the defaults are applied.

            if nargin < 2
                busInfoTable = [];
            end

            [~, ~, ~, ~, ~, ~, ~, ~, ~, ~, ~, ~, ~, ~, ~, ...
                VMAX, VMIN] = idx_bus;
            voltLimit = typicalValues.voltLmitValues;

            % A zero limit represents missing data, so replace it with the
            % corresponding configured default.
            bus(bus(:,VMIN)==0,VMIN) = voltLimit(1);
            bus(bus(:,VMAX)==0,VMAX) = voltLimit(2);

            % Optional rules for enforcing a minimum voltage-limit range:
            % If Vmin is larger than the configured lower-limit default
            % bus(bus(:,VMIN)>voltLimit(1),VMIN) = voltLimit(1);
            % If Vmax is smaller than the configured upper-limit default
            % bus(bus(:,VMAX)<voltLimit(2),VMAX) = voltLimit(2);

            % Validate the resulting limits without changing nonzero values.
            dataValidation.warnSuspiciousVoltageLimits(bus,busInfoTable);
        end

        %% Warn about suspicious bus voltage limits
        function warnSuspiciousVoltageLimits(bus, busInfoTable)
            % WARNSUSPICIOUSVOLTAGELIMITS checks MATPOWER bus voltage limits.
            %
            % Inputs:
            %   bus          MATPOWER bus matrix. The BUS_I, VMAX, and VMIN
            %                columns are used by this check.
            %   busInfoTable Optional metadata table containing NodeNum and
            %                NodeID. It is used only to add names to the
            %                warning; the check also works without it.
            %
            % Missing limits represented by zero should be replaced with
            % configured defaults before this method is called. Remaining
            % values are reported as suspicious when either limit is NaN,
            % infinite, non-positive, or when VMIN is not lower than VMAX.
            % All affected buses are combined in one warning. The input bus
            % matrix and metadata are never modified.

            % Bus metadata are optional because standard MATPOWER files do
            % not necessarily provide a bus information table.
            if nargin < 2
                busInfoTable = [];
            end

            % Use MATPOWER's named column indices rather than hard-coded
            % positions so the validation remains aligned with its format.
            [~, ~, ~, ~, BUS_I, ~, ~, ~, ~, ~, ~, ~, ~, ~, ~, ...
                VMAX, VMIN] = idx_bus;

            % Identify only structurally suspicious limits. Values that are
            % merely tighter than typicalValues are intentionally retained
            % without a warning because they may be valid source data.
            vMin = bus(:,VMIN);
            vMax = bus(:,VMAX);
            suspiciousVoltLimit = isnan(vMin) | isinf(vMin) | ...
                                  isnan(vMax) | isinf(vMax) | ...
                                  vMin <= 0 | vMax <= 0 | vMin >= vMax;
            suspiciousBusIdx = find(suspiciousVoltLimit);

            % Avoid producing output for valid input data.
            if isempty(suspiciousBusIdx)
                return
            end

            % Build one detail line per affected bus. Bus names improve the
            % source-data diagnosis but are not required for the validation.
            warningDetails = cell(numel(suspiciousBusIdx),1);
            for i = 1 : numel(suspiciousBusIdx)
                busIdx = suspiciousBusIdx(i);
                busNum = bus(busIdx,BUS_I);
                busName = dataValidation.getBusName(busNum,busInfoTable);
                warningDetails{i} = sprintf( ...
                    'Bus %g (%s): VMIN = %.6g p.u., VMAX = %.6g p.u.', ...
                    busNum,busName,vMin(busIdx),vMax(busIdx));
            end

            % A stable warning identifier lets callers test, filter, or
            % selectively configure this diagnostic in MATLAB.
            warning('Cascades:SuspiciousVoltageLimits', ...
                ['Suspicious bus voltage limits found. Expected finite, positive ' ...
                 'values with VMIN < VMAX. Validation did not change the ' ...
                 'reported limits; verify the source data before running ' ...
                 'Cascades:\n%s'], ...
                 strjoin(warningDetails,newline));
        end
    end

    methods (Static, Access = private)
        %% Get a bus name from the optional bus information table
        function busName = getBusName(busNum, busInfoTable)
            % Match by the external MATPOWER bus number rather than table
            % row position. This prevents a reordered metadata table from
            % assigning the wrong name to a warning.
            busName = '<unknown>';
            if ~istable(busInfoTable) || ...
                    ~all(ismember({'NodeNum','NodeID'}, ...
                    busInfoTable.Properties.VariableNames))
                return
            end

            [hasBusInfo,busInfoIdx] = ismember(busNum,busInfoTable.NodeNum);
            if ~hasBusInfo
                return
            end

            % Empty or missing names fall back to <unknown>, while BUS_I is
            % still included in the warning as the stable identifier.
            nodeID = string(busInfoTable.NodeID(busInfoIdx));
            if ~ismissing(nodeID) && strlength(nodeID) > 0
                busName = char(nodeID);
            end
        end
    end
end
