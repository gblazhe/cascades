function [ mpcIslandReturn, unconCheck ] = independentZone( mpcIsland, zone, ZONE, BR_STATUS, tieID)
% INDEPENDENTZONES identifies the individual control zone before it's 
% net power flows can be identified. To this end we disconnect all lines
% that connect the zone in question, and return an island only comprised of
% the buses within the zone.
%==========================================================================

% Inputs:
% mpcIsland         the mpc data structure of the current island
% zone              the current zone of interest
% BR_STATUS         status of the lines within the control zone
% tieID             indicator that highlights if tie lines have been
%                   identified and zone merger has been performed.

% Outputs:          
% mpcIslandReturn   the updated mpc data structure of the current island

%% History of changes/modifications/upgrades
% When              % Who                     % What
% 12.12.2025        A. Stankovski             Created
% 18.12.2025        B. Gjorgiev               Updated for catching/correcting zone index inadequacy 
    
    %% Initialize
    % Identifying the individual control zone without tie lines
    % Storing a temporary variable of mpcIsland
    mpcIslandTemp = mpcIsland;
    zoneCurrent = zone;

    % Indicator whether finding the independent zones should be skipped as
    % the system needs to check for zone merging before.
    indCheck   = 1;
    unconCheck = 0;

    % Identifying all lines which are exclusive to the zone
    linesInZone = mpcIslandTemp.bus(mpcIslandTemp.bus(:,ZONE) == zoneCurrent,1);   
    linesInZone = [ismember(mpcIslandTemp.branch(:,1),linesInZone),ismember(mpcIslandTemp.branch(:,2),linesInZone)];
    % Excluding all other lines and considering them as disconnected
    linesInZone (linesInZone(:,1) ~= linesInZone(:,2),1) = 0;
    linesInZone (linesInZone(:,1) ~= linesInZone(:,2),2) = 0;      
    mpcIslandTemp.branch(linesInZone(:,1)==0,BR_STATUS) = 0;

    % Finding the number of buses in the zone of interest
    busesInZone = mpcIslandTemp.bus(mpcIslandTemp.bus(:,ZONE) == zoneCurrent);
    
    % Number of buses in zone
    busesInZone = length(busesInZone);

    % Checking if zone merging and tie line identification were performed
    if tieID == 0 && busesInZone == 1
        indCheck = 0;
    end

    % Check if the buses in the same zone are not connected between each other
    if sum(sum(linesInZone)) == 0
        indCheck = 0; unconCheck = 1;
    end
    
    %%%%%%%%%%%%%%%%%%%%%%%%%%%%
    % Checking if the independent zone identification should be performed
    if indCheck == 1

        % Finding the isolated island comprised only of the control zone
        island = extractIslands(mpcIslandTemp);
        
        % Checking for unique cases - where an island is not split, but
        % individual zones become internally split. In this case, we go
        % through every zonal island and re-combine it into one,
        % summing the total trade balance with the neighboring zones.
        islandTemp = island{1,1};
        
        % Checking if more than one sub-zone exists
        if size(island,2) > 1
            
            fields = fieldnames(islandTemp);
            completeStruct = islandTemp;
            
            % Going through the zonal islands
            for  ni = 2:size(island,2)
                
                % Concatenating the fields
                for i = 1:numel(fields)
                    f = fields{i};
                    % Extract values from each element of struct array
                    oldIslandTemp = {completeStruct.(f)}.';
                    newIslandTemp = {island{1,ni}.(f)}.';
                
                    % Vertically combine content of that field
                    completeStruct.(f) = vertcat(oldIslandTemp{:}, newIslandTemp{:});
                end
            end
        
            % Saving into the islandTemp struct
            islandTemp = completeStruct;
        end
        
        % Returning the final structure
        mpcIslandReturn = islandTemp;
    
    %%%%%%%%%%%%%%%%%%%%%%%%%%%%
    % The number of buses is one and zone merging was not performed,
    % return the original island structure.
    else
        % Returning the final structure
        mpcIslandReturn = mpcIsland;
    end
end
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%