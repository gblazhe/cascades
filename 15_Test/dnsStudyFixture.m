function [data,cp] = dnsStudyFixture
% DNSSTUDYFIXTURE case9 plus a 20 MW radial load, three operating conditions.
% All single and double branch outages, plus the intact network, are used.
% Added load, ratings and unit investment costs are validation inputs only.
% 27.11.2026 B.Gjorgiev: fixed fixture DNS units to MW (assisted by Codex, Astra 6.0)
    data = MPTool.ensureBranchColumns(loadcase('case9'));
    data.bus(end+1,:) = data.bus(9,:);
    data.bus(end,[1 2 3 4]) = [10 1 20 0];
    data.branch(end+1,:) = data.branch(1,:);
    data.branch(end,1:13) = [9 10 0 .02 0 50 50 50 0 0 1 -360 360];
    data.branch(:,22:23) = 1;
    data.gen(:,35) = 0; data.gen(:,26) = 1; data.gen(:,27:28) = 100;
    options = mpoption('verbose',0,'out.all',0,'exp.use_legacy_core',1);
    demand = data.bus(:,3:4);
    for hour = 1:3
        scale = .6+.2*hour;
        mpc = data; mpc.bus(:,3:4) = scale*demand;
        mpc.gen(:,2) = scale*data.gen(:,2);
        mpc = MPTool.runDcPF(mpc,options); assert(mpc.success);
        data.hourlyDemandBus(:,hour) = mpc.bus(:,3);
        data.hourlyDemandBusQ(:,hour) = mpc.bus(:,4);
        data.powerOutputDI(:,hour) = mpc.gen(:,2);
    end
    data.powerOutputND = []; data.reserves = []; data.disMethod = 'DC';
    data.adjustedRating = data.branch; data.genDI = data.gen;
    data.genND = zeros(0,35); data.branchCand = zeros(0,size(data.branch,2));
    data.UFLStable = [1 1.5 .9;1.5 2 .8;2 2.5 .7];
    data.restorationTime = typicalValues.restorationTime;
    original = pwd;
    restore = onCleanup(@() cd(original));
    cd(fileparts(fileparts(mfilename('fullpath'))));
    cp = configStandAlone(1);
    clear restore
    cp.selMethod = 0; cp.symMod = 'DC'; cp.dispRe = 0; cp.parall = 0;
    cp.dnsResType = 2;
    cp.legacyMatpower = 1; cp.oltc.enable = 0; cp.reservIn = 0;
    cp.fcMethod = 1; cp.ocMethod = 1; cp.hidFail = 0; cp.branTripType = 0;
    cp.btr = 1; cp.btrOPF = 0; cp.rateType = [6 6 6];
    cp.nH = 3; cp.simHours = 1:3; cp.zones = 1; cp.zoneRes = 1;
    cp.contType = 1; cp.contSel = 1; cp.contBranchSel = 1;
    cp.contGenSel = 0; cp.contGenSelDer = 0; cp.contGeog = 0;
    cp.failBranchParams = []; cp.failGenParams = [];
    pairs = nchoosek(1:size(data.branch,1),2);
    events = [{[]} num2cell(1:size(data.branch,1)) num2cell(pairs',1)];
    cp.nC = numel(events);
    cp.contBranchList = repmat({events},1,cp.nH);
    cp.contGenList = repmat({cell(1,cp.nC)},1,cp.nH);
    cp.contGenListDer = repmat({cell(2,cp.nC)},1,cp.nH);
    cp.bfpList = .001*ones(size(data.branch,1),1);
    cp.gfpList = zeros(size(data.gen,1),1); cp.gdpList = cp.gfpList;
    cp.saveRef.HC = 0; cp.saveRef.DL = 0;
    cp.Ref = struct('dnsMw',[],'dnsNo',[],'nlf',[]);
    cp.expType = 1; cp.candNum = size(data.branch,1);
    cp.maxConnect = 2; cp.maxLines = 1; cp.budget = 2;
    cp.bounds = repmat([0 cp.maxLines],cp.candNum,1);
    cp.numNB = 1; cp.noUpgs = []; cp.candinterRem = 0;
    cp.epShortlistSize = 5;
    cp.penFactor1 = 10; cp.penFactor2 = 1;
    cp.niter = 12; cp.popsize = 12;
    cp.cvarLevel = .95;
    cp.epRisk = struct('meanTolerance',0,'cvarTolerance',0,'minTailSamples',5);
end
