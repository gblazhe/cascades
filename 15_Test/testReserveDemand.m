function tests = testReserveDemand
% Independently specified balancing balances and empirical coverage checks.
    tests = functiontests(localfunctions);
end
function setupOnce(t)
    root=fileparts(fileparts(mfilename('fullpath')));
    old=path; addTeardown(t,@() path(old));
    addpath(fullfile(root,'02_CFS_model_AC_&_DC','Common'));
    addpath(fullfile(root,'11_Post_processing','Risk_vulnerability_resilience'));
end
function testShortfallAndRepeatedAction(t)
    m=network([0;100],[0;0]); state=initReserveDemand(m);
    obs=reserveObservation(m,0,100); out=m; out.gen(1,2)=60; out.bus(2,3)=60;
    state=recordReserveDemand(state,m,out,obs,1,0);
    verifyEqual(t,sum(state.current),[100 0 60 0 40 0]);
    % The next action sees a balanced, already-shed system: still 100, not 160.
    obs=reserveObservation(out,0,0);
    state=recordReserveDemand(state,out,out,obs,2,0);
    verifyEqual(t,sum(state.current),[100 0 60 0 40 0]);
    % Stopping a 20 MW pump remains an upward response on the next stage.
    m=network([0;0],[-20;0]); out=m; out.gen(1,2)=0;
    state=recordReserveDemand(initReserveDemand(m),m,out,reserveObservation(m,0,20),1,0);
    state=recordReserveDemand(state,out,out,reserveObservation(out,0,0),2,0);
    verifyEqual(t,sum(state.current),[20 0 20 0 0 0]);
end
function testSplitFollowsGeneratorAndLoadLocations(t)
    m=network([0;100],[0;0]); state=initReserveDemand(m);
    out=m; out.gen(1,2)=60; out.bus(2,3)=60;
    state=recordReserveDemand(state,m,out,reserveObservation(m,0,100),1,0);
    % Split: first island has the activated 60 MW, second retains 40 MW shed.
    for k=1:2
        a=out; a.bus=a.bus(k,:); a.gen=a.gen(k,:);
        obs=reserveObservation(a,0,a.bus(3)-a.gen(2));
        state=recordReserveDemand(state,a,a,obs,2,0);
    end
    verifyEqual(t,state.records(end-1,6:11),[0 0 60 0 0 0]);
    verifyEqual(t,state.records(end,6:11),[100 0 0 0 100 0]);
end
function testAssistanceTransferredOnce(t)
    m=network([20;0],[0;0]); m.bus(:,11)=[1;2];
    state=initReserveDemand(m); obs=reserveObservation(m,[1;2],[20;0]);
    obs.transfer=[15;-15]; out=m; out.gen(:,2)=[5;15];
    state=recordReserveDemand(state,m,out,obs,1,0);
    verifyEqual(t,sum(state.current),[20 0 20 0 0 0]);
    verifyEqual(t,state.records(:,6),[5;15]);
end
function testDownwardAndBlackout(t)
    m=network([0;20],[60;0]); state=initReserveDemand(m);
    out=m; out.gen(1,2)=20;
    state=recordReserveDemand(state,m,out,reserveObservation(m,0,-40),1,0);
    verifyEqual(t,sum(state.current),[0 40 0 40 0 0]);
    m=network([0;100],[0;0]); out=m; out.bus(:,3)=0;
    state=recordReserveDemand(initReserveDemand(m),m,out,reserveObservation(m,0,100),1,1);
    verifyEqual(t,sum(state.current),[100 0 0 0 100 0]);
end
function testCoverageReferenceAndInvalid(t)
    e=struct('available',true,'peakMW',zeros(1,6),'records',zeros(0,11));
    events=repmat({e},1,100); events{100}.peakMW(1)=100;
    r=computeReserveDemand(events,99,[40 NaN]);
    verifyEqual(t,r.requiredMW,[0 0]); verifyEqual(t,r.actualCoveragePct,[99 100]);
    verifyEqual(t,r.withReferenceMW,[40 NaN]);
    events{100}.peakMW(1)=NaN;
    verifyWarningFree(t,@() computeReserveDemand(events));
    r=computeReserveDemand(events); verifyFalse(t,r.available);
end
function m=network(load,gen)
    m.bus=zeros(2,13); m.bus(:,1)=[10;20]; m.bus(:,3)=load; m.bus(:,11)=1;
    m.gen=zeros(2,35); m.gen(:,1)=[10;20]; m.gen(:,2)=gen;
end
