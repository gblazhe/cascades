function [ par1, par2 ] = raSelection( ~, popsize, ~ )
% raSelection is a rank selection operator. Ranking avoids giving the 
% largest share of offspring to a small group of highly fit chromosomes, 
% and thus reduces the selection pressure when the fitness variance is high.

% Input:
% popsize       the size of the population

% Output:
% par1 & par2   [1 x popsize/2] a vector containing the indices of the
%               parent solutions (chromosomes)

%% History of changes/modifications/upgrades
% When              % Who               % What
% 00.03.2019        B.Gjorgiev          Created / Adapted from "Practical genetic algorithms / Randy L. Haupt, Sue Ellen Haupt.—2nd ed"
%                                       First version created 2009.

    %% Probability for mating
    np   = ceil((popsize)/2);               % number of pairings
    prob = ((1:popsize)/sum(1:popsize))';   % weight of the chromosomes according to rank
    prob = (flipud(prob))';                 % flip up-down
    odds = [0 cumsum(prob(1:popsize))];     % probability of mating
    
    % Random pick of mates
    pickPa1 = rand(1,np);                   % pick parent 1
    pickPa2 = rand(1,np);                   % pick parent 2
    
    %% Select parents
    counter = 1;
    par1 = zeros(1,np);
    par2 = zeros(1,np);
    while counter <= np
        for i = 2 : popsize+1
            if pickPa1(counter)<=odds(i) && pickPa1(counter)>odds(i-1)
                par1(counter) = i-1; % index of parent 1
            end
            if pickPa2(counter)<=odds(i) && pickPa2(counter)>odds(i-1)
                par2(counter) = i-1; % index of parent 2
            end
        end
        counter = counter + 1;
    end

end