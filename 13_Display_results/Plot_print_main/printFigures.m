function printFigures( res, cp, iter )
%PRINTFIGURES creates figures of the DNS and Line failure probability
%distributions.

% Inputs:
% res           a data structure containing all of the obtained results
% cp            a data structure containing all of the control parameters
% iter          a indicator used to account for the figure number when
%               plotting the results from the CFS and the methods

% Outputs:      Figures of the DNS and Line failure occurrence probabilities

%% History of changes/modifications/upgrades
% When              % Who               % What
% 00.00.2018        B. Gjorgiev         Created
% 29.07.2026        B.Gjorgiev          Handled zero line-outage distributions
% 25.10.2026        B.Gjorgiev          Labelled DNS basis and cleared stale curve overlays (assisted by Codex, Astra 6.0)

    %% Initialize parameters
    cp = checkDNSReference(cp);
    checkDNSResult(cp,res);
    Ref = cp.Ref;                        % reference data
    lineTripped = res.lineTripped;       % line tripped
    if cp.dnsResType == 1
        dns = res.dnsNo; % normalized
        axisDNS = 'DNS / Demand [/]';
    else
        dns = res.dnsMw; % in MW
        axisDNS = 'DNS [MW]';
    end
    
    axisDNS = [axisDNS ' (' dnsMode(cp) ')'];

    [dns,lineTripped,blackoutOnly] = zeroRem(dns,lineTripped,cp);

    %__________________________________________________________________________
    %% Read the reference data (historical data or configuration of interest) for the DNS
    if cp.dnsResType == 1,  refDNS = Ref.dnsNo;  else,  refDNS = Ref.dnsMw; end
    [refDNS,support] = prepareDNSReference(refDNS,Ref,false);
    if ~support.known && ~blackoutOnly
        fprintf('NOTE: Reference DNS curve omitted: its complete event count is unknown. Provide all outcomes or documented omitted-zero counts.\n')
        refDNS = [];
    end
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
    try
        simH   = histcounts(simNLF, max(max(simNLF),1))';
    catch
        simH = ones(length(simNLF));
        warning('NOTE: No Powerline failures present, replacing histogram with ones!')
    end
    simPMF = simH/sum(simH);
    
    %__________________________________________________________________________
    %% Display CCDF plots
    % Figure settings
    markSize = 4.3; % marker size
    fontSize = 12; % font size
    fontWeight = 'normal'; % bold
    figTitle = 0; % 0 no title, 1 display title
    figGrid  = 1; % 0 no grid, 1 display grid
    lColor = [0.4660, 0.6740, 0.1880]; % the color of the simulated risk curve
    mColor = [0.4660, 0.6740, 0.1880]; % the marker color for the simulated risk curve
    
    %__________________________________________________________________________
    % DNS
    figure(iter-1)
    clf % do not retain curves from an earlier run with another DNS basis
    if ~isempty(refDNS)
        h=loglog(refDNS,refCCDF,'s-','Color','k');
        set(h,'MarkerSize',markSize,'MarkerEdgeColor','none','MarkerFaceColor','k')
        hold on
    end
    h=loglog(simDNS,simCCDF,'s-','Color',lColor);
    set(h,'MarkerSize',markSize,'MarkerEdgeColor','none','MarkerFaceColor',mColor)
    set(gca,'FontSize',fontSize)
    set(gca,'FontWeight',fontWeight)
    xlabel(axisDNS)
    if blackoutOnly
        ylabel('Exceedance probability (blackout events only)')
    else
        ylabel('Exceedance probability')
    end
    % axis([1e-3 1e0 1e-2 1e0])
    if ~isempty(refDNS)
        legend('Reference data','Simulation results','Location','SouthWest')
    else
        legend('Simulation results','Location','SouthWest')
    end
    if figTitle==1,  title('DNS');  end
    if figGrid== 1,  grid on;  end

    %__________________________________________________________________________
    % Line
    figure(iter)
    clf
    if ~isempty(refPMF)
        h=loglog(1:length(refPMF), refPMF,'s-','Color','k');
        set(h,'MarkerSize',markSize,'MarkerEdgeColor','none','MarkerFaceColor','k')
        hold on
    end
    h=loglog(1:length(simPMF),simPMF','s-','Color',lColor);
    set(h,'MarkerSize',markSize,'MarkerEdgeColor','none','MarkerFaceColor',mColor)
    set(gca,'FontSize',fontSize)
    set(gca,'FontWeight',fontWeight)
    xlabel('Total number of outages')
    ylabel('Probability')
    axis([1 20 1e-5 1e0])
    if ~isempty(refPMF)
         legend('Reference data','Simulation results','Location','SouthWest')
    else
        legend('Simulation results','Location','SouthWest')
    end
    if figTitle==1,  title('Line outage probability');  end
    if figGrid== 1,  grid on;  end

end
