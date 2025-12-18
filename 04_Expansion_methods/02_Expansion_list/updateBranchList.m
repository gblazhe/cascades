function [ systemS, systemF, systemSF, idxS, idxF, idxSF ] = updateBranchList( branch, selBranchS, selBranchF, selBranchSF )
% UPDATEBRANCHLIST creates the transmission system configurations.

% Inputs:
% branch            [Nbranch x Nproperties] a matrix containing all line properties
% branchS, F, SF    [Nupgrade x Nproperties] a matrix containing the properties of the branches to be upgraded             the number of new lines/transformers, i.e. branches to be upgraded at each step

% Outputs:      
% newSysS, F, SF    [Nbranch x Nproperties] a matrix containing all line properties, including the branches to be upgraded

%% History of changes/modifications/upgrades
% When              % Who               % What
% 00.00.2017        B.Gjorgiev          Created

%% Initiate
    % New system configuration based on the load shedding importance list   
    selBranchS = sort(selBranchS);
    branchNewS = branch; 
    idxS = 1 : size(branch,1);
    addsS = 0; j = 1;
    for i = 1 : size(branchNewS,1)
        if j <= length(selBranchS)
            if i == selBranchS(j)
                addBranchS = branch(selBranchS(j),:);
                addBranchS(:,11) = 1; %make sure the lines are online
                branchNewS = insertrows(branchNewS, addBranchS, selBranchS(j)+addsS);
                idxS   = [idxS(1:i) idxS(i+1:end)+1];
                addsS = addsS + 1; 
                j = j + 1;
            end
        end
    end
    systemS = sortrows(branchNewS, [1 2]);
    
    % New system configuration based on the line overload importance list
    selBranchF = sort(selBranchF);
    branchNewF = branch; 
    idxF = 1 : size(branch,1);
    addsF = 0; j = 1;
    for i = 1 : size(branchNewF,1)
        if j <= length(selBranchF)
            if i == selBranchF(j)
                addBranchF = branch(selBranchF(j),:);
                addBranchF(:,11) = 1; %make sure the lines are online
                branchNewF = insertrows(branchNewF, addBranchF, selBranchF(j)+addsF);
                idxF   = [idxF(1:i) idxF(i+1:end)+1];
                addsF = addsF + 1; 
                j = j + 1;
            end
        end
    end
    systemF = sortrows(branchNewF, [1 2]);
      
    % New system configuration based on the hybrid list
    selBranchSF = sort(selBranchSF);
    branchNewSF = branch; 
    idxSF = 1 : size(branch,1);
    addsSF = 0; j = 1;
    for i = 1 : size(branchNewSF,1)
        if j <= length(selBranchSF)
            if i == selBranchSF(j)
                addBranchSF = branch(selBranchSF(j),:);
                addBranchSF(:,11) = 1; %make sure the lines are online
                branchNewSF = insertrows(branchNewSF, addBranchSF, selBranchSF(j)+addsSF);
                idxSF   = [idxSF(1:i) idxSF(i+1:end)+1];
                addsSF = addsSF + 1; 
                j = j + 1;
            end
        end
    end
    systemSF = sortrows(branchNewSF, [1 2]);
    
end