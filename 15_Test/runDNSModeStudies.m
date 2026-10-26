function folder = runDNSModeStudies(systemName,folder)
% RUNDNSMODESTUDIES Full 18,000-event paired runs on a supplied system.
% Run separately from the short regression suite. Outputs go to a temporary
% directory by default; input reference files are never overwritten.
% Example: runDNSModeStudies('IEEE118_RRE')
% Requires the named input system and MATPOWER. This is implementation
% validation, not evidence of sampling convergence or physical adequacy.
% WECC is tested in DC only: its supplied data are unsuitable for AC runs.
    root = fileparts(fileparts(mfilename('fullpath')));
    if nargin < 2, folder = tempname; end
    if ~isfolder(folder), mkdir(folder); end
    oldPath = path; oldFolder = pwd; oldRng = rng;
    finish = onCleanup(@() restore(oldPath,oldFolder,oldRng)); %#ok<NASGU>
    addpath(genpath(root)); cd(root); rng(20261025,'twister');
    [workspace,connection] = estabConn([],1);
    model = CascadesModule(workspace,connection,1,1);
    location = setPSpath(systemName,1);
    model.cp.fPath = location.fPath; model.cp.lfName = location.lfName;
    model.cp.nH = 18; model.cp.nC = 1000;
    model.cp.hourSel = 5; model.cp.contSel = 2;
    if isfile(fullfile(location.fPath,'refHC.mat'))
        model.cp.hourSel = 7; model.cp.contSel = 3;
    end
    model.cp.comRef = {}; model.cp.Ref = emptyRef;
    model.cp.selMethod = 0; model.cp.dispRe = 0;
    model.cp.saveRef.HC = 0; model.cp.saveRef.DL = 0;
    model.cp.reservIn = 0; model.cp.hidFail = 0; model.cp.branTripType = 0;
    model.cp.fcMethod = 1; model.cp.parall = 2; model.cp.useResidualDNS = false;
    model.cp.legacyMatpower = 1; model.cp.oltc.enable = 0;
    evalc('[data,cp] = createDS(model,[],1);');
    assert(cp.nH*cp.nC >= 18000,'Use complete study inputs, not a reduced sample.');
    if isempty(gcp('nocreate')), parpool('Processes',8); end
    save(fullfile(folder,'inputs.mat'),'data','cp','systemName','-v7.3');
    fprintf('SYSTEM %s: %d buses, %d branches, %d hours x %d events\n', ...
        systemName,size(data.bus,1),size(data.branch,1),cp.nH,cp.nC);
    summaries = struct([]);
    models = {'DC','AC'};
    if strcmpi(systemName,'WECC'), models = {'DC'}; end
    for modelType = models
        cp.symMod = modelType{1};
        for residual = [false true]
            cp.useResidualDNS = residual; cp.Ref = emptyRef;
            tag = [cp.symMod '_' dnsMode(cp)];
            fprintf('BEGIN %s %s %s\n',systemName,tag,char(datetime('now')));
            started = tic;
            output = evalc('result = runCFS(data,cp,[]);');
            seconds = toc(started);
            assert(numel(result.dnsMw) == cp.nH*cp.nC);
            assert(all(isfinite(result.dnsMw)) && all(result.dnsMw >= 0));
            assert(strcmp(result.dnsMode,dnsMode(cp)));
            assert(abs(result.dnsMetrics.mean.simulation-mean(result.dnsMw)) < 1e-7);
            if residual
                assert(all(result.dnsMw <= total.dnsMw+1e-6));
                assert(isequaln(result.lineTripped,total.lineTripped));
                assert(isequaln({result.stageTotal.outage},{total.stageTotal.outage}));
                assert(isequaln(result.reserveResults,total.reserveResults));
                changed = nnz(abs(result.dnsMw-total.dnsMw)>1e-6);
            else
                total = result; changed = 0;
            end
            save(fullfile(folder,[tag '.mat']),'result','cp','seconds','-v7.3');
            fid = fopen(fullfile(folder,[tag '.log']),'w'); fprintf(fid,'%s',output); fclose(fid);
            row = struct('system',systemName,'model',cp.symMod,'mode',dnsMode(cp), ...
                'events',numel(result.dnsMw),'seconds',seconds,'meanDNS',mean(result.dnsMw), ...
                'cvar',result.dnsMetrics.cvar.simulation,'changedEvents',changed, ...
                'zeroEvents',nnz(result.dnsMw==0));
            summaries = [summaries;row]; %#ok<AGROW>
            fprintf('PASS %s: %d events, mean %.6g, CVaR %.6g, changed %d, %.1f s\n', ...
                tag,row.events,row.meanDNS,row.cvar,changed,seconds);
            fid = fopen(fullfile(folder,'summary.json'),'w');
            fprintf(fid,'%s',jsonencode(summaries,PrettyPrint=true)); fclose(fid);
        end
    end
end

function ref = emptyRef
    ref = struct('dnsMw',[],'dnsNo',[],'nlf',[]);
end

function restore(savedPath,folder,state)
    cd(folder); path(savedPath); rng(state);
end
