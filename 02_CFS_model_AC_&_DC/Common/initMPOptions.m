function mpopt = initMPOptions(legacyMatpower, enforceQLims)
% Create an options struct depending on MATPOWER version and the extension to support enforce_q_lims = 3 

%% History of changes/modifications/upgrades
% When              % Who               % What
% 01.04.2025        B. Akbari           Created
% 07.11.2025        B. Gjorgiev         Updated with instructions on how to
%                                       modify the MATPOWER code for Q limits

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
    supportsQLims3 = false;
    if legacyMatpower
        filePath = which('runpf'); % Get the full path of the function runpf
        if ~isempty(filePath)
            fileContent = fileread(filePath);
            if contains(fileContent, 'qlim == 3')
                supportsQLims3 = true;
            end
        end
    else
        filePath = which('mp.dme_gen'); % Get the full path of the function dme_gen
        if ~isempty(filePath)
            fileContent = fileread(filePath);
            if contains(fileContent, 'enforce_q_lims == 3')
                supportsQLims3 = true;
            end
        end
    end
    
    if ~supportsQLims3
        disp('NOTE: The installed MATPOWER does not support selective Q limits; enforceQLims is set to 0. ')
        disp('      Follow the instruction in initMPOptions.m function for enabling selective Q limits (check the commented code at the end).')
        enforceQLims = 0;
    end
end

%% Extension for MATPOWER 7 core
% NOTE: You need to modify runpf from MATPOWER 7.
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

%%  Extension for MATPOWER 8 core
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