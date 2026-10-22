function [ mpcIsland, cancLosses ] = fixSlack( mpcIsland, PG, PD, PF, PT, PMAX, GEN_BUS, BUS_TYPE, BUS_I, DIS )
% FIXSLACK performs two modifications:
% (1) sets and losses identifier to 1, i.e. if unrealistic power flows or
% output occur
% (2) fixes the slack bus output if unrealistic values occur
% This procedure is important because in some cases when islands are formed, 
% the PF results in unrealistic values for the slack bus. Therefore, here 
% we perform a correction, after which the UFLS and AFC are performed

% Inputs:
% mpcIsland         the mpc data structure of the current island
% the rest          mpc structure column identifiers

% Outputs:          
% mpcIsland         the updated mpc data structure of the current island 
% cancLosses        the losses cancellation type        

%% History of changes/modifications/upgrades
% When              % Who               % What
% 00.00.2018        B. Gjorgiev         Created
% 22.10.2026        B. Gjorgiev         Used converter-aware losses for the slack check (assisted by Codex, Astra 6.0)

%% Initiate
    % Find slack bus
    slackGen = find(mpcIsland.gen(:,GEN_BUS)==mpcIsland.bus(mpcIsland.bus(:,BUS_TYPE)==3,BUS_I),1);
    
    % Remove losses if higher than 10% of the total demand
    if calLoss(mpcIsland, PD, PF, PT, 0) > 0.1*sum(mpcIsland.bus(:,PD))
        cancLosses = 1;
    else
        cancLosses = 0;
    end
    
    % Correct slack bus output 
    if  mpcIsland.gen(slackGen,PG) > mpcIsland.gen(slackGen,PMAX)
        mpcIsland.gen(slackGen,PG) = mpcIsland.gen(slackGen,PMAX);
    elseif mpcIsland.gen(slackGen,PG) < 0
        mpcIsland.gen(slackGen,PG) = 0;
    end

    % Update the dispatchable and non-dispatchable fields
    mpcIsland.genDI = mpcIsland.gen(mpcIsland.gen(:,DIS)==1,:);
    mpcIsland.genND = mpcIsland.gen(mpcIsland.gen(:,DIS)==0,:);
    
end
