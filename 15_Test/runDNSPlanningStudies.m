function folder = runDNSPlanningStudies(folder)
% RUNDNSPLANNINGSTUDIES Complete EP/calibration searches and selected-plan replay.
% Each candidate uses all 56 intact/N-1/N-2 events at all three load levels.
% Twelve iterations of twelve candidates are used for each optimizer run.
% Both DNS modes, both EP risk policies, GA/Jaya/NSGA-II and list strategies
% 0/4 are exercised. Unit costs and the added radial load are synthetic.
    root = fileparts(fileparts(mfilename('fullpath')));
    if nargin < 1, folder = tempname; end
    if ~isfolder(folder), mkdir(folder); end
    oldPath = path; oldFolder = pwd; oldRng = rng;
    finish = onCleanup(@() restore(oldPath,oldFolder,oldRng)); %#ok<NASGU>
    addpath(genpath(root)); cd(root);
    [data,base] = dnsStudyFixture;
    save(fullfile(folder,'inputs.mat'),'data','base');
    if isempty(gcp('nocreate')), parpool('Processes',4); end
    summaries = struct([]);
    for residual = [false true]
        cp = base; cp.useResidualDNS = residual;
        evalc('initial = runCFS(data,cp,[]);');
        cp.Ref = struct('dnsMw',initial.dnsMw,'dnsNo',initial.dnsNo, ...
            'nlf',initial.lineTripped,'Risk',initial.Risk, ...
            'dnsMode',dnsMode(cp),'numC',cp.nH*cp.nC, ...
            'zeroDNSOmitted',false,'zeroNLFOmitted',false);
        cp.selMethod = 1;
        for policy = {'distance','mean-cvar'}
            cp.epRiskPolicy = policy{1};
            % Recompute comparison statistics against the selected reference.
            evalc('initial = runCFS(data,cp,[]);');
            for method = {'list0','list4','GA','Jaya','NSGAII'}
                cp.parall = 3; cp.expMethod = 1;
                if startsWith(method{1},'list')
                    cp.parall = 0; cp.expMethod = 2;
                    cp.strategy = str2double(method{1}(end));
                else
                    cp.SOA = method{1};
                    cp.axTitle = {'DNS','Unit investment cost'};
                end
                tag = ['EP_' dnsMode(cp) '_' policy{1} '_' method{1}];
                file = fullfile(folder,[tag '.mat']); rng(20261025,'twister');
                fprintf('BEGIN %s %s\n',tag,char(datetime('now'))); started = tic;
                output = evalc('result = runEP(data,cp,initial,@fitFunEP,@randPopEP);');
                seconds = toc(started);
                assert(strcmp(result.dnsMode,dnsMode(cp)));
                assert(numel(result.dnsMw) == cp.nH*cp.nC);
                if cp.expMethod == 2
                    replayData = data; replayData.branch = result.branch;
                    replayData.adjustedRating = result.adjustedRating;
                    replayCp = cp; replayCp.contBranchList = result.contBranchList;
                    replayCp.bfpList = result.bfpList;
                    assert(result.costEP <= cp.budget+1e-9);
                else
                    if strcmp(cp.SOA,'NSGAII')
                        plan = result.popND(result.posBCS(1),:);
                    else
                        plan = result.bestSolution;
                    end
                    [replayData,replayCp] = updateDataPop(data,cp,plan,1);
                end
                replayCp.parall = 0;
                evalc('replay = runCFS(replayData,replayCp,[]);');
                assert(max(abs(replay.dnsMw-result.dnsMw)) < 1e-7);
                assert(isequal(replay.lineTripped,result.lineTripped));
                if strcmp(policy{1},'mean-cvar')
                    risk = evaluateEPRisk(cp,replay,epRiskSettings(cp));
                    assert(abs(result.epRisk.mean.simulation-risk.mean.simulation)<1e-7);
                    assert(abs(result.epRisk.cvar.simulation-risk.cvar.simulation)<1e-7);
                end
                save(file,'result','replay','cp','seconds');
                writeLog(folder,tag,output);
                summaries = record(summaries,tag,result,cp,seconds,folder);
            end
        end
        cp.selMethod = 2; cp.calPar = 1; cp.bounds = [.9 1.4]; cp.btrb = cp.bounds;
        cp.parall = 3; cp.axTitle = {'DNS discrepancy','Outage discrepancy'};
        for method = {'GA','Jaya','NSGAII'}
            cp.SOA = method{1}; tag = ['MC_' dnsMode(cp) '_' cp.SOA];
            rng(20261025,'twister'); fprintf('BEGIN %s %s\n',tag,char(datetime('now'))); started = tic;
            output = evalc('result = runMC(data,cp,[],@fitFunMC,@randPopMC);');
            seconds = toc(started);
            if strcmp(cp.SOA,'NSGAII'), plan = result.BCS(1,:); else, plan = result.bestSolution; end
            [replayData,replayCp] = updateDataPop(data,cp,plan,1); replayCp.parall = 0;
            evalc('replay = runCFS(replayData,replayCp,[]);');
            assert(strcmp(result.dnsMode,dnsMode(cp)));
            assert(max(abs(replay.dnsMw-result.dnsMw))<1e-7);
            assert(max(abs(replay.disDiff-result.disDiff))<1e-7);
            save(fullfile(folder,[tag '.mat']),'result','replay','cp','seconds');
            writeLog(folder,tag,output);
            summaries = record(summaries,tag,result,cp,seconds,folder);
        end
    end
end

function summaries = record(summaries,tag,result,cp,seconds,folder)
    iterations = cp.niter; population = cp.popsize;
    if startsWith(tag,'EP_') && cp.expMethod == 2
        iterations = size(result.showBran,1); % fixture adds one circuit per step
        population = 0; % list searches do not use an optimizer population
    end
    row = struct('run',tag,'eventsPerCandidate',cp.nH*cp.nC, ...
        'iterations',iterations,'population',population,'seconds',seconds, ...
        'meanDNS',mean(result.dnsMw),'cvar',result.dnsMetrics.cvar.simulation, ...
        'selectedPlanReplayPassed',true);
    summaries = [summaries;row];
    fid = fopen(fullfile(folder,'summary.json'),'w');
    fprintf(fid,'%s',jsonencode(summaries,PrettyPrint=true)); fclose(fid);
    fprintf('PASS %s: mean %.6g, CVaR %.6g, %.1f s\n',tag,row.meanDNS,row.cvar,seconds);
end

function writeLog(folder,tag,output)
    fid = fopen(fullfile(folder,[tag '.log']),'w'); fprintf(fid,'%s',output); fclose(fid);
end

function restore(savedPath,folder,state)
    cd(folder); path(savedPath); rng(state);
end
