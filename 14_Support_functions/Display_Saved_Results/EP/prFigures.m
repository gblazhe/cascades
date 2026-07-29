function prFigures( res, cp, iter, dnsNo, dnsMw )
%PRINTFIGURES creates figures of the DNS and Line failure probability
%distributions.

% Inputs:
% res           a data structure containing all of the obtained results
% cp            a data structure containing all of the control parameters
% iter          a indicator used to aacount for the figure number when
%               plotting the results from the CFS and the methods

% Outputs:      Figures of the DNS and Line failure occurrence probabilities

%% History of changes/modifications/upgrades
% When              % Who               % What
% 00.00.2018        B. Gjorgiev         Created
% 29.07.2026        B.Gjorgiev          Handled zero line-outage distributions

    %% Initialize parameters
    Ref = cp.Ref;                        % reference data
    lineTripped = res.lineTripped;       % line tripped
    if cp.dnsResType == 1
        dns = dnsNo; % normalized
    else
        dns = dnsMw; % in MW
    end
    
    % Zero removal from the dns/branch failure vectors (if needed)
    [ dns, lineTripped ] = zeroRem( dns, lineTripped, cp );
    
    %__________________________________________________________________________
    %% Read the reference data (historical data or configuration of interest) for the DNS
    if cp.dnsResType == 1,  refDNS = Ref.dnsNo;  else,  refDNS = Ref.dnsMw; end
    refDNS  = sort(refDNS);
    refN    = length(refDNS);
    refCCDF = 1-(0:(refN-1))'/refN;

    %__________________________________________________________________________
    % Calculate the CCDF for the simulation results
    simDNS  = sort(dns);
    simN    = length(simDNS);
    simCCDF = 1-(0:(simN-1))'/simN;
    
    %__________________________________________________________________________
    %% Read reference data (historical data or configuration of interest) for the Line failure occurrence
    if isfield(Ref,'pdfL')
        refPMF = Ref.pdfL;
    else
        refNLF = Ref.nlf;
        if ~isempty(refNLF)
            refH   = histcounts(refNLF, max(max(refNLF),1))';
            refPMF = refH/sum(refH);
        else
            refPMF = [];
        end
    end
    
    %__________________________________________________________________________
    % Calculate the CCDF for the simulation result
    simNLF = lineTripped;
    simH   = histcounts(simNLF, max(max(simNLF),1))';
    simPMF = simH/sum(simH);
    
    %__________________________________________________________________________
    %% Print Results
    %__________________________________________________________________________
    % DNS
    figure(iter-1)
    if ~isempty(refDNS)
        h=loglog(refDNS,refCCDF,'bs-','MarkerSize',4);
        set(h,'MarkerEdgeColor','none','MarkerFaceColor','b')
        hold on
    end
    h=loglog(simDNS,simCCDF,'ro-','MarkerSize',4);
    set(h,'MarkerEdgeColor','none','MarkerFaceColor','r')
    set(gca,'FontSize',11)
    set(gca,'FontWeight','bold')
    xlabel('DNS')
    ylabel('Rank')
    % axis([1e-3 1e0 1e-2 1e0])
    if ~isempty(refDNS)
        legend('Reference data','Simulation results','Location','SouthWest')
    else
        legend('Simulation results','Location','SouthWest')
    end
    title('DNS')
    grid on

    %__________________________________________________________________________
    % Line
    figure(iter)
    if ~isempty(refPMF)
        h=loglog(1:length(refPMF), refPMF,'bs-','MarkerSize',4);
        set(h,'MarkerEdgeColor','none','MarkerFaceColor','b')
        hold on
    end
    h=loglog(1:length(simPMF), simPMF','ro-','MarkerSize',4);
    set(h,'MarkerEdgeColor','none','MarkerFaceColor','r')
    set(gca,'FontSize',11)
    set(gca,'FontWeight','bold')
    xlabel('Total number of outages')
    ylabel('Probability')
    axis([1 20 1e-5 1e0])
    if ~isempty(refPMF)
         legend('Reference data','Simulation results','Location','SouthWest')
    else
        legend('Simulation results','Location','SouthWest')
    end
    title('Line outage probability')
    grid on

end
