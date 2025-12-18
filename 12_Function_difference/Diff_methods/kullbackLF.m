function [ kullDist ] = kullbackLF( data, simu )
% KULLBACKLF calculates the distance between the Line failure occurrence 
% distributions using the Kullback-Leibler divergence method [1].

% [1] Kullback, S. & Leibler, R. A. (1951). On Information and Sufficiency. 
% Ann. Math. Statist. 22(1): 79-86.

% Inputs:
% Distribution 1
% data          [1 x Nevents] a vector of events - x-axis
% Distribution 2
% simu          [1 x Nevents] a vector of events - x-axis

% Outputs:
% kullDist      the Kullback distance (the difference between the distributions)

%% History of changes/modifications/upgrades
% When              % Who                           % What
% 00.00.2018        G.Sansavini / B.Gjorgiev        Created

%% Initiate
    % Create the CDF
    [~,X1,~,~] = ecdf(data,'function','survivor');
    [~,X2,~,~] = ecdf(simu,'function','survivor');
    
    % Find the limits
    X_left = min(min(X1),min(X2));
    X_right = max(max(X1),max(X2));

    % Smooth the data
    [smooth_ccdf_data,~] = ksdensity(data,linspace(X_left,X_right,X_right),'support',[-0.00001 X_right+1],'function','survivor');
    % Smooth the simulation results
    [smooth_ccdf_simulation,~] = ksdensity(simu,linspace(X_left,X_right,X_right),'support',[-0.00001 X_right+1],'function','survivor');


    first_vectorD  = smooth_ccdf_data(1:length(smooth_ccdf_data)-1);
    second_vectorD = smooth_ccdf_data(2:length(smooth_ccdf_data));
    piD            = first_vectorD-second_vectorD;

    first_vectorS  = smooth_ccdf_simulation(1:length(smooth_ccdf_simulation)-1);
    second_vectorS = smooth_ccdf_simulation(2:length(smooth_ccdf_simulation));
    piS            = first_vectorS - second_vectorS;

    % Calculate the error
    kullDist = sum(piD.*log(piD./piS))+sum(piS.*log(piS./piD));

end