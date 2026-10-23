%% Set a list of probabilities of all branches based on branch contingency setting and type
function [ bfpList ] = setBranchProbabilityList( bus, branch, bfp, bfpSpec, contBranchSel, ZONE )
% setBranchProbabilityList sets a list of probabilities of all branches 
% based on branch contingency setting and type

% Inputs:
% bus            [Nbranch x Nproperties] branch data
% branch         [Nbranch x Nproperties] branch data
% bfp            line failure probability
% bfpSpec        a list of line failure probabilities uploaded from file
% contBranchSel  a falg that defined which probabilities will be used as input 

% Outputs:
% bfpList        [nBranch x 1] column of branch failure probabilities (empty if disabled)

%% History of changes/modifications/upgrades
% When              % Who               % What
% 17.08.2023        B. Gjorgiev         Created
% 25.01.2025        B. Gjorgiev         The identification of bus zones made more robust (independent of bus indexing)
% 01.04.2025        B. Akbari           Set different failure probability for DC lines

    %% Execute
    % Check if contingencies need to be generated
    if contBranchSel == 0,  bfpList = [];  return,  end

    % Initialize
    nBranch = size(branch,1); % Number of branches

    % Set the failure probabilities
    % For using the averaged branch failure probabilities (single values or vector of three/four values)
    if contBranchSel == 1
        if length(bfp) >= 3
            bfpList = getBranchTypeProb( bus, branch, bfp, nBranch, ZONE );
        else
            bfpList = zeros(nBranch,1) + bfp(1);
        end

    % For using the individual branch failure probabilities provided in the .xlsx file
    elseif contBranchSel == 2

        % Get indices
        fromBus    = bfpSpec(:,1);
        toBus      = bfpSpec(:,2);
        branchProb = bfpSpec(:,3);

        % Performing mapping
        [q1, idx1] = ismember(branch(:,[1 2]),[fromBus toBus],'rows');
        [q2, idx2] = ismember(branch(:,[1 2]),[toBus fromBus],'rows');

        % Set initial values list
        bfpList = zeros(nBranch,1);

        % Assign probabilities
        bfpList(q1) = branchProb(idx1(idx1>0));
        bfpList(q2) = branchProb(idx2(idx2>0));

        % If the failure probability values for some components are
        % missing, add the averaged values
        if length(bfp) >= 3
            bfpList2 = getBranchTypeProb( bus, branch, bfp, nBranch, ZONE );
        else
            bfpList2 = zeros(nBranch,1) + bfp(1);
        end

        % Replace the zero values with the averaged
        bfpList(bfpList==0) = bfpList2(bfpList==0);

    % For combining the averaged and individual failure probabilities    
    elseif contBranchSel == 3
        % Get indices and values
        fromBus    = bfpSpec(:,1);
        toBus      = bfpSpec(:,2);
        branchProb = bfpSpec(:,3);

        % Performing mapping
        [q1, idx1] = ismember(branch(:,[1 2]),[fromBus toBus],'rows');
        [q2, idx2] = ismember(branch(:,[1 2]),[toBus fromBus],'rows');

        % Set initial values list
        bfpList1 = zeros(nBranch,1);

        % Assign probabilities based on the individual component failure probability data
        bfpList1(q1) = branchProb(idx1(idx1>0));
        bfpList1(q2) = branchProb(idx2(idx2>0));

        % Get the failure probability based on the averaged failure probability values
        if length(bfp) >= 3
            bfpList2 = getBranchTypeProb( bus, branch, bfp, nBranch, ZONE );
        else
            bfpList2 = zeros(nBranch,1) + bfp(1);
        end

        % Sum the values
        bfpList = bfpList1 + bfpList2;
    end
end

% Set a list of probabilities based on type (internal, interconnector, transformer, DC line)
function [ pList ] = getBranchTypeProb( bus, branch, bfp, lBranch, ZONE )
    % Initialize
    BR_B = 5;
    TAP  = 9;
    TYPE = MPTool.brch.TYPE;

    % Set initial values list
    pList = zeros(lBranch,1);
    
    % Get zone number for each branch
    zone1 = bus(arrayfun(@(x) find(bus(:,1) == x, 1), branch(:,1)), ZONE); % zone numbers of the "from bus" of the branches
    zone2 = bus(arrayfun(@(x) find(bus(:,1) == x, 1), branch(:,2)), ZONE); % zone numbers of the "to bus" of the branches
    % NOTE: This set-up makes the identification of the zone numbers
    % independent of the indexing of the buses (i.e., the indices can go
    % beyond the length of the column/matrix)).

    % Identify internal lines
    intLines = zone1 == zone2;
    % Add internal lines failure probability to the list
    pList(intLines) = bfp(1); % add the internal lines probability

    % Identify interconnectors lines
    intConnect = zone1 ~= zone2; % all internal branches
    % Add internal lines failure probability to the list
    pList(intConnect) = bfp(2); % add the internal lines probability

    % Identify transformers
    trafo = branch(:,BR_B)<0 | branch(:,TAP)~=0;
    % Add transformer failure probability to the list
    pList(trafo) = bfp(3);

    % Identify DC lines as branches with zero R, X, B, and Tap
    if size(branch, 2) >= TYPE
        dcLines = branch(:, TYPE) == 1; % is DC
        if any(dcLines)
            pList(dcLines) = bfp(4); % add the DC lines probability
        end
    end
end

