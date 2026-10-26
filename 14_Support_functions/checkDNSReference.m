function cp = checkDNSReference(cp)
% CHECKDNSREFERENCE Prevents comparisons between different DNS definitions.
% Legacy references mean total DNS. EP and calibration require compatible
% references; CFS and vulnerability continue with a NOTE and no comparison.

% Inputs:
% cp             Control parameters with an optional Ref structure.

% Outputs:
% cp             Parameters with incompatible optional reference comparisons omitted.

%% History of changes/modifications/upgrades
% When              % Who               % What
% 25.10.2026        B.Gjorgiev          Created (assisted by Codex, Astra 6.0)

    mode = dnsMode(cp);
    if ~isfield(cp,'Ref') || isempty(cp.Ref), return; end
    Ref = cp.Ref;
    if ~isstruct(Ref) || ~isscalar(Ref)
        error('Cascades:InvalidDistributionReference','cp.Ref must be empty or a scalar structure.')
    end
    refMode = 'total';
    if isfield(Ref,'dnsMode')
        if ~(ischar(Ref.dnsMode) || (isstring(Ref.dnsMode) && isscalar(Ref.dnsMode))) || ...
                ~any(strcmp(Ref.dnsMode,{'total','residual'}))
            error('Cascades:InvalidDNSMode','Ref.dnsMode must be total or residual.')
        end
        refMode = char(Ref.dnsMode);
    end
    supplied = false;
    for field = {'dnsNo','dnsMw','nlf','pdfL','Risk'}
        supplied = supplied || (isfield(Ref,field{1}) && ~isempty(Ref.(field{1})));
    end
    % Keep the reason when a CFS-only caller later requests a method.
    omitted = isfield(Ref,'omittedDNSMode');
    if omitted, refMode = Ref.omittedDNSMode; end
    if (supplied && ~strcmp(mode,refMode)) || omitted
        message = sprintf(['This run uses %s DNS; the reference uses %s DNS. ' ...
            'Load a matching reference or change cp.useResidualDNS.'],mode,refMode);
        if isfield(cp,'selMethod') && any(cp.selMethod == [1 2])
            error('Cascades:ReferenceDNSModeMismatch','%s',message)
        end
        if ~omitted
            fprintf('NOTE: Reference comparison omitted. %s\n',message)
        end
        cp.Ref = struct('dnsNo',[],'dnsMw',[],'nlf',[], ...
            'dnsMode',mode,'omittedDNSMode',refMode);
    else
        cp.Ref.dnsMode = refMode;
    end
end
