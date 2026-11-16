function summary = runWorkflowStudies(systemNames,folder,models,controlMethods)
% RUNWORKFLOWSTUDIES Exercise preparation, cascades and results on real grids.
% Three load levels, 18 sampled events and six diagnostic events per hour.
% Uses the supplied dispatch when present and normal OPF/recovery otherwise.
% Both DNS definitions and all applicable control methods are compared.
% Optional models/controlMethods restrict expensive studies explicitly.
% These are implementation checks, not a converged risk or adequacy study.
% Output is retained in folder (a system temporary folder by default).
% 16.11.2026 B.Gjorgiev (assisted by Codex, Astra 6.0)
    if nargin < 1, systemNames = {'IEEE24','IEEE300','PEGASE','WECC'}; end
    if nargin < 2, folder = tempname; end
    if nargin < 3, models = {'DC','AC'}; end
    if nargin < 4, controlMethods = []; end
    if ~isfolder(folder), mkdir(folder); end
    root = fileparts(fileparts(mfilename('fullpath')));
    oldPath = path; oldFolder = pwd; oldRng = rng;
    cleanup = onCleanup(@() restore(oldPath,oldFolder,oldRng)); %#ok<NASGU>
    addpath(genpath(root)); cd(root);
    summary = struct([]);
    for s = 1:numel(systemNames)
        name = systemNames{s};
        [workspace,connection] = estabConn([],1);
        model = CascadesModule(workspace,connection,1,1);
        location = setPSpath(name,1);
        model.cp.fPath = location.fPath; model.cp.lfName = location.lfName;
        model.cp.nH = 3; model.cp.nC = 18;
        model.cp.hourSel = 1; model.cp.contSel = 2;
        model.cp.selMethod = 0; model.cp.dispRe = 0; model.cp.parall = 0;
        model.cp.reservIn = 0; model.cp.zoneCoeff = 10;
        model.cp.saveRef.HC = 0; model.cp.saveRef.DL = 0;
        model.cp.hidFail = 0; model.cp.branTripType = 0;
        model.cp.oltc.enable = 0; model.cp.symMod = models{1};
        model.cp.contGenSel = 1; model.cp.contGenSelDer = 1;
        model.cp.Ref = struct('dnsMw',[],'dnsNo',[],'nlf',[]);
        rng(20261116,'twister');
        output = evalc('[data,cp] = createDS(model,[],1);');
        writeLog(folder,[name '_loading'],output);
        % Exercise different loading conditions using the generated event lists.
        [~,hours] = sort(sum(max(data.hourlyDemandBus,0),1));
        cp.simHours = hours([1 ceil(numel(hours)/2) end]);
        cp.nH = 3; cp.rateType = [6 6 6]; cp.zoneRes = 1;
        cp.zones = unique(data.bus(:,11)); cp.legacyMatpower = 1;
        cp.minTailSamples = 1; cp.reserveCoverage = 99;
        [cp,isolatedBus] = diagnosticEvents(data,cp);
        save(fullfile(folder,[name '_inputs.mat']),'data','cp','-v7.3');
        methods = 1;
        if numel(unique(data.bus(:,11))) > 1, methods = 1:3; end
        if ~isempty(controlMethods), methods = intersect(methods,controlMethods); end
        selectedModels = models;
        if strcmpi(name,'WECC'), selectedModels = {'DC'}; end
        for mode = selectedModels
            cp.symMod = mode{1};
            for method = methods
                cp.fcMethod = method; cp.ocMethod = 1;
                for residual = [false true]
                    cp.useResidualDNS = residual;
                    tag = sprintf('%s_%s_fc%d_%s',name,cp.symMod,method,dnsMode(cp));
                    fprintf('BEGIN %s\n',tag);
                    row = struct('run',tag,'grid',name,'buses',size(data.bus,1), ...
                        'cases',cp.nH*cp.nC,'passed',false,'meanDNS',NaN, ...
                        'intactDNS',[],'maxStageGap',NaN,'error','');
                    try
                        output = evalc('result = runCFS(data,cp,[]);');
                        writeLog(folder,tag,output);
                        save(fullfile(folder,[tag '.mat']),'result','cp','-v7.3');
                        row.meanDNS = mean(result.dnsMw);
                        row.intactDNS = result.dnsMw(1:cp.nC:end)';
                        row.maxStageGap = checkResults(result,data,cp,isolatedBus);
                        if residual
                            assert(all(result.dnsMw<=total.dnsMw+1e-6));
                            assert(isequaln(result.lineTripped,total.lineTripped));
                            assert(isequaln({result.stageTotal.outage},{total.stageTotal.outage}));
                            assert(isequaln(result.reserveResults,total.reserveResults));
                        else
                            total = result;
                        end
                        saved = load(fullfile(folder,[tag '.mat']),'result');
                        assert(isequaln(saved.result,result));
                        row.passed = true;
                    catch problem
                        row.error = getReport(problem,'extended','hyperlinks','off');
                    end
                    summary = [summary;row]; %#ok<AGROW>
                    fid = fopen(fullfile(folder,'summary.json'),'w'); assert(fid>=0);
                    fprintf(fid,'%s',jsonencode(summary,PrettyPrint=true)); fclose(fid);
                    fprintf('END %s passed=%d meanDNS=%.6g stageGap=%.3g\n', ...
                        tag,row.passed,row.meanDNS,row.maxStageGap);
                    if ~row.passed, fprintf('%s\n',row.error); end
                end
            end
        end
    end
    assert(all([summary.passed]),'Cascades:WorkflowStudiesFailed', ...
        'One or more workflow checks failed; inspect the retained summary.');
