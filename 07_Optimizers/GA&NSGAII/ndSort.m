function [fitness, Fronts] = ndSort(popsize, obj, coFe)
% NDSORT sorts the population according to dominance of solution over other
% solutions [1]. The procedure is made for constrained and unconstrained 
% optimization problems. This function uses the work by Aravind Seshadri 
% as a template. However, the current function is completely rewritten.
% The current function deals with un-constrained, constraint, single objective 
% and multi-objective optimization problems. 
% Build by Blazhe Gjorgiev.

% [1] *Kalyanmoy Deb, Amrit Pratap, Sameer Agarwal, and T. Meyarivan*, |A Fast
% Elitist Multiobjective Genetic Algorithm: NSGA-II|, IEEE Transactions on 
% Evolutionary Computation 6 (2002), no. 2, 182 ~ 197.

% Inputs:
% popsize       the size of the population
% obj           [popsize x Nobj] a matrix containing the objective functions values for each solution from the parent population
% coFe          [popsize x 2], where the first column holds the constraint violations 
%               and the second column denotes the feasibility of each solution in the population.

% Outputs:
% fitness       for bi-objective problems: 
%               [popsize x 6] matrix containing the info of each solution: (1) solution index,
%               (2) objective function 1 values, (3) objective function 2 values, (4) constraint 
%               violation values, (5) feasibility values, (6) non-dominance rank 
% Fronts        a structure where each field contains the indices of each front

%% History of changes/modifications/upgrades
% When              % Who               % What
% 00.03.2019        B.Gjorgiev          Created / using as template the work from Aravind Seshadri: https://ch.mathworks.com/matlabcentral/fileexchange/10429-nsga-ii-a-multi-objective-optimization-algorithm.
%                                       First version created 2013/2014.
% 11.05.2025        B.Gjorgiev          Fully restructured for efficiency and robustness (ChatGPT is used for assistance)

    %% Initialize containers
    ranks = zeros(popsize,1);
    solution = struct('n', num2cell(zeros(1,popsize)), 'p', repmat({[]},1,popsize));
    Fronts(1).members = [];
    updf = 1;
    
    for i = 1:popsize
        for j = 1:popsize
            if i == j, continue; end

            % Initialize solutions
            feas_i = coFe(i,2);
            feas_j = coFe(j,2);
            % Initialize violations
            viol_i = coFe(i,1);
            viol_j = coFe(j,1);
    
            % Constraint-dominance rules
            if feas_i == 0 && feas_j == 1
                % feasible dominates infeasible
                solution(i).p = [solution(i).p j];
            elseif feas_i == 1 && feas_j == 0
                % infeasible dominated by feasible
                solution(i).n = solution(i).n + 1;
            elseif feas_i == 1 && feas_j == 1
                % both infeasible: smaller constraint violation dominates
                if viol_i < viol_j
                    solution(i).p = [solution(i).p j];
                elseif viol_i > viol_j
                    solution(i).n = solution(i).n + 1;
                end
            else
                % both feasible: use Pareto dominance
                less = all(obj(i,:) <= obj(j,:)) && any(obj(i,:) < obj(j,:));
                more = all(obj(j,:) <= obj(i,:)) && any(obj(j,:) < obj(i,:));
    
                if less
                    solution(i).p = [solution(i).p j];
                elseif more
                    solution(i).n = solution(i).n + 1;
                end
            end
        end
    
        % If no one dominates i → first front
        if solution(i).n == 0
            ranks(i) = 1;
            Fronts(updf).members = [Fronts(updf).members i];
        end
    end
    
    % Build successive fronts
    while ~isempty(Fronts(updf).members)
        memebrsNext = [];
        for i = Fronts(updf).members
            for j = solution(i).p
                solution(j).n = solution(j).n - 1;
                if solution(j).n == 0
                    ranks(j) = updf + 1;
                    memebrsNext = [memebrsNext j];
                end
            end
        end
        updf = updf + 1;
        Fronts(updf).members = memebrsNext;
    end
    
    % Remove empty final front
    if isempty(Fronts(end).members)
        Fronts(end) = [];
    end
    
    % Assemble the outputs
    fitness = [(1:popsize)' obj coFe ranks];
    
    % Sort by rank
    fitness = sortrows(fitness, size(fitness,2));

end