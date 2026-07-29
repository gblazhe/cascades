function [ eucDist ] = euclidean( x1, y1, x2, y2 )
% EUCLIDEAN calculates the Euclidean distance between two distributions.

% Inputs:
% Distribution 1: data
% x1        [1 x Nevents] a vector of events - x-axis
% y1        [1 x Nevents] a distribution of the x1 events - y-axis
% Distribution 2: simulations
% x2        [1 x Nevents] a vector of events - x-axis
% y2        [1 x Nevents] a distribution of the x2 events - y-axis

% Outputs:
% eucDist   the Euclidean distance (the difference between the distributions)

%% History of changes/modifications/upgrades
% When              % Who               % What
% 00.00.2017        B. Gjorgiev         Created
% 28.07.2026        B.Gjorgiev          Handled separated and degenerate distributions

    %% Flags
    eucMethod = 1;
    % 1 for Euclidean
    % 2 for Manhattan
    % 3 for modified Manhattan
    
    % Drop the first, e.g., 20% of the points
    drop = 0; % in (%)
    
    %% Set interpolation points
    interPoints = 10000;
    maximumDistance = sqrt(interPoints);
    
    %% Convert NaN
    x1(isnan(x1))=0;
    x2(isnan(x2))=0;
    y1(isnan(y1))=0;
    y2(isnan(y2))=0;
    
    %% Remove near-zero points
    k11 = x1<1e-5; %find zero elements in x
    x1(k11) = []; %reduce vector size by removing near zero elements
    y1(k11) = []; %remove same elements from y

    % To save calculation time reduce the vector size by removing near zero
    % elements
    k22 = x2<1e-5; %find zero elements in x
    x2(k22) = []; %reduce vector size by removing near zero elements
    y2(k22) = []; %remove same elements from y

    % Empty supports contain only near-zero events. Retain their security
    % direction on the same finite scale used for separated supports.
    if isempty(x1) || isempty(x2)
        if isempty(x1) && isempty(x2)
            eucDist = 0;
        elseif isempty(x1)
            eucDist = -maximumDistance;
        else
            eucDist = maximumDistance;
        end
        return
    end

    % Detect separated original supports before the small interpolation
    % increments below can alter a boundary.
    if max(x1) < min(x2)
        eucDist = -maximumDistance;
        return
    elseif max(x2) < min(x1)
        eucDist = maximumDistance;
        return
    end

    % A single positive point is a valid degenerate distribution. Duplicate
    % it with a very small increment so interp1 can retain that point mass.
    if isscalar(x1)
        increment = max(abs(x1),1)/10000;
        x1 = [x1(:); x1+increment];
        y1 = [y1(:); y1];
    end
    if isscalar(x2)
        increment = max(abs(x2),1)/10000;
        x2 = [x2(:); x2+increment];
        y2 = [y2(:); y2];
    end

    %% Correct repeated x-axis values with a small increment
    k1 = x1(1)/10000; %increment. Smaller increment higher precision.
    for i = 2 : length(x1)
        if ismember(x1(i),x1(1:i-1))
            x1(i:end) = x1(i:end)+k1;
        end
    end

    k2 = min(x2)/10000; %increment. Smaller increment higher precision.
    for i = 2 : length(x2)
        if ismember(x2(i),x2(1:i-1)) == 1
            x2(i:end) = x2(i:end)+k2;
        end
    end

    %% Find starting and ending point of the y-axis range
    p1 = max(min(x1),min(x2));
    p2 = min(max(x1),max(x2));

    % Non-overlapping supports represent complete separation. Return the
    % maximum finite distance in the current Euclidean mode and retain the
    % direction: a negative value means higher simulated risk.
    if p1 > p2
        eucDist = maximumDistance;
        if max(x1) < min(x2),  eucDist = -eucDist;  end
        return
    end
    
    xp = linspace(p1,p2,interPoints); % This vector defines the points on each distribution. 
        
    %% Calculate the interpolated versions
    try
        y1i = interp1(x1,y1,xp); %reference points
    catch
        error('Cascades:InvalidReferenceDistribution', ...
            'The reference distribution could not be interpolated. Check its values and dimensions.')
    end
    
    try
        y2i = interp1(x2,y2,xp); %simulation points
    catch
        error('Cascades:InvalidSimulatedDistribution', ...
            'The simulated distribution could not be interpolated. Check its values and dimensions.')
    end

    %% Calculate the difference
    
    % Estimate the sign
    if drop ~= 0
        sign = sum(y1i(ceil(drop/100*interPoints):end)-y2i(ceil(drop/100*interPoints):end)); %gives the sign, i.e. is the distribution bigger or smaller than the reference one
    else
        sign = sum(y1i-y2i); %gives the sign, i.e. is the distribution bigger or smaller than the reference one        
    end
    
    % EUCLIDEAN
    switch eucMethod
        % EUCLIDEAN
        case 1
            % Euclidean distance
            eucDist = sqrt(sum((y1i-y2i).^2));
            %eucDist = sqrt(sum((y1i(ceil(drop/100*interPoints):end)-y2i(ceil(drop/100*interPoints):end)).^2));
            
            % Add the sign
            if sign < 0
                eucDist = -1*eucDist;
            end
            
        % MANHATTAN    
        case 2
            % Manhattan distance
            eucDist = sum(abs(y1i-y2i));
            %eucDist = sum(y1i(ceil(drop/100*interPoints):end)-y2i(ceil(drop/100*interPoints):end));
            
            % Add the sign
            if sign < 0
                eucDist = -1*eucDist;
            end
            
        % MANHATTAN ("Modified")  
        case 3
            % Modified Manhattan distance
            eucDist = 100*sum(y1i-y2i)/sum(y1i);
            % eucDist = 100*sum(y1i(ceil(drop/100*interPoints):end)-y2i(ceil(drop/100*interPoints):end))/sum(y1i(ceil(drop/100*interPoints):end)); 
    end

end
