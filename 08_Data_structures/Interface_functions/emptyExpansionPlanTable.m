function expPlanTable = emptyExpansionPlanTable()
% EMPTYEXPANSIONPLANTABLE creates an empty table for the expansion interface.
%
% The same seven-column contract is used for populated and empty expansion
% plans. In particular, retaining NewInvestment lets iterative displays and
% exported results filter an empty plan without special-case field checks.
%
% Output:
% expPlanTable    typed empty Cascades-CentIv expansion-plan table

%% History of changes/modifications/upgrades
% When              % Who                     % What
% 29.07.2026        B.Gjorgiev                Created

    variableNames = {'LineNum','idFromBus','idToBus','LineName', ...
        'Rank','NewInvestment','Model'};
    variableTypes = {'double','double','double','string', ...
        'double','double','string'};
    expPlanTable = table('Size',[0 length(variableNames)], ...
        'VariableTypes',variableTypes,'VariableNames',variableNames);
end
