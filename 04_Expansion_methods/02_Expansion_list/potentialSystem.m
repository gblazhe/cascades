function [ systemS, systemF, systemSF, branchS, branchF, branchSF, idxS, idxF, idxSF  ] = ...
    potentialSystem( branch, lineDNSList, lineFreList, numNB )
% POTSYSTEM is creating potential transmission system configurations based 
% on the importance lists

% Inputs:
% branch            [Nbranch x Nproperties] a matrix containing all line properties
% lineDNSList       a matrix containing the line index (first column) and line importance (second column)
% lineFreList       a matrix containing the line index (first column) and line importance (second column)     
% NumNB             the number of new lines/transformers, i.e. branches to be upgraded at each step

% Outputs:      
% systemS, F, SF    [Nbranch x Nproperties] a matrix containing all line properties, including the branches to be upgraded
% branchS, F, SF    [Nupgrade x Nproperties] a matrix containing the properties of the branches to be upgraded

%% History of changes/modifications/upgrades
% When              % Who               % What
% 00.00.2017        B.Gjorgiev          Created

    %% Perform system expansion
    %%Select the branches to be upgraded
    
    %Reduce the max number of branch upgrade if it is higher than
    %minimal list size
    if numNB > min(size(lineDNSList,1), size(lineFreList,1))
        numNB = min(size(lineDNSList,1), size(lineFreList,1));
    end
    
    %The branches to be upgraded based on the load shedding importance list
    branchS = sort(lineDNSList(1:numNB,1));
    
    %The branches to be built based on the line overload importance list
    branchF = sort(lineFreList(1:numNB,1));
    
    %The branches in selBranchF that are not repeating in selBranchS
    %(used for the hybrid lists)
    nSF = ismember(lineFreList(:,1), branchS);
    selBranchFn = zeros(numNB,1); countSF = 0;
    for i = 1 : length(nSF)
        if countSF < numNB && nSF(i) ~= 1
            countSF = countSF + 1;
            selBranchFn(countSF) = lineFreList(i,1);
        end
    end
    %Integrating both importance lists, i.e., create the hybrid list
    branchSF = sort([branchS(1:round(numNB/2)); selBranchFn(1:floor(numNB/2))]);
    
    %Check if the size of the hybrid list is equal to the size of the
    %rest of the lists
    branchSF(branchSF==0) = []; %remove zero elemnts if any
    while length(branchSF) < length(branchS)
        branchS = branchS(1:end-1);
        branchF = branchF(1:end-1);
    end
    
    %%Upgrade the selected branches
    [ systemS, systemF, systemSF, idxS, idxF, idxSF ] = ...
        updateBranchList( branch, branchS, branchF, branchSF );

end