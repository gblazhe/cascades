function [ pop ] = trimr( pop, cp )
% TRIMR adjusts the results if they are out of the optimization parameter
% bounders. Additional operations are added to make the original operator 
% functional for the current optimization problems:
% (1) adapt mini and maxi to the size of the population if the boundary
% entry is not a match
% (2) Calculate the absolute values of the population
% (3) Adapt the output for integer problems
% (4) Adjust the resulting population according to the selected method

% Inputs:
% pop           [popsize x Nvar] a population of possible solutions 
% cp            a data structure containing all of the control parameters

% Outputs:      
% pop           [popsize x Nvar] the adjusted population fitting the decision variables bounds

%% History of changes/modifications/upgrades
% When              % Who               % What
% 00.03.2019        B.Gjorgiev          Adapted based on: https://drive.google.com/file/d/0B96X2BLz4rx-OHlBeGF3VjdKcjg/view
    
    %% Initilize
    mini = cp.bounds(:,1); % min of the decision variables bounds
    maxi = cp.bounds(:,2); % max of the decision variables bounds
    
    %% Execute boundery correction
    
    % Addapt mini and maxi vectors to the number of decision variables.
    % This action is performed when a sinlge bound {min,max} exists for
    % all decision variables.
    if numel(mini) == 1
        mini = mini * ones(1,size(pop,2));
    end
    if numel(maxi) == 1
        maxi = maxi * ones(1,size(pop,2));
    end
    
    % Go on the positive side
    pop = abs(pop);
    
    % Performes the ajustment
    for i = 1 : size(pop,2)
        pop(pop(:,i)<mini(i),i) = mini(i);
        pop(pop(:,i)>maxi(i),i) = maxi(i);
    end
    
    %% Adjust results according to the selected method
    % selMethod:
    % 1 for expansion
    % 2 for calibration
    % 3 for search of max DNS
    
    % Round the population when integer variables are needed (selMethod 1 and 3)
    if cp.selMethod ~= 2 
        pop = round(pop);       
    end
    
    % Correct repeating elements when selMethod is set to 3
    if cp.selMethod == 3
        if size(pop,2) > 1
            for i = 1 : size(pop,1)
                row = pop(i,:);
                for j = 1 : length(row)-1
                    if any(row(j) == row(j+1:end))
                        pop(i,j) = randi(max(max(pop)),1,1);
                    end
                end
            end
        end
    end

end