end

function [cp,loadBus] = diagnosticEvents(data,cp)
    online = find(data.gen(:,8)>0 & data.gen(:,9)>0);
    [~,largest] = max(data.gen(online,9)); unit = online(largest);
    loadBuses = find(~ismember(data.bus(:,1),data.gen(data.gen(:,8)>0,1)));
    [~,largest] = max(data.hourlyDemandBus(loadBuses,cp.simHours(end)));
    loadBus = loadBuses(largest);
    feeder = find(any(data.branch(:,1:2)==data.bus(loadBus,1),2) & data.branch(:,11)>0);
    active = find(data.branch(:,11)>0);
    pair = active([1 ceil(numel(active)/2)]);
    % Intact, N-1, N-2, generator loss, generator derating and a load cut.
    branches = {[],active(1),pair,[],[],feeder};
    generators = {[],[],[],unit,[],[]};
    deratings = cell(2,6); deratings(:,5) = {unit;0.5};
    for h = 1:cp.nH
        cp.contBranchList{h} = [branches cp.contBranchList{h}];
        cp.contGenList{h} = [generators cp.contGenList{h}];
        cp.contGenListDer{h} = [deratings cp.contGenListDer{h}];
    end
    cp.nC = cp.nC+6;
end

function gap = checkResults(result,data,cp,isolatedBus)
    tolerance = 1e-5;
    count = cp.nH*cp.nC;
    load = kron(max(data.hourlyDemandBus(:,cp.simHours),0),ones(1,cp.nC));
    assert(strcmp(result.dnsMode,dnsMode(cp)));
    assert(numel(result.dnsMw)==count && all(isfinite(result.dnsMw)));
    assert(all(isfinite(result.dnsBusConMw),'all'));
    assert(all(result.dnsBusConMw>=-tolerance,'all'));
    assert(all(result.dnsBusConMw<=load+tolerance,'all'));
    assert(max(abs(sum(result.dnsBusConMw,1)'-result.dnsMw(:)))<tolerance);
    assert(max(abs(result.dnsNo(:)-result.dnsMw(:)./sum(load,1)'))<tolerance);
    assert(abs(result.dnsMetrics.mean.simulation-mean(result.dnsMw))<tolerance);
    if ~cp.useResidualDNS
        % All supply branches to this load-only bus are explicitly cut.
        assert(max(abs(result.dnsBusConMw(isolatedBus,6:cp.nC:end) ...
            -load(isolatedBus,6:cp.nC:end)))<tolerance);
    end
    gap = 0;
    for h = 1:cp.nH
        for event = 1:cp.nC
            stages = result.stageTotal(h).dnsBusStage{event};
            final = zeros(size(data.bus,1),1);
            previous = final;
            for stage = 1:numel(stages)
                if isempty(stages{stage}), continue, end
                assert(all(stages{stage}>=previous-tolerance), ...
                    'Cumulative bus DNS decreased between cascade stages.');
                previous = stages{stage};
            end
            if ~isempty(stages) && ~isempty(stages{end}), final = stages{end}; end
            gap = max(gap,max(abs(final-result.dnsBusConMw(:,(h-1)*cp.nC+event))));
        end
    end
    assert(gap<tolerance,'Final stage and reported bus losses differ.');
    reserve = result.reserveResults;
    assert(reserve.available && reserve.sampleCount==count);
    assert(all(isfinite(reserve.reserveUsedAll),'all'));
    assert(all(reserve.reserveUsedAll>=-tolerance,'all'));
    events = reserve.balancingRecords.events;
    peaks = cell2mat(cellfun(@(e) e.peakMW,events(:),'UniformOutput',false));
    ordered = sort(peaks(:,1:2),1);
    expected = ordered(ceil(cp.reserveCoverage/100*count),:);
    assert(max(abs(reserve.reserveNeeds.ReserveMW-expected([1 2 1 2])'))<tolerance);
end

function writeLog(folder,tag,output)
    fid = fopen(fullfile(folder,[tag '.log']),'w'); assert(fid>=0);
    fprintf(fid,'%s',output); fclose(fid);
end

function restore(oldPath,oldFolder,oldRng)
    cd(oldFolder); path(oldPath); rng(oldRng);
end
