function checkDNSResult(cp,result)
% CHECKDNSRESULT Rejects saved results produced under another DNS definition.
% Raises a descriptive error when the result and current run modes differ.

% Inputs:
% cp             Control parameters selecting the current DNS definition.
% result         Saved or reused result structure; unlabelled results mean total.

% Outputs:
% None.

%% History of changes/modifications/upgrades
% When              % Who               % What
% 25.10.2026        B.Gjorgiev          Created (assisted by Codex, Astra 6.0)

    mode = 'total'; % results saved before this option used total DNS
    if isfield(result,'dnsMode'), mode = result.dnsMode; end
    if ~strcmp(mode,dnsMode(cp))
        error('Cascades:ResultDNSModeMismatch', ...
            'The result uses %s DNS; this run uses %s DNS. Recompute using the selected mode.', ...
            mode,dnsMode(cp))
    end
end
