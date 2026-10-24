function profile = branchImportanceProfile(branch,contBranchList,dnsMw,stageTotal,lineDNSList,lineFreList,simHours,zones)
% BRANCHIMPORTANCEPROFILE explains existing importance lists without ranking changes.
% Every row refers to profile.branch, the exact topology assessed. Ranks are
% positions in the supplied lists (NaN when absent, including zero scores).
% Mean DNS and further-trip percentage condition on this branch belonging to
% the initiating set; other initiating failures may also be present. Repeats
% count as separate simulations here, unlike distinct-scenario risk accounting.
% zones=[] means all zones. Propagation always concerns the whole network.

%% History of changes/modifications/upgrades
% When              % Who               % What
% 23.10.2026        B.Gjorgiev          Created (assisted by Codex, Astra 6.0)

    nBranch = size(branch,1);
    nSamples = sum(cellfun(@numel,contBranchList));
    if numel(dnsMw) ~= nSamples || numel(stageTotal) ~= numel(contBranchList)
        error('Cascades:BranchProfileAlignment', ...
            'Branch profiles require matching DNS, contingency and stage records.')
    end
    initiatingSamples = zeros(nBranch,1);
    dnsSum = zeros(nBranch,1);
    furtherTripSamples = zeros(nBranch,1);
    sample = 0;
    for h = 1:numel(contBranchList)
        initialSets = contBranchList{h};
        events = stageTotal(h).outage;
        if numel(events) ~= numel(initialSets)
            error('Cascades:BranchProfileAlignment', ...
                'Each contingency must have a matching cascade-stage record.')
        end
        for s = 1:numel(initialSets)
            sample = sample+1;
            initial = unique(initialSets{s}(:));
            stages = events{s};
            further = false;
            for k = 2:numel(stages)
                if any(~ismember(stages{k},initial)), further = true; break; end
            end
            initiatingSamples(initial) = initiatingSamples(initial)+1;
            dnsSum(initial) = dnsSum(initial)+dnsMw(sample);
            furtherTripSamples(initial) = furtherTripSamples(initial)+further;
        end
    end
    dnsRank = NaN(nBranch,1); tripRank = NaN(nBranch,1);
    dnsRank(lineDNSList(:,1)) = (1:size(lineDNSList,1))';
    tripRank(lineFreList(:,1)) = (1:size(lineFreList,1))';
    % Zero observations deliberately yield NaN, not an assertion of safety.
    meanDNS = dnsSum./initiatingSamples;
    furtherPct = 100*furtherTripSamples./initiatingSamples;
    profile.metrics = table((1:nBranch)',branch(:,1),branch(:,2),branch(:,11), ...
        dnsRank,tripRank,initiatingSamples,meanDNS,furtherPct, ...
        'VariableNames',{'BranchRow','FromBus','ToBus','Status','DNSRank', ...
        'TripRank','InitiatingSamples','MeanDNS_MW','FurtherTripPct'});
    profile.branch = branch;
    profile.simHours = simHours;
    profile.zones = zones;
    profile.sampleCount = nSamples;
end
