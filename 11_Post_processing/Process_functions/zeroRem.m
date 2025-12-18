function [ dns, lineTripped ] = zeroRem( dns, lineTripped, cp )
%REMZERO removes zero events from the output results if required.

%% History of changes/modifications/upgrades
% When              % Who               % What
% 00.04.2019        B .Gjorgiev         Created
% 10.08.2019        B. Gjorgev          Restructured

    %% Zero removal from the DNS vector
    if (cp.dnsResType == 1 && ~isempty(cp.Ref.dnsNo) && all(cp.Ref.dnsNo > 0)) || (cp.dnsResType == 2 && ~isempty(cp.Ref.dnsMw) && all(cp.Ref.dnsMw > 0))
        dns         = dns(dns > 0);
        lineTripped = lineTripped(lineTripped > 0);
    end
end