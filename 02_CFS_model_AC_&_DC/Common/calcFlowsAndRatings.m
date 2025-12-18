function [ maxFlow, rating ] = calcFlowsAndRatings( branchFlow, branchRating, RATE )
% Compute the maximum flow of branches, using the results in branchFlow and 
% the limits in branchRating.

    %% Initialize
    pf = branchFlow(:, MPTool.brch.PF);
    qf = branchFlow(:, MPTool.brch.QF);
    pt = branchFlow(:, MPTool.brch.PT);
    qt = branchFlow(:, MPTool.brch.QT);
    
    %% Calculate AC branch power flows and ratings
    flowF   = sqrt(pf.^2 + qf.^2); % Flow from bus
    flowT   = sqrt(pt.^2 + qt.^2); % Flow to bus
    maxFlow = max(flowF, flowT);   % Max branch flow
    
    % Get the rating(s)
    rating  = branchRating(:, RATE);
    
    %% Calculate DC branch power flows and ratings
    % The ratings of HVDC converter stations often determine the active and reactive power limits.
    % As the converters are typically enclosed, these limits are assumed weather-independent.
    
    isDc = MPTool.getBranchType(branchFlow);
    
    if any(isDc)
        pf = pf(isDc, :);
        qf = qf(isDc, :);
        qt = qt(isDc, :);
    
        [pMin, pMax, qfMin, qfMax, qtMin, qtMax] = getDcBranchLimits(branchRating(isDc, :));
    
        pMinViol = pMin - pf;
        pMaxViol = pf - pMax;
    
        qfMinViol = qfMin - qf;
        qfMaxViol = qf - qfMax;
    
        qtMinViol = qtMin - qt;
        qtMaxViol = qt - qtMax;
    
        viol = [pMinViol, pMaxViol, qfMinViol, qfMaxViol, qtMinViol, qtMaxViol]; % Positive values indicate limit violation
    
        ratings = [pMin, pMax, qfMin, qfMax, qtMin, qtMax];
    
        viol    = max(viol, [], 2);          % Find the largest violation for each branch
        ratings = max(abs(ratings), [], 2);  % Use the largest P/Q limit as reference
        flows   = ratings + viol;            % Such that flows will be greater than ratings if there is a violation
        flows   = max(flows, 0);
    
        maxFlow(isDc)   = flows;
        rating(isDc)    = ratings;
    end

end

% Get branch limits
function [pMin, pMax, qfMin, qfMax, qtMin, qtMax] = getDcBranchLimits(branch)
    pMin  = branch(:, MPTool.brch.PMIN);
    pMax  = branch(:, MPTool.brch.PMAX);
    qfMin = branch(:, MPTool.brch.QMINF);
    qfMax = branch(:, MPTool.brch.QMAXF);
    qtMin = branch(:, MPTool.brch.QMINT);
    qtMax = branch(:, MPTool.brch.QMAXT);
end