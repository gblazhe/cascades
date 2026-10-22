function [ simHours, nH ] = simulHours( data, cp, hourSel, nH  )
% SIMULHOURS determines the simulation hours. Six techniques are available.

% Inputs:
% hourSel           the hours selection type
% nH                the number of simulation hours
% hourlyDemandBus   [Nbus x Nhours] a matrix containing the load profile of each bus in the system

% Outputs:
% simHours          [1 x nH] a vector containing the selected simulation hours, each 
%                   corresponding to a given load demand from the yearly load curve
% nH                updated number of simulation hours (method 6)

%% History of changes/modifications/upgrades
% When              % Who               % What
% 00.00.2017        B. Gjorgiev         Created
% 22.10.2026        B. Gjorgiev         Aligned seasonal peaks to calendar days (assisted by Codex, Astra 6.0)

%% Flags
zonDem = 0;
% 0 do not remove demand from zone that are not selected (Default!)
% 1 remove demand from zones that are not selected
% NOTE: 0 is the default because considering the demand in the neighboring
% zones makes sense because that impact the loading of the interconnector.

% Initialize
demandBus = data.hourlyDemandBus; % hourly demand per bus
bus             = data.bus;             % bus data
zones           = cp.zones;             % selected zones
ZONE            = 11;                   % zone index in the bus data

%% Set the demand
% Remove injections
demandBus(demandBus<0) = 0;

% Calculate the total demand
if zonDem == 1
    demand = sum(demandBus(ismember(bus(:,ZONE),zones),:),1); % only selected zones
else
    demand = sum(demandBus,1); % all zones
end

