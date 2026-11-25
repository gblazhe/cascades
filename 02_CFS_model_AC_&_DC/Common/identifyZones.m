function [ mpcIsland, zones, mpcBus, mpcZones, zoneLosses ] = identifyZones( mpcIsland, fcMethod, zoneCoeff, cfsMode, PG, PD, PF, PT, ZONE, BR_STATUS, BUS_I, originalBus )
% IDENTIFYZONE identifies the control zones in the synchronous area, tie lines,
% respective power flows and losses, as well as performing zone merger operations.
%==========================================================================
% Power deviation:
% The mpcIsland will always be considered as a synchronous area which can
% contain multiple control zones. In order to calculate the real power deviation,
% the tie lines between control zones are identified. 
% The power deviation is comprised of 3 parts: disbalance between production
% (generation) and consumption (demand), transmission losses within control zones
% and transmission losses over tie lines. As a rule, tie line losses are
% attributed only to zones which import power.
%==========================================================================
% Zone merger:
% Control zones which are connected to a larger zone and have a number of
% buses less than zoneCoeff * (No. of buses of larger zone) are merged into
% the larger zone. The merged zone ceases to exist and new tie line
% identification is performed as the merged zone can also be connected to
% other control zones.
%==========================================================================

% Inputs:
% mpcIsland         the mpc data structure of the current island
% zoneCoeff         the threshold for merging small connected islands
% cfsMode           0 for case preparation, 1 for AC, 2 for DC
% originalBus       optional full bus table supplied at run initialization

% Outputs:          
% mpcIsland         the updated mpc data structure of the current island
% zones             matrix containing the different control zones in the sync. area and their
%                   original power deviation as imports and exports
% mpcBus.busPF      structure containing original buses, tie lines and combinations of connected zones
% mpcZones          structure containing every control zone as an isolated island
% zoneLosses        total transmission losses for every control zone

