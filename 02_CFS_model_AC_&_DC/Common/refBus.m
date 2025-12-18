function [ mpcIsland ] = refBus( mpcIsland, GEN_STATUS, PG, PMAX, GEN_BUS, BUS_TYPE, BUS_I )
% REFBUS determines a new reference bus if the old one is not part of the
% newly formed island

% Inputs:
% mpcIsland         the mpc data structure of the current island
% the rest          mpc structure column identifiers

% Outputs:          
% mpcIsland         the updated mpc data structure of the current island

%% History of changes/modifications/upgrades
% When              % Who               % What
% 00.00.2018        B. Li               Created
% 00.00.2018        B. Gjorgiev         Upgraded to differentiate between dispatchable and non-dispatchable units

%% Initiate
    ref_bus = find(mpcIsland.bus(:,2)==3, 1);
    % If generator of the reference bus is not available, reset reference bus
    if ~isempty(ref_bus) && all(mpcIsland.gen(find(mpcIsland.gen(:,GEN_BUS)==mpcIsland.bus(mpcIsland.bus(:,BUS_TYPE)==3,1)), GEN_STATUS) == 0)
        mpcIsland.bus(ref_bus,BUS_TYPE) = 1;
        ref_bus = [];
    end
    % Assign a new reference bus if dispatchable unit exists in the island
    if isempty(ref_bus) && ~isempty(mpcIsland.genDI)
        [~, Ind_max_power] = max(mpcIsland.genDI(mpcIsland.genDI(:,GEN_STATUS)~=0,PMAX) ...
            -mpcIsland.genDI(mpcIsland.genDI(:,GEN_STATUS)~=0,PG)); % select the dispatched generator with the largest available power       
        % If all units are out of operation
        if isempty(Ind_max_power)
            [~, Ind_max_power] = max(mpcIsland.genDI(:,PMAX)); 
        end
        % temp variable containing available generators only
        avail_gens_temp = mpcIsland.genDI(mpcIsland.genDI(:,GEN_STATUS)~=0,:);
        ref_bus = avail_gens_temp(Ind_max_power,GEN_BUS);
        mpcIsland.bus(mpcIsland.bus(:,BUS_I)==ref_bus,BUS_TYPE) = 3;
    % Assign a reference bus if no dispatchable unit exists in the island
    elseif isempty(ref_bus) && isempty(mpcIsland.genND)==0
        [~, Ind_max_power] = max(mpcIsland.genND(mpcIsland.genND(:,GEN_STATUS)~=0,PMAX) ...
            -mpcIsland.genND(mpcIsland.genND(:,GEN_STATUS)~=0,PG));
        % If all units are out of operation
        if isempty(Ind_max_power)
            [~, Ind_max_power] = max(mpcIsland.genND(:,PMAX)); 
        end
        ref_bus = mpcIsland.genND(Ind_max_power,GEN_BUS);
        mpcIsland.bus(mpcIsland.bus(:,BUS_I)==ref_bus,BUS_TYPE) = 3;
    end
end