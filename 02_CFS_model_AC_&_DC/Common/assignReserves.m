function [ reserves ] = assignReserves( dispatch, ProdMax )
% ASSIGNRESERVES is a simplified reserves schedule function
% !!! Use only test purposes!!! %

% Inputs:
% dispatch      the current generation dispatch
% ProdMax       the maximum power output of the generating units

% Outputs
% reserves      a data structure containing the reserve procurement

%% History of changes/modifications/upgrades
% When              % Who               % What
% 00.00.2018        B. Gjorgiev         Created

%% Imitate
    reservesAllpos = ProdMax - dispatch;
    reservesAllpos(reservesAllpos<1e-7) = 0;
    reservesAllneg = dispatch;

    R1_one_pos = zeros(length(reservesAllpos),1);
    R1_one_neg = zeros(length(reservesAllpos),1);
    R2_two_pos  = zeros(length(reservesAllpos),1);
    R2_two_neg  = zeros(length(reservesAllpos),1);
    for i = 1 : length(reservesAllpos)
        if mod(i,2) == 0
            R1_one_pos(i) = reservesAllpos(i);
            R1_one_neg(i) = reservesAllneg(i);
        else
            R2_two_pos(i) = reservesAllpos(i);
            R2_two_neg(i) = reservesAllneg(i);
        end
    end

    % Update reserves
    reserves.Rone_pos = R1_one_pos;  % primary + secondary
    reserves.Rone_neg = R1_one_neg;  % primary + secondary
    reserves.Rtwo_pos = R2_two_pos;  % tertiary
    reserves.Rtwo_neg = R2_two_neg;  % tertiary
end

