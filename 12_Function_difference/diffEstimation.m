function [ disDiff ] = diffEstimation( dnsNo, dnsMw, lineTripped, cp )
% DIFFESTIMATION is used to calculate the difference/distance between
% distributions:
% (1) the difference between CCDF of DNS distributions
% (2) the difference between CCDF of Line outage occurrence distributions
% The obtained results are used as a measure for:
% (1) the difference between data and simulation results
% (2) the difference between two systems/configurations from security point of view
% (3) system expansion planning
% (4) to assess the difference between different simulation models

% NOTE! Different terminology may be used, i.e., "distance" instead of "difference".

% Inputs:
% lS1               [1 x nH*nC] a vector containing the normalized DNS occurring after simulating all contingencies
% lS2               [1 x nH*nC] a vector containing the DNS in MW occurring after simulating all contingencies
% lineTripped       [1 x nH*nC] a vector containing the Line tripped occurring after simulating all contingencies
% cp                a data structure containing all of the control parameters

% Outputs:
% disDiff           [2 x 1] vector containing the 1) DNS distributions
%                   difference; 2) Line failure occurrence distributions difference

%% History of changes/modifications/upgrades
% When              % Who               % What
% 00.00.2017        B. Gjorgiev         Created
% 00.07.2022        B. Gjorgiev         New methods are added: Area under
%                                       the curve difference, Wasserstein distance

    %% Check status of selected inputs
    % If max DNS search is performed - return empty distributions difference values
    if isfield(cp,'narMDNS') || isfield(cp,'assignSR') ,  disDiff = repmat(' ',[1,2]);  return,  end
    
    % Select normalized or in MW DNS output to process
    if cp.dnsResType == 1, loadShedded = dnsNo; else, loadShedded = dnsMw; end
    
    % Zero removal from the dns/branch failure vectors (if needed)
    [ loadShedded, lineTripped ] = zeroRem( loadShedded, lineTripped, cp );
    
    %% Flags
    % Distribution difference estimation method
    distM = 4; % Five methods are available; Recommended to use:
    % Method 4 (Euclidean distance)
    % Method 5 (Kullback–Leibler divergence)
    % Method 6 (Area under the curve difference)
    % Method 7 (Wasserstein distance)
    
    % Number of bins in the Kullback method
    bins = 2000;

    % Function difference utilization 
    funUti = 1;
    % 1 Use them as separate entities (Default!)
    % 2 Aggregate them in one value
    
    % Methods
    % methods = {'Distance correlation','PMF difference','Kolmogorov-Smirnoff Test',...
    %    'Euclidean distance','Kullback–Leibler divergence','Area under the curve difference',...
    %    'Wasserstein distance'};
    
    %% Initialize parameters
    Ref = cp.Ref;       % reference DNS and Line outage occurrence probability distributions 
    if isfield(cp,'selMethod'),  selMethod = cp.selMethod;  else,  selMethod = 0;  end % method selected

    %% The difference between DNS distributions
    %__________________________________________________________________________
    % Read the reference data (historical data or configuration of interest)
    if cp.dnsResType == 1,  refDNS = Ref.dnsNo;  else,  refDNS = Ref.dnsMw; end
    refDNS  = sort(refDNS);
    refN    = length(refDNS);
    refCCDF = 1-(0:(refN-1))'/refN;

    %__________________________________________________________________________
    % Calculate the CCDF for the simulation results
    simDNS  = sort(loadShedded);
    simN    = length(simDNS);
    simCCDF = 1-(0:(simN-1))'/simN;

    % Create a special case of PMF with "n" bins. The recommended "n" is 20
    % This special case is used for methods 1 and 2
    [cderef, cen_cderef] = histcounts(refDNS, 20);
    refCCDF20 = cderef/sum(cderef); 
    cdesim    = histcounts(simDNS, cen_cderef);
    simCCDF20 = cdesim/sum(cdesim);

    if ~isempty(refDNS) % if the reference DNS vector is not empty
        if ~all(simDNS==0) % if the simulation DNS vector is not all zeros (no DNS events)
            switch distM
                case 1
                    % Method 1 (Distance correlation)
                    % Create vectors
                    xc = [cen_cderef(1:end-1)', refCCDF20'];
                    yc = [cen_cderef(1:end-1)', simCCDF20'];        
                    % Calculate the error
                    diffD = distcorr(xc,yc);
                case 2
                    % Method 2 (PMF difference)
                    % Calculate the error
                    diffD = mean(refCCDF20-simCCDF20);
                case 3
                    % Method 3 (Kolmogorov-Smirnoff Test)
                    % The kstest2 returns the KS test statistic, i.e the difference  
                    % between the cdf's of the distributions
                    [~, ~, diffD] = kstest2( refCCDF, simCCDF );

                    % The estimate is always positive number. To get a direction, i.e.
                    % "-" for CCDFref < CCDF or "+" for CCDFref > CCDF we perform
                    % additional checks
                    if numint( refDNS, refCCDF, simDNS, simCCDF ) < 0
                        % Correct the sign
                        diffD = -1 * diffD;
                    end
                case 4
                    % Method 4 (Euclidean distance)
                    diffD = euclidean( refDNS, refCCDF, simDNS, simCCDF ); 
                case 5
                    % Method 5 (Kullback-Leibler divergance)
                    diffD = kullbackDNS( refDNS, simDNS, bins );
                    % dvalid = plotKullDNS( emDref, emD, bins ); %for plotting

                    % The estimate is always positive number. To get a direction, i.e.
                    % "-" for CCDFref < CCDF or "+" for CCDFref > CCDF we perform
                    % additional checks
                    if numint( refDNS, refCCDF, simDNS, simCCDF ) < 0
                        % Correct the sign
                        diffD = -1 * diffD;
                    end
                    
                case 6
                    % Method 6 (Numerical integration)
                    diffD = numint( refDNS, refCCDF, simDNS, simCCDF );
                    
                case 7
                    % Method 7 (Wasserstein distance)
                    diffD = wsdistance( refDNS, simDNS );
                    
                    % The estimate is always positive number. To get a direction, i.e.
                    % "-" for CCDFref < CCDF or "+" for CCDFref > CCDF we perform
                    % additional checks
                    if numint( refDNS, refCCDF, simDNS, simCCDF ) < 0
                        % Correct the sign
                        diffD = -1 * diffD;
                    end
            end

            % Calculate the absolute value if calibration is performed
            if selMethod == 2 %model calibration
                diffD = abs(diffD);
            end
            
        else
            diffD = inf;
        end
    else
        diffD = [];
    end

    %% The difference between Line outage occurrences distributions
    %__________________________________________________________________________
    % Read the reference data (historical data or configuration of interest)   
    if isfield(Ref,'pdfL')
        refPMF = Ref.pdfL;
        % Reconstruct the number of failure
        refNLF = [];
        countsRef = round(refPMF*18000);
        for i = 1 : length(countsRef)
            refNLF = [refNLF; i+zeros(countsRef(i),1)];
        end
    else
        refNLF = Ref.nlf;
        if ~isempty(refNLF)
            refH   = histcounts(refNLF, max(refNLF))';
            refPMF = refH/sum(refH);
        else
            refPMF = [];
        end
    end
    
    %__________________________________________________________________________
    % Create difference/distance estimation components for simulation results
    simNLF = lineTripped;
    try
        simH   = histcounts(simNLF, max(simNLF))';
    catch
        simH = ones(length(simNLF));
        warning('No Powerline failures present, replacing histogram with ones!')
    end
    simPMF = simH/sum(simH);
    
    
    if ~isempty(refPMF)     
        if ~all(simNLF==0)          
            [cltref, cen_cltref] = histcounts(refNLF, max(refNLF));
            % Only for method 1 and 2
            clts   = histcounts(simNLF, cen_cltref);
            ccdfLs = clts/sum(clts);
            switch distM
                case 1
                    % Method 1 (Distance correlation)
                    % Create vectors
                    xl = [cen_cltref', refPMF];
                    yl = [cen_cltref', ccdfLs'];
                    % Calculate the error
                    diffL = distcorr(xl,yl);
                case 2
                    % Method 2 (PMF difference)
                    % Calculate the error
                    diffL = mean(refPMF'-ccdfLs); 
                case 3
                    % Method 3 (Kolmogorov-Smirnoff Test)
                    [~, ~, diffL] = kstest2( refPMF, simPMF );
                    % The estimate is always positive number. To get a direction, i.e.
                    % "-" for ccdfLref < ccdfL or "+" for ccdfLref > ccdfL we perform
                    % additional checks
                    if euclidean( cltref, refPMF, simH, simPMF ) < 0
                        %Correct the sign
                        diffL = -1 * diffL;
                    end
                case 4
                    % Method 4 (Euclidean distance)
                    diffL = euclidean( cltref, refPMF, simH, simPMF );
                case 5
                    % Method 5 (Kullback-Leibler divergance)
                    diffL = kullbackLF( refNLF, simNLF );
                    % lvalid    = plotKullLF( emLref, emL ); %for ploting

                    % The estimate is always positive number. To get a direction, i.e.
                    % "-" for ccdfLref < ccdfL or "+" for ccdfLref > ccdfL we perform
                    % additional checks
                    if euclidean( cltref, refPMF, simH, simPMF ) < 0
                        % Correct the sign
                        diffL = -1 * diffL;
                    end
                case 6
                    % Method 6 (Numerical integration)
                    diffL = numint( cltref, refPMF, simH, simPMF );
                case 7
                    % Method 7 (Wasserstein distance)
                    diffL = wsdistance( cltref, simH );
                    
                    % The estimate is always positive number. To get a direction, i.e.
                    % "-" for ccdfLref < ccdfL or "+" for ccdfLref > ccdfL we perform
                    % additional checks
                    if numint( cltref, refPMF, simH, simPMF ) < 0
                        % Correct the sign
                        diffL = -1 * diffL;
                    end
            end

            % Calculate the absolute value if calibration is performed
            if selMethod == 2
                diffL = abs(diffL);
            end
        else
            diffL = inf;
        end
    else
        diffL = [];
    end

    %% Calculate the objective function
    if funUti == 1
        disDiff = [diffD; diffL]; % separated objectives
    else
        disDiff = 0.5*diffD + 0.5*diffL; % aggregated objectives
    end
end