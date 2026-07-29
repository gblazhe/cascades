function [ Ref ] = setRef( cp, cfsResults )
% SETREF check and set reference data for comparison with the simulation
% results.

% Inputs:
% cp            a data structure containing all of the control parameters
% cfsResPop     a data structure containing the CFS results from the initial run of the CFS model

% Outputs:      
% Ref           a data structure containing reference data about a DNS
%               distribution and Line failure occurrence distribution

%% History of changes/modifications/upgrades
% When              % Who               % What
% 00.02.2019        B. Gjorgiev         Created
% 09.08.2023        B. Gjorgiev         Upgraded
% 28.07.2026        B.Gjorgiev          Recorded complete empirical support

    %% Check and set
    Ref = cp.Ref; 
    if isempty(Ref.dnsNo) && isempty(Ref.dnsMw)
        Ref.dnsMw = cfsResults.dnsMw;
        Ref.dnsNo = cfsResults.dnsNo;
        Ref.Risk  = cfsResults.Risk;
        Ref.nlf   = cfsResults.lineTripped;
        Ref.numC  = cp.nH*cp.nC;
        % Current references retain zero outcomes; explicit false markers
        % prevent them from being mistaken for older zero-omitting data.
        Ref.zeroDNSOmitted = false;
        Ref.zeroNLFOmitted = false;
    end
end
