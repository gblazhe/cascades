function [ kullDist ] = kullbackDNS( data, simu, bins )
% KULLBACKDNS calculates the distance between DNS distributions using the 
% Kullback-Leibler divergence method [1].

% [1] Kullback, S. & Leibler, R. A. (1951). On Information and Sufficiency. 
% Ann. Math. Statist. 22(1): 79-86.

% Inputs:
% Distribution 1
% data          [1 x Nevents] a vector of events - x-axis
% Distribution 2
% simu          [1 x Nevents] a vector of events - x-axis
% bins          Number of bins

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
    X_left = max(min(X1),min(X2));
    X_right = min(max(X1),max(X2));

    % Smooth the data
    [smooth_ccdf_data,~] = ksdensity(data,linspace(X_left,X_right,bins),'support',[min(data)-0.00001 max(data)+0.00001],'function','survivor');
    % Smooth the simulation results
    [smooth_ccdf_simulation,~] = ksdensity(simu,linspace(X_left,X_right,bins),'support',[min(simu)-0.00001 max(simu)+0.00001],'function','survivor');


    first_vectorD  = smooth_ccdf_data(1:length(smooth_ccdf_data)-1);
    second_vectorD = smooth_ccdf_data(2:length(smooth_ccdf_data));
    piD            = first_vectorD-second_vectorD;
    if any(piD==0)
        lastD = piD(find(piD,1,'last'));
        piD(piD==0) = lastD;
    end

    first_vectorS  = smooth_ccdf_simulation(1:length(smooth_ccdf_simulation)-1);
    second_vectorS = smooth_ccdf_simulation(2:length(smooth_ccdf_simulation));
    piS            = first_vectorS - second_vectorS;
    if any(piS==0)
        lastS = piS(find(piS,1,'last'));
        piS(piS==0) = lastS;
    end
    
    % Calculate the error
    kullDist = sum(piD.*log(piD./piS))+sum(piS.*log(piS./piD)); %Kullback method

end