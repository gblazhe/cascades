function tolerance = expansionBudgetTolerance(values)
% EXPANSIONBUDGETTOLERANCE returns a roundoff-only budget tolerance.
% The tolerance scales with the compared costs and is used only to avoid
% rejecting mathematically exact totals because of binary floating point.

% Inputs:
% values        finite real costs or budget values being compared
%
% Outputs:
% tolerance     sixteen units in the last place at the largest magnitude

%% History of changes/modifications/upgrades
% When              % Who               % What
% 28.07.2026        B.Gjorgiev          Created

    if ~isnumeric(values) || ~isreal(values) || any(~isfinite(values),'all')
        error('Cascades:InvalidExpansionBudgetComparison', ...
            'Expansion budget comparisons require finite real numeric values.')
    end
    values = double(values);
    if isempty(values)
        tolerance = 0;
    else
        tolerance = 16*eps(max(abs(values),[],'all'));
    end
end
