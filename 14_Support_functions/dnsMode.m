function mode = dnsMode(cp)
% DNSMODE Validates and names the selected DNS definition.
% A missing flag preserves total DNS. The flag must be scalar logical or 0/1.

% Inputs:
% cp             Control parameters, optionally containing useResidualDNS.

% Outputs:
% mode           Character vector: total (default) or residual.

%% History of changes/modifications/upgrades
% When              % Who               % What
% 25.10.2026        B.Gjorgiev          Created (assisted by Codex, Astra 6.0)

    residual = false;
    if isfield(cp,'useResidualDNS'), residual = cp.useResidualDNS; end
    if ~(islogical(residual) || isnumeric(residual)) || ...
            ~isscalar(residual) || ~ismember(residual,[0 1])
        error('Cascades:InvalidDNSMode','cp.useResidualDNS must be true or false.')
    end
    if residual, mode = 'residual'; else, mode = 'total'; end
end
