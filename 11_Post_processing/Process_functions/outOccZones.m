function [ lineTrippedZ, idxLZ ] = outOccZones( data, ZONE, zones, ltLine )
% outOccZones gets the line outage occurrence at the selected zones

%% History of changes/modifications/upgrades
% When              % Who               % What
% 29.07.2026        B.Gjorgiev          Corrected single-hour contingency filtering

branch = data.branch;
% Remove the DNS of the buses not belonging at the selected zones
% idxLZ = ~(ismember(data.bus(data.branch(:,1),ZONE),zones) | ismember(data.bus(data.branch(:,2),ZONE),zones));
[~, idx1] = ismember(branch(:,1),data.bus(:,1));
[~, idx2] = ismember(branch(:,2),data.bus(:,1));
idxLZ = ~(ismember(data.bus(idx1,ZONE),zones) | ismember(data.bus(idx2,ZONE),zones));
if iscell(ltLine)
    ltLineZ = cell(length(ltLine),1);
    for i = 1 : length(ltLine)
        kl = cell2mat(ltLine(i));
        % Get lines that are interconnector between zones
        % Remove these lines from the record of failures
        kl(idxLZ,:) = 0;
        % Keep the updated record
        ltLineZ{i} = kl;
    end
    % The Line outage occurrence at the selected zones
    ltContZ = squeeze(sum(cat(3,ltLineZ{:}),1));
    lineTrippedZ = reshape(ltContZ,[],1);
else % single set of contingencies, single hour
    kl = ltLine;
    kl(idxLZ,:) = 0;
    lineTrippedZ = sum(kl);
end
end
