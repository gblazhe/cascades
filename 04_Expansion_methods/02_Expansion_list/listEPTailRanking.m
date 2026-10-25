function ranking = listEPTailRanking(cp,results,nBranch,cvarLevel)
% LISTEPTAILRANKING attributes upper-tail DNS to its initiating branches.
% This proposes investments, not their benefits. Event order is hour-major,
% as in processCFSresults. Joint outages attribute DNS to each initiating
% branch. Fractional tail-boundary mass is shared equally across tied events.

    if cp.dnsResType == 1, dns = results.dnsNo; else, dns = results.dnsMw; end
    metrics = dnsDistributionMetrics([],dns,cvarLevel);
    dns = max(0,dns(:));
    events = cell(0,1);
    for hour = 1:numel(cp.contBranchList)
        events = [events; cp.contBranchList{hour}(:)]; %#ok<AGROW>
    end
    if numel(events) ~= numel(dns)
        error('Cascades:EPTailEventAlignment', ...
            'Tail proposals require one DNS outcome per retained contingency, in the same order.')
    end
    ranking = zeros(0,2);
    if isempty(dns), return, end

    sortedDNS = sort(dns,'descend');
    tailMass = metrics.tailMassSimulation;
    boundary = sortedDNS(ceil(tailMass));
    weights = double(dns > boundary);
    tied = dns == boundary;
    weights(tied) = (tailMass-sum(weights))/nnz(tied);
    scores = zeros(nBranch,1);
    for event = find(weights > 0 & dns > 0)'
        branches = unique(events{event}(:));
        if any(~isfinite(branches) | branches < 1 | branches > nBranch | branches ~= fix(branches))
            error('Cascades:InvalidContingencyBranchIndex', ...
                'A tail contingency must identify branches in the currently assessed topology.')
        end
        scores(branches) = scores(branches)+weights(event)*dns(event);
    end
    rows = find(scores > 0);
    ranking = sortrows([rows scores(rows)],[-2 1]);
end
