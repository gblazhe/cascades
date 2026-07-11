classdef typicalValues
% A wrapper that provides a set of standardized data sets, which are used
% when these are not provided in the input data.

%% History of changes/modifications/upgrades
% When              % Who                     % What
% 07.12.2025        B.Gjorgiev                Created
% 11.05.2026        B.Gjorgiev                Added typical OLTC voltage control values

    %% Set methods and properties
    methods (Static)
        %% Standard values for bus voltage min (VMIN) and max (VMAX)
        function voltLimit = voltLmitValues()
            %            VMIN   VMAX
            voltLimit = [0.92  1.1];
        end

        %% Standard values for UFLS
        function UFLStable = uflsValues()
            % Each row: [lower_limit, upper_limit, shed_factor]
            % The ranges use -delta_f for easier reading
            UFLStable = [
                1.0,  1.3,  0.85;
                1.3,  1.6,  0.75;
                1.6,  1.9,  0.60;
                1.9,  2.5,  0.40
            ]; % The default UFLS table.
        end
        % NOTE: This data is based on Swissgrid transmission code 2013.
        
        %% Typical values (times) for power restoration
        function restTimeTable = restorationTime()
            %  Plow	   Pup	        Time
            restTimeTable = [
                0	    0.1	        0
                0.1	    10	        3.38
                10	    100	        3.68
                100	    300	        21.38
                300	    500	        28.5
                500	    1000	    64.15
                1000	10000000000	102.69
            ]; % The default restoration table
            % NOTE: This data is based on Italian power grid. The data
            % processing is described in: "Stankovski, et. al (2023), 
            % Power blackouts in Europe: Analyses, key insights, and 
            % recommendations from empirical evidence. Joule, vol. 7."
        end

        %% Typical values for OLTC voltage control
        function oltc = oltcValues()
            % These values are used only when transformer-specific OLTC data
            % are not provided in the input branch matrix.
            oltc.deadband = 0.015;  % Voltage control deadband (p.u.)
            oltc.tapStep  = 0.00625; % Discrete tap step size (p.u. ratio)
            oltc.tapMin   = 0.90;   % Minimum tap ratio
            oltc.tapMax   = 1.10;   % Maximum tap ratio
        end
        % NOTE: This data is gathered from different sources available in
        % the literature. 

        %% Codify generators per type/technology
        function code = codifyPowerPlantType(genType, genNo)
            % Here we distinguish the different types of technologies, and
            % often the different notations that are used for them. In general,
            % we sort them into Fossil/Thermal (1), Hydro/Storage (2), Nuclear (3), PV (4),
            % Wind (5), and Others (6). Furthermore, we extend the the notations
            % to distinguish the different technology subtypes.
    
            % Technology
            if size(genType,2) == 1
                technology = genType(:,1);
            else
                technology = genType(:,2);
            end
            % NOTE: technology data can be given in single column where
            % the type/technology is noted. Or in two columns, where the
            % first contains the type and the second the sub-type.

            % Specify sub-types of technologies            
            % Fossil/Thermal types
            fossilTherm = {'Fossil','Thermal'};                            % Fossil/Thermal              - Code 100
            fossilCoal   = {'Coal','Hard Coal','Lignite'};                 % Coal all technologies       - Code 101
            fossilGasCC  = {'GasCC','GasCC-CCS'};                          % Gas all technologies        - Code 102
            fossilGasOC  = {'GasOC','GasSC'};                              % Gas all technologies        - Code 103
            fossilOil    = {'Oil'};                                        % Oil all technologies        - Code 104
            thermalWaist = {'Waste', 'Waste Inciniration', 'Biomass'};     % Waist all technologies      - Code 105
            thermalGeo   = {'Geothermal'};                                 % Geothermal all technologies - Code 106
            % Hydro/Storage types
            hydroStor   = {'Hydro'};                                       % Hydro/Storage all           - Code 200
            hydroDam    = {'Dam', 'Hydro Dam', 'Hydro Storage'};           % Hydro dam                   - Code 201
            hydroPump   = {'Pump','Pumped Storage', 'Hydro Pumped Storage'}; % Hydro pump                - Code 202
            hydroRor    = {'RoR', 'Run of River', 'Run-of-river', 'Hydro Run-of-river', 'Run_of_river'}; % Hydro RoR     - Code 203
            storageBatt = {'Battery'};                                     % Battery all technologies    - Code 204
            % Nuclear types
            nuclearCon  = {'Nuclear'};                                     % Nuclear all conventional    - Code 300
            nuclearSmr  = {'NuclearSMR'};                                  % Nuclear advanced and SMR    - Code 301
            % RES Solar types
            pv          = {'PV', 'Solar'};                                 % PV all technologies         - Code 400
            % RES Wind types
            wind        = {'Wind','WindOn','WindOff'};                     % Wind all technologies       - Code 500
            % NOTE: A general category (i.e., Type) is assigned, when data
            % on the technology is not available.

            % Get code number (see function below)
            rampRateTable = typicalValues.rampRateValues();
            codeNo = rampRateTable(:,1);

            % Set the code
            code = zeros(genNo,1);
            code(ismember(technology,fossilTherm))  = codeNo(1);
            code(ismember(technology,fossilCoal))   = codeNo(2);
            code(ismember(technology,fossilGasCC))  = codeNo(3);
            code(ismember(technology,fossilGasOC))  = codeNo(4);            
            code(ismember(technology,fossilOil))    = codeNo(5);
            code(ismember(technology,thermalWaist)) = codeNo(6);
            code(ismember(technology,thermalGeo))   = codeNo(7);
            code(ismember(technology,hydroStor))    = codeNo(8);
            code(ismember(technology,hydroDam))     = codeNo(9);
            code(ismember(technology,hydroPump))    = codeNo(10);
            code(ismember(technology,hydroRor))     = codeNo(11);
            code(ismember(technology,storageBatt))  = codeNo(12);
            code(ismember(technology,nuclearCon))   = codeNo(13);
            code(ismember(technology,nuclearSmr))   = codeNo(14);
            code(ismember(technology,pv))           = codeNo(15);
            code(ismember(technology,wind))         = codeNo(16);
            code(code==0)                           = codeNo(17);
            
            % NOTE: This encoding is used to assign the: failure probability 
            % per unit type, and the ramp rates per unit type and size. 
            % The failure probabilities are supplied in excel sheet.
        end

        %% Typical ram rates for technology types
        function rampRateTable = rampRateValues()
            % The encoded plant types 
            codeNo = [
                100; % Fossil/Thermal all          - Code 100
                101; % Coal all technologies       - Code 101
                102; % Gas all technologies        - Code 102
                103; % Gas all technologies        - Code 103
                104; % Oil all technologies        - Code 104
                105; % Biomass/Waste               - Code 105
                106; % Geothermal all technologies - Code 106
                200; % Hydro/Storage all           - Code 200
                201; % Hydro dam                   - Code 201
                202; % Hydro pump                  - Code 202
                203; % Hydro RoR                   - Code 203
                204; % Battery all technologies    - Code 204
                300; % Nuclear all conventional    - Code 300
                301; % Nuclear advanced and SMR    - Code 301
                400; % PV all technologies         - Code 400
                500; % Wind all technologies       - Code 500
                600  % Other technologies          - Code 600
            ];

            % Typical ramp rates in %/min for the different plant types                
            ramprates = [
                5.0;    % Fossil/Thermal average
                2.0;    % Coal
                5.0;    % Gas CC
                15.0;   % Gas OC
                2.0;    % Oil 
                2.0;    % Biomass/Waste
                1.25;   % Geothermal
                40.0;   % Hydro/Storage average
                15.0;   % Hydro dam
                30.0;   % Hydro pump
                10.0;   % Hydro RoR
                100.0;  % Battery
                4.0;    % Nuclear all conventional
                8.0;    % Nuclear advanced and SMR
                100.0;  % PV all technologies
                20.0;   % Wind all technologies
                7.0;    % Others
            ];
            
            % Combine the above vectors into a single matrix
            rampRateTable = [codeNo, ramprates]; % Combine code numbers with their corresponding ramp rates
        end
    end
end