%% History of changes/modifications/upgrades
% When              % Who                     % What
% 25.05.2021        A. Stankovski             Created
% 00.12.2025        A. Stankovski             Updated for edge-cases
% 18.12.2025        B. Gjorgiev               Updated for catching/correcting zone index inadequacy 
% 22.10.2026        B. Gjorgiev               Accounted for HVDC terminal signs and converter losses (assisted by Codex, Astra 6.0)
% 16.11.2026        B. Gjorgiev               Assigned distinct hanging-bus identities and retained parent branch flows (assisted by Codex, Astra 6.0)

    % Input preparation (mode 0) can already merge a single-bus zone.
    % Capture its bus ID before the first merger. Islands inherit the list.
    if cfsMode == 0
        originalBus = mpcIsland.bus;
    end
    if (cfsMode == 0 || nargin == 12) && ~isfield(mpcIsland,'singleBusZoneBuses')
        [labels,~,group] = unique(originalBus(:,ZONE));
        counts = accumarray(group,1);
        mpcIsland.singleBusZoneBuses = originalBus(counts(group)==1 & numel(labels)>1,BUS_I);
    end

    %% Check status
    if fcMethod == 1
        zones      = [];
        mpcBus     = [];
        mpcZones   = [];
        zoneLosses = [];
        return
    end
    
    %% Initialize
    % Assigning empty values to the variables
    zones        = [];
    busAreaP     = [];
	mpcZones     = [];
	tieLinesArea = [];
	zoneLosses   = []; 
    tieID = 0; % Marker indicating that tie lines should be identified
    
    %% Identifying the connected control zones and their tie lines
    while tieID == 0 % If tieID = 0, tie lines have not been identified yet
        % Give each bus without a live internal connection its own identity
        % before the existing singleton-merger rule is applied. Other
        % disconnected components of one control area retain their identity.
        zones = unique(mpcIsland.bus(:,ZONE));
        if zoneCoeff > 0
            nextZone = max(zones);
            for cz = 1:numel(zones)
                rows = find(mpcIsland.bus(:,ZONE)==zones(cz));
                if numel(rows) < 2, continue, end
                ids = mpcIsland.bus(rows,BUS_I);
                internal = all(ismember(mpcIsland.branch(:,1:2),ids),2) ...
                    & mpcIsland.branch(:,BR_STATUS)>0;
                hanging = rows(~ismember(ids,mpcIsland.branch(internal,1:2)));
                [~,order] = sort(mpcIsland.bus(hanging,BUS_I));
                hanging = hanging(order);
                mpcIsland.bus(hanging,ZONE) = nextZone+(1:numel(hanging))';
                nextZone = nextZone+numel(hanging);
            end
        end

        % Identifying the control zones in the area
        zones = unique(mpcIsland.bus(:,ZONE));
        % Identifying the tie lines connecting the zones
        [combA,combB] = meshgrid(zones,zones);
        
        % Finding all combinations of the control zones
        combC     = cat(2,combA',combB');
        combZones = reshape(combC,[],2);
        combZones = unique(sort(combZones,2), 'rows');
        combZones(combZones(:,1) == combZones(:,2),:) = [];
        
        % Constructing the tieLines arrays: tieLines stores the lines
        % connecting individual zones - [zone1, zone2, No. of tie lines]
        % tieLinesArea stores all branches in the area, where only tie
        % lines have values, the rest are zeros
        tieLines = [combZones, zeros(size(combZones,1),1)];
        tieLinesArea = zeros(size(mpcIsland.branch,1), size(mpcIsland.branch,2)+2);
        
        % Finding the respective tie lines
        for i = 1:size(combZones,1) % Going through all of the combinations
            % Assigning values to a temporary variable
            tieLinesTemp = mpcIsland.branch;
            % Finding all buses belonging to the zone combination
            linesFrom = mpcIsland.bus(mpcIsland.bus(:,ZONE) == combZones(i,1), BUS_I); 
            linesTo   = mpcIsland.bus(mpcIsland.bus(:,ZONE) == combZones(i,2), BUS_I);
            % Finding all buses belonging to the inverted zone combination
            linesFromInv = mpcIsland.bus(mpcIsland.bus(:,ZONE) == combZones(i,2), BUS_I);
            linesToInv   = mpcIsland.bus(mpcIsland.bus(:,ZONE) == combZones(i,1), BUS_I); 
            
            % Finding the branches connecting the two zones
            branchId = [ismember(mpcIsland.branch(:,1),linesFrom),ismember(mpcIsland.branch(:,2),linesTo),...
                ismember(mpcIsland.branch(:,1),linesFromInv),ismember(mpcIsland.branch(:,2),linesToInv)];
            % Removing branches which are not real tie lines
            branchId (branchId(:,1) ~= branchId(:,2),1) = 0;
            branchId (branchId(:,1) ~= branchId(:,2),2) = 0;
            branchId (branchId(:,3) ~= branchId(:,4),3) = 0;
            branchId (branchId(:,3) ~= branchId(:,4),4) = 0;
            
            % Removing branches that are disconnected due to failures
            branchId = branchId .* mpcIsland.branch(:, BR_STATUS);

            % Converting from logical to numerical
            branchId = double(branchId); 
            % Storing the information which zones are connected
            branchId (:,1) = combZones(i,1) * branchId (:,1);
            branchId (:,2) = combZones(i,2) * branchId (:,2);
            branchId (:,3) = combZones(i,2) * branchId (:,3);
            branchId (:,4) = combZones(i,1) * branchId (:,4);
            % Reducing the dimensions
            branchId (:,1:2) = branchId(:,1:2) + branchId (:,3:4);
            branchId = branchId(:,1:2); 
            
            % Counting the number of tie lines connecting the zones
            tieLines(i,3) = size(nonzeros(branchId(:,1)),1);
            
            % Finding the exact tie line values
            % Storing control zone information in the last 2 columns of the structure
            tieLinesTemp(:,end+2) = 0;
            tieLinesTemp(:,(end-1):(end)) = branchId(:,1:2);
            % Setting to 0 all branches except for the tie lines
            tieLinesTemp(tieLinesTemp(:,end-1)==0,:) = 0;
            % Storing the tie lines information in the main variable 
            tieLinesArea = tieLinesArea + tieLinesTemp;
        end
        
        % Tie lines have been identified, area presumed stable, to be
        % checked in the following algorithm
        tieID = 1; 
        % Removing zone combinations which are not interconnected (no tie lines)
        tieLines = tieLines(tieLines(:,3)~=0,:);
        combZones = tieLines(:,1:2);
        
        %% Zone merger
        % Identify the zone size
        zoneSize = histc(mpcIsland.bus(:,ZONE), unique(mpcIsland.bus(:,ZONE))); % Number of buses in each zone
        [zone_max, ~ ] = max(zoneSize, [], 1);
        % Adding the zone size to the standard zone information for easier data
        % manipulation and 2 empty columns to the tieLines variable.
        % tieLines format: [zone1, zone2, No. of tie lines, Z1size, Z2size]
        zoneSize = [zones, zoneSize];        
        tieLines = [tieLines, zeros(size(tieLines,1),2)];
        % Adding the normalized zone size information to tieLines 
        for i=1:size(tieLines,1)    
            tieLines(i,4) = zoneSize(zoneSize(:,1)==tieLines(i,1),2)/zone_max;
            tieLines(i,5) = zoneSize(zoneSize(:,1)==tieLines(i,2),2)/zone_max;            
        end
        % Merging smaller control zones to larger ones
        if zoneCoeff > 0 % When zone merger is of no interest, this part is skipped!
            for i=1:size(tieLines,1)
                if tieLines(i,4) > tieLines(i,5) % Identifying the larger zone 
                    % Checking if the smaller zone is constructed of only
                    % one bus
                    smallerZoneSize = zoneSize(zoneSize(:,1) == tieLines(i, 2), 2);
                    % Merge smaller zone into larger if size below zoneCoeff threshold
                    if tieLines (i,5) < zoneCoeff * tieLines(i,4) || smallerZoneSize == 1                     
                        % Merged zone ceases to exist
                        zones(ismember(zones,tieLines(i,2))) = 0;
                        % The mpcIsland structure is updated with the new merged zone
                        mpcIsland.bus(mpcIsland.bus(:,ZONE)==tieLines(i,2), ZONE) = tieLines(i,1);
                        % Updating the zone combinations - zones connected to the  
                        % smaller absorbed zone are now connected to the larger zone
                        tieLines(tieLines(:,1)==tieLines(i,2),1) = tieLines(i,1);
                        tieLines(tieLines(:,2)==tieLines(i,2),2) = tieLines(i,1);
                        tieLines(tieLines(:,2)==tieLines(i,2),4) = tieLines(i,4);
                        tieLines(tieLines(:,2)==tieLines(i,2),5) = tieLines(i,4);
                        % As the zone combinations have changed, the new tie
                        % lines must be identified
                        tieID = 0;
                    end
                else
                    % Checking if the smaller zone is constructed of only
                    % one bus
                    smallerZoneSize = zoneSize(zoneSize(:,1) == tieLines(i, 1), 2);
                    % Merge smaller zone into larger if size below zoneCoeff threshold
                    if tieLines (i,4) < zoneCoeff * tieLines(i,5) || smallerZoneSize == 1
                        % Merged zone ceases to exist
                        zones(ismember(zones,tieLines(i,1))) = 0;
                        % The mpcIsland structure is updated with the new merged zone
                        mpcIsland.bus(mpcIsland.bus(:,ZONE)==tieLines(i,1), ZONE) = tieLines(i,2);
                        % Updating the zone combinations - zones connected to the  
                        % smaller absorbed zone are now connected to the larger zone
                        tieLines(tieLines(:,1)==tieLines(i,1),1) = tieLines(i,2);
                        tieLines(tieLines(:,2)==tieLines(i,1),2) = tieLines(i,2);
                        tieLines(tieLines(:,2)==tieLines(i,1),4) = tieLines(i,5);
                        tieLines(tieLines(:,2)==tieLines(i,1),5) = tieLines(i,5);
                        % As the zone combinations have changed, the new tie
                        % lines must be identified
                        tieID = 0;
                    end
                end
            end
        end
        % Remove all absorbed zones from further analyses
        zones = nonzeros(zones);
    end
    %% Calculating power deviation and losses
    % Power deviation contains abnormal deviation (loss of generation, load shedding, etc.) and
    % power import and export values that control zones have in normal operation.
    % The transmission losses over tie lines will always be paid by the
    % zone importing power, therefore the losses will be assigned to that zone.
    
    % Constructing a new variable to store power values
    zonesPower = [zones, zeros(length(zones),1)];
    % Calculating the transmission losses over the tie lines and storing
    % them in the main tieLinesArea variable
    isDcTie = MPTool.getBranchType(tieLinesArea);
    % Use terminal injections for exchange accounting; leave branch data unchanged.
    tieLinesArea(isDcTie,PT) = -tieLinesArea(isDcTie,PT);
    tieLinesArea(:,end+1) = tieLinesArea(:,PF) + tieLinesArea(:,PT);
    if cfsMode == 2
        tieLinesArea(~isDcTie,end) = 0; % AC line losses are omitted in DC power flow
    end
    % Constructing a new variable - buses in the synchronous area and their
    % contribution to the total power deviation - Currently only the bus number 
    % and zone is in use in the parent identification algorithm! 
    %busAreaP = zeros(size(mpcIsland.bus,1), 4);
    busAreaP (:,1:2) = mpcIsland.bus(:,[BUS_I, ZONE]);
    
    % NOTE: Zone merging must be performed before this step, otherwise the 
    % code might crash if control zones with a single bus appear!!
    % If zone merging is of no interest and zoneCoeff is 0, this step is skipped.
    if zoneCoeff > 0
        for cz = 1:length(zones) % Cycling through the control zones
            zoneCurrent = zones(cz);
            % Extracting the independent zone
            [ mpcIslandTemp, ~] = independentZone(mpcIsland, zoneCurrent, ZONE, BR_STATUS, tieID);

            % Storing the island for further use in frequency control
            mpcZones = [mpcZones, {mpcIslandTemp}];
            
            % Attribute tie losses to the importing zone in both models.
            zonesPowerFR = tieLinesArea(tieLinesArea(:,end-2) == zoneCurrent,[PF,end]);
            zonesPowerTO = tieLinesArea(tieLinesArea(:,end-1) == zoneCurrent,[PT,end]);
            lineLosses = sum(zonesPowerFR(zonesPowerFR(:,1)<0,2)) + sum(zonesPowerTO(zonesPowerTO(:,1)<0,2));
            aLosses = calLoss(mpcIslandTemp, PD, PF, PT, 0, cfsMode);
            % Storing the total losses attributed to the zone
            zoneLosses = [zoneLosses; [zones(cz) aLosses + lineLosses]];
            
            % Calculating the total power balance in the discussed zone    
            zonesPower(cz,2)= - (sum(mpcIslandTemp.gen(:,PG)) - sum(mpcIslandTemp.bus(:,PD)) - (aLosses + lineLosses));
            
            % Optional - Power distribution by buses, currently not in use but might be useful in the future!
            %=================================================================%
            % Disregarding transmission losses
            %totalP = -(sum(mpcIslandTemp.gen(:,PG)) - sum(mpcIslandTemp.bus(:,PD)));
            % Finding the buses and their loads
            %busP = mpcIslandTemp.bus(:,[BUS_I,PD]);
            % Finding the buses and their generation
            %busGen = mpcIslandTemp.bus(:,BUS_I);
            %busGen = ismember(busGen, mpcIslandTemp.gen(:,GEN_BUS));
            % Finding the difference in load and generation
            %busP (busGen, 2) = mpcIslandTemp.bus(busGen, PD) - mpcIslandTemp.gen(:, PG);
            % Finding the normalized value in %
            %busP = [busP, busP(:,2)/totalP];
            % As transmission losses were disregarded before, they have to be
            % calculated in the real power distribution by buses
            %busAreaP(ismember(busAreaP(:,BUS_I),busP(:,BUS_I)),3) = busP(:,3);
            %busAreaP(ismember(busAreaP(:,BUS_I),busP(:,BUS_I)),4) = busP(:,3) * zonesPower(cz,2);
        end
    end
    %% Update outputs and important variables
    % Control zones, their respective power deviation and size
    zones = [zonesPower, zoneSize(ismember(zoneSize(:,1),zones(:,1)),2)];
    % Sort zones by rows based on numeration, size or power does not matter
    zones = sortrows(zones);
    % Storing information about buses belonging to which control zones
    mpcBus.busPF = busAreaP;
    % Retain pre-event flows across boundaries created by later zone mergers.
    mpcBus.branchFlows = mpcIsland.branch;
    % Storing the tie lines in the sync. area
    mpcBus.tieLines = tieLinesArea;
    % Storing the combinations of zones which are connected 
    mpcBus.combZones = combZones;
    % Storing the isolated control zones
    mpcZones = mpcZones';

end
