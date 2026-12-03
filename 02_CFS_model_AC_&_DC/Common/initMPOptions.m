function mpopt = initMPOptions(legacyMatpower, enforceQLims)
% INITMPOPTIONS configures the MATPOWER core and power-flow Q limits.
%
% Inputs:
% legacyMatpower    use the legacy MATPOWER core when nonzero
% enforceQLims      0: off; 1/2: standard MATPOWER modes; 3: DC-line-only extension
%
% Output:
% mpopt             MATPOWER options, with mode 3 disabled if its extension is absent

%% History of changes/modifications/upgrades
% When              % Who               % What
% 01.04.2025        B. Akbari           Created
% 07.11.2025        B. Gjorgiev         Updated with instructions on how to modify the MATPOWER code for Q limits
% 01.12.2026        B. Gjorgiev         Limited extension checks to mode 3 and reported fallback once (assisted by Codex, Astra 6.0)

    %% Use legacy MATPOWER core
    mpopt = mpoption;
    
    mpVer = mpver;
    mpVer = str2double(mpVer);
    if mpVer < 8.0
        legacyMatpower = 1;
    elseif legacyMatpower
        mpopt = mpoption(mpopt, 'exp.use_legacy_core', 1);
    else % if mpVer >= 8.0 && ~legacyMatpower
        disp('NOTE: Consider using legacy MATPOWER for faster performance.')
    end
    
    %% Enforce Q limits
    enforceQLims = updateQLimSetting(enforceQLims, legacyMatpower); % Reset enforceQLims if selective Q limits are not supported by MATPOWER
    mpopt = mpoption(mpopt, 'pf.enforce_q_lims', enforceQLims);

end

%% Enforce Q limits
function enforceQLims = updateQLimSetting(enforceQLims, legacyMatpower)
    % Standard modes do not require the Cascades extension. In particular,
    % DC simulations request mode 0 and must not inspect AC power-flow code.
    if enforceQLims ~= 3
        return
    end

    persistent checkedPath checkedStamp supportsQLims3 fallbackReported
    if legacyMatpower
        functionName = 'runpf';
        extensionPattern = '\<qlim\s*==\s*3\>';
    else
        functionName = 'mp.dme_gen';
        extensionPattern = '\<enforce_q_lims\s*==\s*3\>';
    end
    filePath = which(functionName);
    fileStamp = [];
    if ~isempty(filePath)
        fileInfo = dir(filePath);
        fileStamp = [fileInfo.datenum fileInfo.bytes];
    end

    % Recheck when the active implementation changes, rather than rereading
    % its source for every operating hour and every calibration candidate.
    if isempty(supportsQLims3) || ~strcmp(checkedPath,filePath) || ...
            ~isequal(checkedStamp,fileStamp)
        supportsQLims3 = false;
        if ~isempty(filePath)
            fileContent = fileread(filePath);
            fileContent = regexprep(fileContent,'(?s)%\{.*?%\}','');
            fileContent = regexprep(fileContent,'%[^\r\n]*','');
            supportsQLims3 = ~isempty(regexp(fileContent,extensionPattern,'once'));
        end
        checkedPath = filePath;
        checkedStamp = fileStamp;
        fallbackReported = false;
    end

    if ~supportsQLims3
        if ~fallbackReported
            fprintf('NOTE: Selective Q-limit mode 3 was requested, but its extension was not found in %s. Using enforceQLims=0.\n',functionName)
            fprintf('      Active MATPOWER source: %s. See the extension instructions in initMPOptions.m.\n',filePath)
            fallbackReported = true;
        end
        enforceQLims = 0;
    end
end

%% Extension for the legacy MATPOWER core (also available in MATPOWER 8)
% NOTE: Modify the active runpf when using the legacy core.
% Enter the commented code below right after Line 319 in runpf.
% To find the correct script use: which('runpf')
% Note: Matpower has the same script in two different folders. Therefore, 
% it is very important to locate the correct one using the above code.
%_________________________Uncoment_________________________________________
% Enables Q limits only for DC lines in MATPOWER 7.
% if qlim == 3
%     nG = size(gen, 1);
% 
%     % Each DC line is represented as two generators, at least one having an inf Pg bound
%     isDcLine = (gen(:, PMIN) == -inf) | (gen(:, PMAX) == inf);
% 
%     firstDcLine = find(isDcLine, 1);
%     if mod(nG-firstDcLine, 2) == 0
%         firstDcLine = firstDcLine - 1;
%     end
% 
%     % MATPOWER puts DC lines at the end of the generator list
%     isDcLine(firstDcLine:end) = true;
% 
%     dcLineIds = find(isDcLine);
%     mn = intersect(mn, dcLineIds);
%     mx = intersect(mx, dcLineIds);
%     infeas = union(mx', mn')'; % Update infeas to skip enforcing Q limits for non-DC-line generators
%     if isempty(infeas)
%         repeat = 0;
%     end
% end

%% Extension for MP-Core (MATPOWER 8 and later)
% NOTE: You need to modify mp.dme_gen.violated_q_lims from MATPOWER 8. 
% Enter the commented code below right after Line 210 in mp.dme_gen.violated_q_lims.
% To find the correct script use: which('mp.dme_gen')
% Note: Matpower has the same script in two different folders. Therefore, 
% it is very important to locate the correct one using the above code.
%_________________________Uncoment_________________________________________
% Enables Q limits only for DC lines in MATPOWER 8.
% if mpopt.pf.enforce_q_lims == 3
%     nG = height(gen);
%
%     % Each DC line is represented as two generators, at least one having an inf Pg bound
%     isDcLine = (gen.pg_lb == -inf) | (gen.pg_ub == inf);
%
%     firstDcLine = find(isDcLine, 1);
%     if mod(nG-firstDcLine, 2) == 0
%         firstDcLine = firstDcLine - 1;
%     end
%
%     % MATPOWER puts DC lines at the end of the generator list
%     isDcLine(firstDcLine:end) = true;
%
%     dcLineIds = gen.uid(isDcLine);
%     mn = intersect(mn, dcLineIds);
%     mx = intersect(mx, dcLineIds);
%     both = union(mx', mn')'; % Update both to skip enforcing Q limits for non-DC-line generators
% end