%% Initiate
    
    %Number of seasons - it can be 4 seasons, or even monthly or weekly
    nSeasons = 4; %(recommended)
    switch hourSel
        % Random selection of nH hours
        case 1
            % Find all nH hours by random
            simHours = randi(length(demand), nH, 1); %choose hour by random
            
        % The largest nH loads
        case 2
            % Find the highest nH loads
            [~, ind] = sort(demand, 'descend'); %sort all loads in descending order
            simHours = ind(1:nH); %selected the first nH number of loads (the largest)
            
        % The largest nH non-repeating loads    
        case 3
            % Find the largest nH non-repeating loads
            [~, ind] = unique(demand);
            simHours = ind(length(ind) : -1 : length(ind)-nH+1);
            
        % Find the largest nH non-repeating loads equally distributed in all four seasons   
        case 4
            % Selection method
            sMethod = 1;
            % 1 Multiple values from a single day cannot be selected (Recommended).
            % 2 Multiple values from a single day may be selected.

            nLs = floor(nH/nSeasons); %number of selected hours per season

            % Get start/end date of seasons
            [ winterHours, springHours, summerHours, fallHours ] = seasonDates();
            
            % Demand per season
            load_c1_1 = demand(winterHours(1):end);
            load_c1_2 = demand(1:winterHours(2));
            load_c2   = demand(springHours(1):springHours(2));
            load_c3   = demand(summerHours(1):summerHours(2));
            load_c4   = demand(fallHours(1):fallHours(2));

            % Find the highest non-repeating nLs loads per season
            % Multiple values from a single day cannot be selected
            if sMethod == 1
                % Align each column to a calendar day (24 rows).
                load_m1_1 = reshape([-inf(1,mod(winterHours(1)-1,24)),load_c1_1,-inf(1,mod(-length(demand),24))],24,[]);
                load_m1_2 = reshape([load_c1_2,-inf(1,mod(-winterHours(2),24))],24,[]);
                load_m2 = reshape([-inf(1,mod(springHours(1)-1,24)),load_c2,-inf(1,mod(-springHours(2),24))],24,[]);
                load_m3 = reshape([-inf(1,mod(summerHours(1)-1,24)),load_c3,-inf(1,mod(-summerHours(2),24))],24,[]);
                load_m4 = reshape([-inf(1,mod(fallHours(1)-1,24)),load_c4,-inf(1,mod(-fallHours(2),24))],24,[]);

                %Find the max in each column
                % Wither - end of year
                [m1_1, i1_1] = max(load_m1_1,[],1);
                m1i_1        = i1_1 + (24*(0:length(i1_1)-1)) - mod(winterHours(1)-1,24);
                % Winter - beginning of year
                [m1_2, i1_2] = max(load_m1_2,[],1);
                m1i_2        = i1_2 + (24*(0:length(i1_2)-1));
                % Spring
                [m2, i2]     = max(load_m2,[],1);
                m2i          = i2 + (24*(0:length(i2)-1)) - mod(springHours(1)-1,24);
                % Summer
                [m3, i3]     = max(load_m3,[],1);
                m3i          = i3 + (24*(0:length(i3)-1)) - mod(summerHours(1)-1,24);
                % Fall
                [m4, i4]     = max(load_m4,[],1);
                m4i          = i4 + (24*(0:length(i4)-1)) - mod(fallHours(1)-1,24);

                % Padding must not create artificial load values or hours.
                if min([numel(unique([m1_1 m1_2])),numel(unique(m2)), ...
                        numel(unique(m3)),numel(unique(m4))]) < nLs
                    error('Cascades:InsufficientSeasonalLoads', ...
                        'Not enough distinct daily peak loads in each season for the requested hours.')
                end

                %Find the highest non-repeating nLs loads per season
                % Winter hours
                winmaxHours  = [fallHours(2)+m1i_1, m1i_2];
                [~, ind1]    = unique([m1_1, m1_2]);
                winmaxHours  = winmaxHours(ind1);
                hr_high1     = winmaxHours(length(winmaxHours) : -1 : length(winmaxHours)-nLs+1);
                
                % Spring hours
                [~, ind2] = unique(m2);
                m2i = m2i(ind2);
                hr_high2 = winterHours(2) + m2i(length(m2i) : -1 : length(m2i)-nLs+1);
                
                % Summer hours
                [~, ind3] = unique(m3);
                m3i = m3i(ind3);
                hr_high3 = springHours(2) + m3i(length(m3i) : -1 : length(m3i)-nLs+1);
                
                % Fall hours
                [~, ind4] = unique(m4);
                m4i = m4i(ind4);
                hr_high4 = summerHours(2) + m4i(length(m4i) : -1 : length(m4i)-nLs+1);
                
            % Multiple values from a single day cannot be selected
            else
                %Find the highest non-repeating nLs loads per season
                winHours  = [winterHours(1):length(demand),1:winterHours(2)];
                [~, ind1] = unique([load_c1_1,load_c1_2]);
                winHours  = winHours(ind1);
                hr_high1 = winHours(length(ind1) : -1 : length(ind1)-nLs+1);

                [~, ind2] = unique(load_c2); ind2 = ind2';
                hr_high2 = winterHours(2) + ind2(length(ind2) : -1 : length(ind2)-nLs+1);

                [~, ind3] = unique(load_c3); ind3 = ind3';
                hr_high3 = springHours(2) + ind3(length(ind3) : -1 : length(ind3)-nLs+1);

                [~, ind4] = unique(load_c4); ind4 = ind4';
                hr_high4 = summerHours(2) + ind4(length(ind4) : -1 : length(ind4)-nLs+1);
            end

            %Combine seasons
            simHours = [hr_high1 hr_high2 hr_high3 hr_high4];

            %If length simHours is smaller than nH, add new randomly selected hours
            while length(simHours) < nH
               simHours = [simHours randi(length(demand), 1)];
            end

            %Check for repetitive elements
            for i = length(simHours) : -1 : 1
                while length(find(simHours==simHours(i))) >= 2
                    simHours(i) = randi(length(demand), 1); %only non-repeating elements
                end
            end
        
        % The largest nH/2 non-repeating loads equally distributed in all four
        % seasons and nH/2 random loads also equally distributed in all four seasons; 
        case 5
            %Find the largest nH/2 non-repeating loads equally distributed in all 
            %four seasons and nH/2 random loads distributed in all four seasons
            % Selection method
            sMethod = 1;
            % 1 Multiple values from a single day cannot be selected (Recommended).
            % 2 Multiple values from a single day may be selected.
            
            % Number of selected hours per season
            nLs = floor(nH/(2*nSeasons)); 
            
            % Get start/end date of seasons
            [ winterHours, springHours, summerHours, fallHours ] = seasonDates();
            
            % Demand per season
            load_c1_1 = demand(winterHours(1):end);
            load_c1_2 = demand(1:winterHours(2));
            load_c2   = demand(springHours(1):springHours(2));
            load_c3   = demand(summerHours(1):summerHours(2));
            load_c4   = demand(fallHours(1):fallHours(2));

            % Find the highest non-repeating nLs loads per season
            % Multiple values from a single day cannot be selected
            if sMethod == 1
                % Align each column to a calendar day (24 rows).
                load_m1_1 = reshape([-inf(1,mod(winterHours(1)-1,24)),load_c1_1,-inf(1,mod(-length(demand),24))],24,[]);
                load_m1_2 = reshape([load_c1_2,-inf(1,mod(-winterHours(2),24))],24,[]);
                load_m2 = reshape([-inf(1,mod(springHours(1)-1,24)),load_c2,-inf(1,mod(-springHours(2),24))],24,[]);
                load_m3 = reshape([-inf(1,mod(summerHours(1)-1,24)),load_c3,-inf(1,mod(-summerHours(2),24))],24,[]);
                load_m4 = reshape([-inf(1,mod(fallHours(1)-1,24)),load_c4,-inf(1,mod(-fallHours(2),24))],24,[]);

                %Find the max in each column
                % Wither - end of year
                [m1_1, i1_1] = max(load_m1_1,[],1);
                m1i_1        = i1_1 + (24*(0:length(i1_1)-1)) - mod(winterHours(1)-1,24);
                % Winter - beginning of year
                [m1_2, i1_2] = max(load_m1_2,[],1);
                m1i_2        = i1_2 + (24*(0:length(i1_2)-1));
                % Spring
                [m2, i2]     = max(load_m2,[],1);
                m2i          = i2 + (24*(0:length(i2)-1)) - mod(springHours(1)-1,24);
                % Summer
                [m3, i3]     = max(load_m3,[],1);
                m3i          = i3 + (24*(0:length(i3)-1)) - mod(summerHours(1)-1,24);
                % Fall
                [m4, i4]     = max(load_m4,[],1);
                m4i          = i4 + (24*(0:length(i4)-1)) - mod(fallHours(1)-1,24);

                % Padding must not create artificial load values or hours.
                if min([numel(unique([m1_1 m1_2])),numel(unique(m2)), ...
                        numel(unique(m3)),numel(unique(m4))]) < nLs
                    error('Cascades:InsufficientSeasonalLoads', ...
                        'Not enough distinct daily peak loads in each season for the requested hours.')
                end

                %Find the highest non-repeating nLs loads per season
                % Winter hours
                winmaxHours  = [fallHours(2)+m1i_1, m1i_2];
                [~, ind1]    = unique([m1_1, m1_2]);
                winmaxHours  = winmaxHours(ind1);
                hr_high1     = winmaxHours(length(winmaxHours) : -1 : length(winmaxHours)-nLs+1);
                
                % Spring hours
                [~, ind2] = unique(m2);
                m2i = m2i(ind2);
                hr_high2 = winterHours(2) + m2i(length(m2i) : -1 : length(m2i)-nLs+1);
                
                % Summer hours
                [~, ind3] = unique(m3);
                m3i = m3i(ind3);
                hr_high3 = springHours(2) + m3i(length(m3i) : -1 : length(m3i)-nLs+1);
                
                % Fall hours
                [~, ind4] = unique(m4);
                m4i = m4i(ind4);
                hr_high4 = summerHours(2) + m4i(length(m4i) : -1 : length(m4i)-nLs+1);
                
            % Multiple values from a single day cannot be selected
            else
                %Find the highest non-repeating nLs loads per season
                winHours  = [winterHours(1):length(demand),1:winterHours(2)];
                [~, ind1] = unique([load_c1_1,load_c1_2]);
                winHours  = winHours(ind1);
                hr_high1 = winHours(length(ind1) : -1 : length(ind1)-nLs+1);

                [~, ind2] = unique(load_c2); ind2 = ind2';
                hr_high2 = winterHours(2) + ind2(length(ind2) : -1 : length(ind2)-nLs+1);

                [~, ind3] = unique(load_c3); ind3 = ind3';
                hr_high3 = springHours(2) + ind3(length(ind3) : -1 : length(ind3)-nLs+1);

                [~, ind4] = unique(load_c4); ind4 = ind4';
                hr_high4 = summerHours(2) + ind4(length(ind4) : -1 : length(ind4)-nLs+1);
            end

            %Find nLs random loads in each season
            hr_rand1 = randsample(setdiff([winterHours(1):length(demand),1:winterHours(2)],hr_high1), nLs);
            hr_rand2 = randsample(setdiff(springHours(1):springHours(2),hr_high2), nLs);
            hr_rand3 = randsample(setdiff(summerHours(1):summerHours(2),hr_high3), nLs);
            hr_rand4 = randsample(setdiff(fallHours(1):fallHours(2),hr_high4), nLs);

            %Combine seasons
            simHours = [hr_high1 hr_rand1 hr_high2 hr_rand2 hr_high3 hr_rand3 hr_high4 hr_rand4];

            %If length simHours is smaller than nH, add new randomly selected hours
            while length(simHours) < nH
               simHours = [simHours randi(length(demand), 1)];
            end

            %Check for repetitive elements
            for i = length(simHours) : -1 : 1
                while length(find(simHours==simHours(i))) >= 2
                    simHours(i) = randi(length(demand), 1); %only non-repeating elements
                end
            end
            
        case 6
            %Find one random hour at each day from the simulated time period
            simHours = zeros(1,length(demand)/24);
            for i = 0 : length(demand)/24-1 %number of days
                simHours(i+1) = 24*i + randi(24,1);
            end
            nH = length(simHours);
    end
end
