function summary = runFrequencyControlStudies(systemNames)
% RUNFREQUENCYCONTROLSTUDIES Paired complete workflows for all three options.
% Uses supplied network data, existing zones, first/peak demand hours, fixed
% outages and logical synthetic schedules. WECC is DC only. This checks
% implementation, not statistical convergence or real reserve adequacy.
% Temporary selector copies and save/reload files are removed automatically.
% 14.11.2026 B.Gjorgiev (assisted by Codex, Astra 6.0)
% 15.11.2026 B.Gjorgiev Included market dispatch with existing charging
% (assisted by Codex, Astra 6.0)
    if nargin < 1, systemNames = {'IEEE39','Test_Fixture','IEEE118_RRE','WECC'}; end
    root = fileparts(fileparts(mfilename('fullpath')));
    oldPath = path; oldFolder = pwd; oldRng = rng;
    scratch = tempname; mkdir(scratch);
    cleanup = onCleanup(@() restore(oldPath,oldFolder,oldRng,scratch)); %#ok<NASGU>
    addpath(genpath(root)); cd(root); rng(20261114,'twister');
    source = fileread(fullfile(root,'02_CFS_model_AC_&_DC','Common','frequencyControl.m'));
    assert(numel(strfind(source,'reduceGenOption = 1;'))==1);
    rows = {};
    for s = 1:numel(systemNames)
        name = systemNames{s};
        [workspace,connection] = estabConn([],1);
        model = CascadesModule(workspace,connection,2,1);
        if strcmpi(name,'Test_Fixture')
            model.cp.fPath = fullfile(root,'15_Test','Fixtures','Test_Fixture');
        else
            location = setPSpath(name,1);
            model.cp.fPath = location.fPath;
        end
        model.cp.lfName = name;
        model.cp.simHours = 1; model.cp.contBranchList = {{[]}};
        model.cp.contGenList = {{[]}}; model.cp.contGenListDer = {{[];[]}};
        model.cp.selMethod = 0; model.cp.dispRe = 0; model.cp.parall = 0;
        model.cp.reservIn = 0; model.cp.combReservs = 0; model.cp.zoneCoeff = 10;
        model.cp.saveRef.HC = 0; model.cp.saveRef.DL = 0;
        model.cp.oltc.enable = 0; model.cp.hidFail = 0; model.cp.branTripType = 0;
        evalc('[data,cp] = createDS(model,[],1);');
        cp.Ref = struct('dnsMw',[],'dnsNo',[],'nlf',[]); cp.comRef = {};
        cp.useResidualDNS = false; cp.reserveCoverage = 99; cp.minTailSamples = 1;
        [~,peakHour] = max(sum(data.hourlyDemandBus,1));
        cp.simHours = unique([1 peakHour]); cp.nH = numel(cp.simHours);
        nl = size(data.branch,1); ng = size(data.genDI,1);
        if isempty(data.powerOutputDI)
            % Establish feasible test dispatches when the input supplies none.
            % The same dispatch is reused for every paired control option.
            data.powerOutputDI = zeros(ng,size(data.hourlyDemandBus,2));
            for hour = cp.simHours
                m = data; m.bus(:,3) = data.hourlyDemandBus(:,hour);
                if isfield(data,'hourlyDemandBusQ') && ~isempty(data.hourlyDemandBusQ)
                    m.bus(:,4) = data.hourlyDemandBusQ(:,hour);
                else
                    m.bus(:,4) = data.bus(:,4).*m.bus(:,3)./max(data.bus(:,3),1e-9);
                end
                opt = mpoption('verbose',0,'out.all',0,'exp.use_legacy_core',1);
                if strcmpi(name,'WECC')
                    m = rundcopf(m,opt); data.disMethod = 'DC';
                else
                    m = runopf(m,opt); data.disMethod = 'AC';
                end
                assert(m.success,'Study dispatch failed for %s at hour %d.',name,hour);
                data.powerOutputDI(:,hour) = m.gen(m.gen(:,26)==1,2);
            end
        end
        [~,unit] = max(max(data.powerOutputDI(:,cp.simHours),[],2));
        % Trip a load-bus connection set as well as dispersed line outages.
        [~,loadBus] = max(data.hourlyDemandBus(:,cp.simHours(1)));
        feeder = find(any(data.branch(:,1:2)==data.bus(loadBus,1),2));
        branches = {[],1,ceil(nl/2),nl,[1;ceil(nl/2)],[],feeder};
        generators = {[],[],[],[],[],unit,[]};
        cp.nC = numel(branches);
        cp.contBranchList = repmat({branches},1,cp.nH);
        cp.contGenList = repmat({generators},1,cp.nH);
        cp.contGenListDer = repmat({cell(2,cp.nC)},1,cp.nH);
        cp.rateType = repmat(6,1,cp.nH);
        nz = numel(unique(data.bus(:,11))); methods = 1;
        if nz > 1, methods = 1:3; end
        modes = {'DC','AC'}; if strcmpi(name,'WECC'), modes = {'DC'}; end
        fprintf('Testing %s: %d buses, %d zones, %d hours, %d events/hour.\n', ...
            name,size(data.bus,1),nz,cp.nH,cp.nC);
        for option = 1:3
            probe = strrep(source,'reduceGenOption = 1;',sprintf('reduceGenOption = %d;',option));
            % Verify which copy is actually called from the complete flow.
            probe = strrep(probe,sprintf('reduceGenOption = %d;',option), ...
                sprintf('reduceGenOption = %d; setappdata(0,''CascadesStudyOption'',reduceGenOption);',option));
            % Inspect every control action, including intermediate stages.
            % Existing pumping/charging may remain negative. Control must
            % neither create nor increase that consumption.
            checks = sprintf([ ...
                '    assert(all(mpcIsland.genDI(:,PG)>=min(Pdi,0)-1e-7));\n' ...
                '    assert(all(mpcIsland.genDI(:,PG)<=mpcIsland.genDI(:,PMAX)+1e-6));\n' ...
                '    assert(all(abs(mpcIsland.genDI(mpcIsland.genDI(:,8)<=0,PG))<1e-7));\n' ...
                '    assert(all(mpcIsland.genDI(:,29:32)>=-1e-7,''all''));\n']);
            probe = regexprep(probe,'(?m)^end(\r?\n\r?\n%% Reduce output)',[checks 'end$1'],'once');
            assert(contains(probe,'assert(all(mpcIsland.genDI(:,PG)>=min(Pdi,0)-1e-7))'));
            fid = fopen(fullfile(scratch,'frequencyControl.m'),'w'); assert(fid>=0);
            fprintf(fid,'%s',probe); fclose(fid);
            addpath(scratch,'-begin'); clear frequencyControl
            assert(strcmp(which('frequencyControl'),fullfile(scratch,'frequencyControl.m')));
            for mode = modes
                cp.symMod = mode{1};
                for method = methods
                    cp.fcMethod = method;
                    for scheduled = [false true]
                        cp.reservIn = scheduled;
                        if scheduled
                            up = max(data.genDI(:,9)-data.powerOutputDI,0);
                            down = max(data.powerOutputDI-max(data.genDI(:,10),0),0);
                            data.reserves = struct('Rtwo_pos',0.2*up,'Rthr_pos',0.3*up, ...
                                'Rtwo_neg',0.2*down,'Rthr_neg',0.3*down);
                        end
                        lastwarn('');
                        setappdata(0,'CascadesStudyOption',0);
                        evalc('result = runCFS(data,cp,[]);');
                        assert(getappdata(0,'CascadesStudyOption')==option,'Wrong controller copy used.');
                        [message,id] = lastwarn;
                        assert(isempty(message) && isempty(id),'Unexpected warning %s: %s',id,message);
                        assert(numel(result.dnsMw)==cp.nH*cp.nC);
                        assert(all(isfinite(result.dnsMw)) && all(result.dnsMw>=-1e-7));
                        demand = repelem(sum(max(data.hourlyDemandBus(:,cp.simHours),0),1),cp.nC)';
                        assert(all(result.dnsMw(:)<=demand+1e-5));
                        reserves = result.reserveResults;
                        assert(reserves.available && reserves.sampleCount==numel(demand));
                        needs = reserves.reserveNeeds.ReserveMW;
                        assert(all(isfinite(needs)) && all(needs>=0));
                        assert(isequal(needs(1:2),needs(3:4)));
                        assert(all(reserves.reserveNeeds.CoveragePct>=cp.reserveCoverage));
                        assert(isequal(size(reserves.reserveUsedAll),[ng 6 numel(demand)]));
                        assert(all(isfinite(reserves.reserveUsedAll),'all'));
                        if scheduled
                            % Peak product use cannot exceed its supplied
                            % capacity, even after withdrawal/reactivation.
                            for h = 1:cp.nH
                                hour = cp.simHours(h);
                                capacities = [data.reserves.Rtwo_pos(:,hour), ...
                                    data.reserves.Rtwo_neg(:,hour),data.reserves.Rthr_pos(:,hour), ...
                                    data.reserves.Rthr_neg(:,hour)];
                                cases = (h-1)*cp.nC+(1:cp.nC);
                                assert(all(reserves.reserveUsedAll(:,1:4,cases)<=capacities+1e-5,'all'));
                            end
                        end
                        % Independently select the sample maximum: fewer
                        % than 100 cases at 99% coverage requires every case.
                        events = reserves.balancingRecords.events;
                        peaks = cell2mat(cellfun(@(e) e.peakMW,events(:),'UniformOutput',false));
                        assert(max(abs(needs(1:2)-max(peaks(:,1:2),[],1)'))<1e-7);
                        save(fullfile(scratch,'result.mat'),'result');
                        loaded = load(fullfile(scratch,'result.mat'),'result');
                        assert(isequaln(loaded.result,result));
                        assert(isempty(evalc('PRINT(result,data,cp,0,2);')));
                        used = sum(reserves.reserveUsedAll,[1 3]);
                        rows(end+1,:) = {name,mode{1},option,method,scheduled,nz, ...
                            numel(demand),mean(result.dnsMw),max(result.dnsMw), ...
                            needs(1),needs(2),used(2),used(4)}; %#ok<AGROW>
                    end
                end
            end
            fprintf('  Option %d passed complete flows, reserve results and save/reload.\n',option);
        end
    end
    summary = cell2table(rows,'VariableNames',{'System','Model','Option','ControlMethod', ...
        'Scheduled','Zones','Cases','MeanDNS_MW','MaxDNS_MW','RequiredUpMW','RequiredDownMW', ...
        'SecondaryDownUseMW','TertiaryDownUseMW'});
end

function restore(oldPath,oldFolder,oldRng,scratch)
    clear frequencyControl
    if isappdata(0,'CascadesStudyOption'), rmappdata(0,'CascadesStudyOption'); end
    cd(oldFolder); path(oldPath); rng(oldRng); rmdir(scratch,'s');
end
