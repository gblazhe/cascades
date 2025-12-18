function [ mpcInitial ] = setPQD( mpcInitial, hr, qcalMethod, pf, PD, QD )
%CALPQD setup the nodal injections of active and reactive power

% Inputs:
% mpcIsland         the mpc data structure of the current island
% hr                the current simulation hour (load)
% qcalMethod        the reactive load demand setup method
% the rest          mpc structure column identifiers

% Outputs:          
% mpcIsland         the updated mpc data structure of the current island

%% History of changes/modifications/upgrades
% When              % Who               % What
% 00.04.2019        B. Gjorgiev         Created

    %% The reactive load per bus at the selected hour (hr)
    if isfield(mpcInitial, 'hourlyDemandBusQ')
        mpcInitial.bus(:,QD) = mpcInitial.hourlyDemandBusQ(:,hr);
    else
        switch qcalMethod
            case 1
                % Method 1: use a predefined power factor
                mpcInitial.bus(:,QD) = mpcInitial.hourlyDemandBus(:,hr) * tan(acos(pf));
            case 2
                % Method 2: use the ratio between active and reactive power
                if any(mpcInitial.bus(:,QD)~=0) && any(mpcInitial.bus(:,PD)>0) %check if a snapshot exists
                    mpcInitial.bus(:,QD) = mpcInitial.bus(:,QD)./(sum(mpcInitial.bus(:,PD)))*...
                    sum(mpcInitial.hourlyDemandBus(:,hr),1);
                else % otherwise use the pre-defined power factor
                    mpcInitial.bus(:,QD) = mpcInitial.hourlyDemandBus(:,hr) * tan(acos(pf));
                end
            case 3
                % Method 3: calculate the power factor from the snapshot data
                if any(mpcInitial.bus(:,QD)~=0) && any(mpcInitial.bus(:,PD)>0) %check if a snapshot exists
                    pFcos = mpcInitial.bus(:,PD)./sqrt((mpcInitial.bus(:,PD).^2 + mpcInitial.bus(:,QD).^2)); %cos(theta) = pf
                    pFsin = sin(acos(pFcos)); %sin(theta)
                    pFtan = pFsin./pFcos; %tan(theta)
                    pFtan(isnan(pFtan)) = 0; %clear NaN
                    mpcInitial.bus(:,QD) = mpcInitial.hourlyDemandBus(:,hr) .* pFtan;
                else % otherwise use the predefiend power factor
                    mpcInitial.bus(:,QD) = mpcInitial.hourlyDemandBus(:,hr) * tan(acos(pf));
                end
                % Note! Methods 2 and 3 give the same results (preserve the ratio between the active and reactive power)
        end
    end
    
    %% The active load per bus at the selected hour (hr)
    mpcInitial.bus(:,PD) = mpcInitial.hourlyDemandBus(:,hr);
    
end

