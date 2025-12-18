function calcBranLoading( mpcInitial, PF, PT, QF, QT, RATE_A )
% CALCBRANLOADING calculates and dispaly information about the loading of
% the branches in the power system.

% Inputs:
% mpcInitial                a data structure containing all of the power system data
% PF, PT, QF, QT, RATE_A    indices, from Matpower

% Outputs:
%                           displays and plots loading data

%% History of changes/modifications/upgrades
% When              % Who               % What
% 27.01.2020        B. Gjorgiev         Created

    %% Calculate the branch power flows
    flowF       = sqrt(mpcInitial.branch(:,PF).^2 + mpcInitial.branch(:,QF).^2); % flow from bus
    flowT       = sqrt(mpcInitial.branch(:,PT).^2 + mpcInitial.branch(:,QT).^2); % flow to bus
    branFlow    = max(flowF, flowT);                                             % the line flow

    %% Calculate the loading
    branLoading = 100*abs(branFlow./mpcInitial.branch(:,RATE_A)); % in (%)
    numBran80   = sum(branLoading>80);                            % number of lines with loading larger than 80%
    bran80      = mpcInitial.branch(branLoading>80,[1,2]);        % the branches with loading larger than 80%
    numBran100  = sum(branLoading>100);                           % number of lines with loading larger than 100%
    bran100     = mpcInitial.branch(branLoading>100,[1,2]);       % the branches with loading larger than 80%
    avrBranLoad = mean(branLoading);                              % Average branch loading

    %% Disp loading data
    disp(['Number of lines with loading larger than 80: ', num2str(numBran80)])
    disp(['Number of overloaded lines: ', num2str(numBran100)])
    disp(['The average branch loading is: ', num2str(avrBranLoad)])

    % Display the branches with loading larger than 80%
    if ~isempty(bran80)
        table80 = array2table(bran80);
        varName = {'fromBus', 'toBus'};
        table80.Properties.VariableNames = varName;
        disp('The lines with loading larger than 80%:')
        disp(table80)
    end

    % Display the branches with loading larger than 100%
    if ~isempty(bran100)
        table100 = array2table(bran100);
        varName = {'fromBus', 'toBus'};
        table100.Properties.VariableNames = varName;
        disp('The lines with loading larger than 100%:')
        disp(table100)
    end

    % Plot the branch loading
    figure(103)
    stem(branLoading)
    xlabel('Line number')
    ylabel('Loading (%)')

    % Plot histogram
    figure(104)
    histogram(branLoading,round(max(branLoading)/10))
    xlabel('Loading (%)')
    ylabel('Number of lines')
end