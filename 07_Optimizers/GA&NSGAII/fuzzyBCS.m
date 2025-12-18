function [ BSC, objBSC, posBSC ] = fuzzyBCS( pop, popsize, obj )
% FUZZYBCS determines the best compromise (BCS) solution.

% Inputs:
% pop           [popsize x Nvar] a population of possible solutions
% popsize       the size of the population
% obj           [popsize x Nobj] a matrix containing the objective functions values for each solution from the parent population

% Outputs:
% BSC           [nBCS x Nvar] the best compromise solution(s), more than one are possible (nBCS)
% objBSC        [nBCS x Nobj] the objective functions values of the BCS(s)
% posBSC        the position in the population (index - the row number in pop)

%% History of changes/modifications/upgrades
% When              % Who               % What
% 00.00.2017        B.Gjorgiev          Created

    %% Find the range of the objective functions
    objR = zeros(size(obj,2),2);
    for i = 1 : size(obj,2)
       objR(i,:) = [min(obj(:,i)) max(obj(:,i))]; 
    end

    %% Calculate the membership function value of all solutions
    % For all objective functions - a linear membership function is used
    mfv = zeros(popsize,size(obj,2));
    for i = 1 : popsize
        for j = 1 : size(obj,2)
            if obj(i,j) <= objR(j,1)
                mfv(i,j) = 1;
            elseif obj(i,j) >= objR(j,2)
                mfv(i,j) = 0;
            else
                mfv(i,j) = (objR(j,2)-obj(i,j))/(objR(j,2)-objR(j,1));
            end
        end
    end

    %% Calculate the degree of performance of each solution
    degPref = zeros(1,popsize);
    for i = 1 : popsize
        degPref(i) = sum(mfv(i,:))/sum(sum(mfv));
    end

    %% Find the BSC
    posBSC = find(degPref == max(degPref)); %position of the BSC
    objBSC = obj(posBSC,:); %objective values of BSC
    BSC    = pop(posBSC,:); %the BSC

end