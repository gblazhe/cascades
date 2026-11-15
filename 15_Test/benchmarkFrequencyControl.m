function [summary,folder] = benchmarkFrequencyControl(folder,models)
% BENCHMARKFREQUENCYCONTROL Paired full IEEE118_RRE option 1/3 benchmarks.
% Each configuration runs the same 18,000 saved contingencies twice, in
% reversed order, after warm-up. Timings include runCFS result processing,
% but exclude input loading, pool startup, warm-up and result-file writing.
% Synthetic secondary/tertiary schedules use 20%/30% of each online unit's
% directional capability at its supplied hourly dispatch. No primary pool.
% Results remain in the returned temporary folder; selector copies are
% cleaned up. Production code, default selector and inputs are unchanged.
% 15.11.2026 B.Gjorgiev (assisted by Codex, Astra 6.0)
    if nargin < 1 || isempty(folder), folder = tempname; end
    if nargin < 2, models = {'AC','DC'}; end
    if ~isfolder(folder), mkdir(folder); end
    root = fileparts(fileparts(mfilename('fullpath')));
    oldPath = path; oldFolder = pwd; oldRng = rng;
    scratch = tempname; mkdir(scratch);
    cleanup = onCleanup(@() restore(oldPath,oldFolder,oldRng,scratch)); %#ok<NASGU>
    addpath(genpath(root)); cd(root); rng(20261115,'twister');
    [workspace,connection] = estabConn([],1);
    model = CascadesModule(workspace,connection,1,1);
    location = setPSpath('IEEE118_RRE',1);
    model.cp.fPath = location.fPath; model.cp.lfName = location.lfName;
    model.cp.nH = 18; model.cp.nC = 1000;
    model.cp.hourSel = 7; model.cp.contSel = 3;
    model.cp.selMethod = 0; model.cp.dispRe = 0; model.cp.parall = 2;
    model.cp.saveRef.HC = 0; model.cp.saveRef.DL = 0;
    model.cp.reservIn = 0; model.cp.combReservs = 0;
    model.cp.hidFail = 0; model.cp.branTripType = 0;
    model.cp.fcMethod = 1; model.cp.useResidualDNS = false;
    model.cp.legacyMatpower = 1; model.cp.oltc.enable = 0;
    evalc('[data,cp] = createDS(model,[],1);');
    cp.Ref = struct('dnsMw',[],'dnsNo',[],'nlf',[]); cp.comRef = {};
    assert(cp.nH==18 && cp.nC==1000,'Expected 18 hours x 1,000 events.');
    assert(~isempty(data.powerOutputDI),'This benchmark requires supplied dispatch.');
    online = data.genDI(:,8)>0 & data.genDI(:,9)>0;
    up = max(data.genDI(:,9)-data.powerOutputDI,0).*online;
    down = max(data.powerOutputDI-max(data.genDI(:,10),0),0).*online;
    data.reserves = struct('Rtwo_pos',.2*up,'Rthr_pos',.3*up, ...
        'Rtwo_neg',.2*down,'Rthr_neg',.3*down);
    source = fileread(fullfile(root,'02_CFS_model_AC_&_DC','Common','frequencyControl.m'));
    assert(numel(strfind(source,'reduceGenOption = 1;'))==1);
    for option = [1 3]
        optionFolder = fullfile(scratch,sprintf('option%d',option)); mkdir(optionFolder);
        code = strrep(source,'reduceGenOption = 1;',sprintf('reduceGenOption = %d;',option));
        fid = fopen(fullfile(optionFolder,'frequencyControl.m'),'w'); assert(fid>=0);
        fprintf(fid,'%s',code); fclose(fid);
    end
    pool = gcp('nocreate'); ownedPool = isempty(pool);
    if ownedPool, pool = parpool('Processes',8); end
    spmd, workerPath = path; end
    poolCleanup = onCleanup(@() restorePool(pool,ownedPool,workerPath)); %#ok<NASGU>
    environment = struct('matlab',version,'computer',computer, ...
        'workers',pool.NumWorkers,'created',char(datetime('now')), ...
        'schedule','Secondary 20%, tertiary 30% of directional capability', ...
        'timing','Warmed runCFS wall time including postprocessing');
    save(fullfile(folder,'inputs.mat'),'data','cp','source','environment','-v7.3');
    fprintf('IEEE118_RRE: %d buses, %d zones, %d events, %d workers.\n', ...
        size(data.bus,1),numel(unique(data.bus(:,11))),cp.nH*cp.nC,pool.NumWorkers);
    configurations = [1 0;3 0;1 1;3 1];
    summary = struct([]);
    for m = 1:numel(models)
        cp.symMod = models{m}; baseline = cell(4,1);
        for repetition = 1:2
            order = 1:4; if repetition==2, order = fliplr(order); end
            for k = order
                option = configurations(k,1); cp.reservIn = configurations(k,2);
                optionFolder = fullfile(scratch,sprintf('option%d',option));
                selectOption(optionFolder);
                spmd
                    selectOption(optionFolder);
                end
                warm = cp; warm.nC = 2; warm.minTailSamples = 1;
                warm.epRisk.minTailSamples = 1;
                for h = 1:cp.nH
                    warm.contBranchList{h} = cp.contBranchList{h}(1:2);
                    warm.contGenList{h} = cp.contGenList{h}(1:2);
                    warm.contGenListDer{h} = cp.contGenListDer{h}(:,1:2);
                end
                evalc('runCFS(data,warm,[]);');
                fprintf('BEGIN %s option %d scheduled %d repeat %d\n', ...
                    cp.symMod,option,cp.reservIn,repetition);
                lastwarn(''); started = tic;
                output = evalc('result = runCFS(data,cp,[]);');
                seconds = toc(started);
                [warningMessage,warningID] = lastwarn;
                assert(numel(result.dnsMw)==18000);
                assert(all(isfinite(result.dnsMw)) && all(result.dnsMw>=-1e-7));
                demand = repelem(sum(max(data.hourlyDemandBus(:,cp.simHours),0),1),cp.nC)';
                assert(all(result.dnsMw(:)<=demand+1e-5));
                needs = result.reserveResults.reserveNeeds;
                assert(result.reserveResults.available && all(isfinite(needs.ReserveMW)));
                assert(isequal(needs.ReserveMW(1:2),needs.ReserveMW(3:4)));
                outcome = struct('dnsMW',result.dnsMw(:),'reserveNeeds',needs, ...
                    'reserveUseMW',squeeze(sum(result.reserveResults.reserveUsedAll,1))', ...
                    'lineTripped',result.lineTripped,'dnsMetrics',result.dnsMetrics);
                if repetition==1
                    baseline{k} = outcome;
                else
                    assert(max(abs(outcome.dnsMW-baseline{k}.dnsMW))<1e-7,'Repeat DNS changed.');
                    assert(isequaln(outcome.reserveNeeds,baseline{k}.reserveNeeds),'Repeat needs changed.');
                    assert(max(abs(outcome.reserveUseMW-baseline{k}.reserveUseMW),[],'all')<1e-7);
                    assert(isequaln(outcome.lineTripped,baseline{k}.lineTripped),'Repeat trips changed.');
                end
                row = struct('model',cp.symMod,'option',option,'scheduled',cp.reservIn, ...
                    'repetition',repetition,'seconds',seconds,'cases',numel(outcome.dnsMW), ...
                    'meanDNS',mean(outcome.dnsMW),'cvar99',result.dnsMetrics.cvar.simulation, ...
                    'maxDNS',max(outcome.dnsMW),'lossCases',nnz(outcome.dnsMW>1e-6), ...
                    'requiredUpMW',needs.ReserveMW(1),'requiredDownMW',needs.ReserveMW(2), ...
                    'meanReserveUseMW',mean(outcome.reserveUseMW,1), ...
                    'warningCount',numel(regexp(output,'(?m)^Warning:','match')), ...
                    'lastWarning',warningMessage,'lastWarningID',warningID);
                summary = [summary;row]; %#ok<AGROW>
                tag = sprintf('%s_option%d_schedule%d_repeat%d',cp.symMod,option,cp.reservIn,repetition);
                save(fullfile(folder,[tag '.mat']),'outcome','row');
                fid = fopen(fullfile(folder,[tag '.log']),'w'); fprintf(fid,'%s',output); fclose(fid);
                fid = fopen(fullfile(folder,'summary.json'),'w');
                fprintf(fid,'%s',jsonencode(summary,PrettyPrint=true)); fclose(fid);
                fprintf('PASS %.2f s; mean DNS %.6f MW; CVaR99 %.6f MW; warnings %d\n', ...
                    seconds,row.meanDNS,row.cvar99,row.warningCount);
                clear result output
            end
        end
        for scheduled = 0:1
            a = baseline{1+2*scheduled}.dnsMW; b = baseline{2+2*scheduled}.dnsMW;
            fprintf('%s schedule %d option1-option3: %d changed cases, mean delta %.6f MW\n', ...
                cp.symMod,scheduled,nnz(abs(a-b)>1e-6),mean(a-b));
        end
    end
end

function selectOption(folder)
    addpath(folder,'-begin'); clear frequencyControl
    assert(strcmp(which('frequencyControl'),fullfile(folder,'frequencyControl.m')));
end

function restorePool(pool,owned,workerPath)
    if owned
        delete(pool);
    else
        spmd, restoreWorkerPath(workerPath); end
    end
end

function restoreWorkerPath(savedPath)
    path(savedPath); clear frequencyControl
end

function restore(savedPath,folder,state,scratch)
    clear frequencyControl
    cd(folder); path(savedPath); rng(state);
    if isfolder(scratch), rmdir(scratch,'s'); end
end
