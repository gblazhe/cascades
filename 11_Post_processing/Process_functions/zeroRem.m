function [ dns, lineTripped, blackoutOnly ] = zeroRem( dns, lineTripped, cp )
% ZEROREM prepares a conditional comparison with historical blackout records.
% Only comparison copies are filtered; saved simulation outcomes stay intact.
% Complete references retain zeros. Positive-only references without a known
% original event count permit comparison of blackout sizes, not frequency.

% Inputs:
% dns, lineTripped  Simulated DNS and line-outage samples for comparison.
% cp                Control parameters containing the selected reference.
% Outputs:
% dns, lineTripped  Complete samples or legacy positive-only comparison copies.
% blackoutOnly      True when the comparison is conditional on positive DNS.

%% History of changes/modifications/upgrades
% When              % Who               % What
% 00.04.2019        B .Gjorgiev         Created
% 10.08.2019        B. Gjorgev          Restructured
% 25.10.2026        B.Gjorgiev          Distinguished complete and blackout-only comparisons (assisted by Codex, Astra 6.0)

    blackoutOnly = false;
    if ~isfield(cp,'Ref') || isempty(cp.Ref), return; end
    if cp.dnsResType == 1, reference = cp.Ref.dnsNo; else, reference = cp.Ref.dnsMw; end
    [reference,support] = prepareDNSReference(reference,cp.Ref,false);
    blackoutOnly = ~isempty(reference) && all(reference > 0) && ~support.known && ...
        (~isfield(cp.Ref,'numC') || isempty(cp.Ref.numC));
    if blackoutOnly
        dns = dns(dns > 0);
        lineTripped = lineTripped(lineTripped > 0);
    end
end
