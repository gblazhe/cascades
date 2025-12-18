function [ kullDist ] = plotKullLF( data, simu )
% PLOTKULLLF is used to plot the Line failure occurrence distributions.

% Inputs:
% Distribution 1
% data          [1 x Nevents] a vector of events - x-axis
% Distribution 2
% simu          [1 x Nevents] a vector of events - x-axis

% Outputs:
% kullDist      the Kullback distance (the difference between the distributions)

%% Initiate
    % Create the CDF
    [F1,X1,~,~] = ecdf(data,'function','survivor');
    [F2,X2,~,~] = ecdf(simu,'function','survivor');
    
    % Find the limits
    X_left = min(min(X1),min(X2));
    X_right = max(max(X1),max(X2));
    
    stairs(X1,F1)
    hold on

    % Smooth the data
    [smooth_ccdf_data,X1i] = ksdensity(data,linspace(X_left,X_right,X_right),'support',[0 X_right+1],'function','survivor');
    plot(X1i,smooth_ccdf_data)
    % Smooth the simulation results
    [smooth_ccdf_simulation,X2i] = ksdensity(simu,linspace(X_left,X_right,X_right),'support',[0 X_right+1],'function','survivor');
    plot(X2i,smooth_ccdf_simulation)
    
    stairs(X2,F2)
    
    first_vectorD  = smooth_ccdf_data(1:length(smooth_ccdf_data)-1);
    second_vectorD = smooth_ccdf_data(2:length(smooth_ccdf_data));
    piD            = first_vectorD-second_vectorD;
    XiD            = X1i(1:length(smooth_ccdf_data)-1);
    figure
    stem(XiD,piD,'b')
    hold on

    first_vectorS  = smooth_ccdf_simulation(1:length(smooth_ccdf_simulation)-1);
    second_vectorS = smooth_ccdf_simulation(2:length(smooth_ccdf_simulation));
    piS            = first_vectorS - second_vectorS;
    XiS            = X2i(1:length(smooth_ccdf_simulation)-1);
    stem(XiS,piS,'r')
    
    % Calculate the error
    kullDist = sum(piD.*log(piD./piS))+sum(piS.*log(piS./piD));

end