function [systems,branches,maps,sources] = listEPShortlist( ...
    data,cp,results,currentRisk,settings,remainingBudget,filterReference)
% LISTEPSHORTLIST builds strategy 4 alternatives without changing strategies 0-3.
% Visit DNS/overload rankings round-robin. In CVaR recovery, visit the tail
% ranking first, then DNS/overload. Each proposal is a window of up to numNB
% ranked branches; the existing affordability rule keeps its funded prefix.
% epShortlistSize limits distinct alternatives, not circuits per alternative.

    width = 5;
    if isfield(cp,'epShortlistSize'), width = cp.epShortlistSize; end
    if ~isnumeric(width) || ~isreal(width) || ~isscalar(width) || ...
            ~isfinite(width) || width < 1 || width ~= fix(width)
        error('Cascades:InvalidEPShortlistSize', ...
            'cp.epShortlistSize must be a positive integer.')
    end
    if cp.contType ~= 1
        error('Cascades:ShortlistRequiresRetainedContingencies', ...
            'Strategy 4 requires cp.contType = 1 for matched candidate evaluations.')
    end
    lists = {results.lineDNSList,results.lineFreList};
    labels = {'DNS','overload'};
    if strcmp(settings.policy,'mean-cvar') && ...
            currentRisk.meanTargetMet && ~currentRisk.cvarTargetMet
        lists = [{listEPTailRanking(cp,results,size(data.branch,1),settings.cvarLevel)},lists];
        labels = [{'tail'},labels];
    end
    for i = 1:numel(lists)
        if isempty(lists{i}), lists{i} = zeros(0,2); end
        if isfield(cp,'candinterRem') && cp.candinterRem == 1
            [lists{i},~] = filterCrossBorderCandidates( ...
                filterReference,data.branch,lists{i},zeros(0,2));
        end
        % Repeated indices do not create distinct proposals.
        [~,first] = unique(lists{i}(:,1),'stable');
        lists{i} = lists{i}(first,:);
    end

    systems = {}; branches = {}; maps = {}; sources = {};
    signatures = {};
    for depth = 1:max(cellfun(@(list) size(list,1),lists))
        for i = 1:numel(lists)
            if depth > size(lists{i},1), continue, end
            [system,~,~,selected,~,~,map] = potentialSystem( ...
                data.branch,lists{i}(depth:end,:),zeros(0,2),cp.numNB,remainingBudget);
            if isempty(selected), continue, end
            % Identical parallel source rows can produce the same investment.
            % Keep different limits/probabilities distinct when applicable.
            signature = data.branch(selected,:);
            if isfield(data,'adjustedRating')
                signature = [signature data.adjustedRating(selected,:)]; %#ok<AGROW>
            end
            if isfield(cp,'bfpList') && ~isempty(cp.bfpList)
                signature = [signature cp.bfpList(selected,:)]; %#ok<AGROW>
            end
            signature = sortrows(signature);
            if any(cellfun(@(other) isequal(signature,other),signatures)), continue, end
            systems{end+1} = system; %#ok<AGROW>
            branches{end+1} = selected; %#ok<AGROW>
            maps{end+1} = map; %#ok<AGROW>
            sources{end+1} = labels{i}; %#ok<AGROW>
            signatures{end+1} = signature; %#ok<AGROW>
            if numel(systems) >= width, return, end
        end
    end
end
