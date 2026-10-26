function folder = runDNSFullEPStudy(data,cp,folder)
% RUNDNSFULLEPSTUDY Complete strategy-4 searches with full supplied events.
% Both modes use the same input network, events and 1.3-rating reference.
% No input files are overwritten. Selected plans are independently replayed.
    root = fileparts(fileparts(mfilename('fullpath')));
    if nargin < 3, folder = tempname; end
    if ~isfolder(folder), mkdir(folder); end
    oldPath = path; oldFolder = pwd; oldRng = rng;
    finish = onCleanup(@() restore(oldPath,oldFolder,oldRng)); %#ok<NASGU>
    addpath(genpath(root)); cd(root);
    assert(cp.nH*cp.nC >= 18000,'This study requires complete large-run inputs.');
    cp.selMethod = 1; cp.expMethod = 2; cp.strategy = 4;
    cp.contType = 1; cp.dispRe = 0; cp.saveRef.HC = 0; cp.saveRef.DL = 0;
    cp.epRiskPolicy = 'mean-cvar'; cp.cvarLevel = .99;
    cp.budget = 0; cp.noUpgs = []; cp.numNB = 1; cp.parall = 2;
    if isempty(gcp('nocreate')), parpool('Processes',8); end
    save(fullfile(folder,'inputs.mat'),'data','cp','-v7.3');
    referenceData = data;
    referenceData.adjustedRating(:,6:8) = 1.3*data.adjustedRating(:,6:8);
    summaries = struct([]);
    initial = []; reference = [];
    for residual = [false true]
        cp.useResidualDNS = residual; cp.Ref = struct('dnsMw',[],'dnsNo',[],'nlf',[]);
        tag = dnsMode(cp); rng(20261025,'twister');
        fprintf('BEGIN full EP %s: reference and initial network %s\n',tag,char(datetime('now')));
        evalc('reference = runCFS(referenceData,cp,[]);');
        cp.Ref = setRef(cp,reference);
        evalc('initial = runCFS(data,cp,[]);');
        save(fullfile(folder,[tag '_baseline.mat']),'initial','reference','cp','-v7.3');
        fprintf('SEARCH full EP %s %s\n',tag,char(datetime('now'))); started = tic;
        result = runEP(data,cp,initial,@fitFunEP,@randPopEP);
        seconds = toc(started);
        replayData = data; replayData.branch = result.branch;
        replayData.adjustedRating = result.adjustedRating;
        replayCp = cp; replayCp.contBranchList = result.contBranchList;
        replayCp.bfpList = result.bfpList;
        evalc('replay = runCFS(replayData,replayCp,[]);');
        assert(strcmp(result.dnsMode,tag));
        selected = result;
        if isempty(result.dnsMw), selected = initial; end % no expansion needed
        assert(numel(selected.dnsMw) == cp.nH*cp.nC);
        assert(max(abs(replay.dnsMw-selected.dnsMw)) < 1e-7);
        assert(isequal(replay.lineTripped,selected.lineTripped));
        risk = evaluateEPRisk(replayCp,replay,epRiskSettings(replayCp));
        assert(abs(result.epRisk.mean.simulation-risk.mean.simulation) < 1e-7);
        assert(abs(result.epRisk.cvar.simulation-risk.cvar.simulation) < 1e-7);
        save(fullfile(folder,[tag '_final.mat']),'result','replay','cp','seconds','-v7.3');
        row = struct('mode',tag,'eventsPerCandidate',cp.nH*cp.nC, ...
            'iterations',numel(result.epIterations),'additions',size(result.showBran,1), ...
            'corridors',result.showBran(:,1:2),'seconds',seconds, ...
            'meanDNS',mean(selected.dnsMw),'cvar',risk.cvar.simulation, ...
            'targetMet',risk.targetMet,'stopReason',result.epStatus.stopReason, ...
            'selectedPlanReplayPassed',true);
        summaries = [summaries;row]; %#ok<AGROW>
        fid = fopen(fullfile(folder,'summary.json'),'w');
        fprintf(fid,'%s',jsonencode(summaries,PrettyPrint=true)); fclose(fid);
        fprintf('PASS full EP %s: %d additions, mean %.6g, CVaR %.6g, target %d\n', ...
            tag,row.additions,row.meanDNS,row.cvar,row.targetMet);
    end
end

function restore(savedPath,folder,state)
    cd(folder); path(savedPath); rng(state);
end
