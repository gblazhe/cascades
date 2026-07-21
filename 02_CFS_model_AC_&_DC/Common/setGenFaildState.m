function [mpc, genResCorr] = setGenFaildState( mpc, mpcInitial, contGenListSn, ...
            contGenListDerSn, contGenListDerLvlSn, PG, QG, QMAX, QMIN, GEN_STATUS, ...
            PMAX, PMIN, R1_POS, R1_NEG, R2_POS, R2_NEG, R3_POS, R3_NEG )
% SETGENFAILDSTATE performs 1) turn off all generators that are failed (in
% the contingency list) and 2) corrects the generator characteristics if it
% is in a forced derated state.


% Inputs:
% mpcInitial            a data structure containing all of the power system data
% mpc                   same as above
% contGenListSn         the current set of generator contingencies
% contGenListDerSn      the current set of generators in forced derated state 
% contGenListDerLvlSn   the availability percentile of the generators in derated state

% Outputs:
% mpc                   the updated mpc structure
% genResCorr            the amount of reserve change due to derated state

%% History of changes/modifications/upgrades
% When              % Who               % What
% 00.07.2022        J. Wengler          Code created 
% 24.12.2022        B. Gjorgiev         Set into a function, with minor changes
% 06.07.2023        B. Gjorgiev         Updated the derated state calculation, such that it consider the PMIN (i.e., does not go bellow PMIN)

    %% Execute
    if isempty(contGenListSn) && isempty(contGenListDerSn)
        mpc        = mpcInitial;
        genResCorr = zeros(size(mpc.gen,1),length(R1_POS:R3_NEG));
        return
    end
    
    % Turn off the failed generators
    mpc.gen(contGenListSn, [PG, QG, QMAX, QMIN, GEN_STATUS, PMAX, PMIN, ...
        R1_POS, R1_NEG, R2_POS, R2_NEG, R3_POS, R3_NEG]) = 0;

    % Use one derating level for all selected generators, or one level per
    % generator. Convert per-generator levels to a column to match the
    % generator data extracted from mpc.gen.
    if ~isempty(contGenListDerSn)
        if ~isscalar(contGenListDerLvlSn) && ...
                numel(contGenListDerLvlSn) ~= numel(contGenListDerSn)
            error('Cascades:InvalidGeneratorDeratingLevels', ...
                'Generator derating levels must be scalar or match the number of derated generators.')
        end
        contGenListDerLvlSn = contGenListDerLvlSn(:);
    end
    
    % Reduce the Gen max outputs due to forced deratings.
    % NOTE: The reduction is done with PMIN and PMAX. Going below PMIN is
    % considered a full contingency (as above). Therefore, we will not see value below PMIN.
    deratedPMax = mpc.gen(contGenListDerSn, PMAX) - (mpc.gen(contGenListDerSn, PMAX)-mpc.gen(contGenListDerSn, PMIN)).*(1-contGenListDerLvlSn);
    deratedQMax = mpc.gen(contGenListDerSn, QMAX).*contGenListDerLvlSn;
    deratedQMin = mpc.gen(contGenListDerSn, QMIN).*contGenListDerLvlSn;
    for contGen = 1 : length(contGenListDerSn)
        % If generation power is higher than max derated power, reduce the output
        if mpc.gen(contGenListDerSn(contGen), PG) > deratedPMax(contGen)
            mpc.gen(contGenListDerSn(contGen), PG) = deratedPMax(contGen);
            % Reserves are reduced consecutively, first R3 then R2 and
            % finally R1 are reduced if generator power is being
            % reduced by deratings
            %
            % If R1 reserve is higher than max derated power, R1
            % reserve is set equal to max derated power and R2 & R3
            % forced to 0
            if mpc.gen(contGenListDerSn(contGen), R1_NEG) > deratedPMax(contGen)
                mpc.gen(contGenListDerSn(contGen), R1_NEG) = deratedPMax(contGen);
                mpc.gen(contGenListDerSn(contGen), [R2_NEG, R3_NEG]) = 0;
            % Else if sum of R1 and R2 is bigger than max derated
            % power, R1 is kept and R2 is reduced. R3 is forced to 0
            elseif sum(mpc.gen(contGenListDerSn(contGen), [R1_NEG, R2_NEG])) > deratedPMax(contGen)
                mpc.gen(contGenListDerSn(contGen), R2_NEG) = deratedPMax(contGen) -...
                    mpc.gen(contGenListDerSn(contGen), R1_NEG);
                mpc.gen(contGenListDerSn(contGen), R3_NEG) = 0;
            % else if sum of R1, R2 and R3 is bigger than max derated
            % power, R1 and R2 are kept and only R3 is reduced
            elseif sum(mpc.gen(contGenListDerSn(contGen), [R1_NEG, R2_NEG, R3_NEG])) > deratedPMax(contGen)
                mpc.gen(contGenListDerSn(contGen), R3_NEG) = deratedPMax(contGen) -...
                    sum(mpc.gen(contGenListDerSn(contGen), [R1_NEG, R2_NEG]));
            end
        end
        % Limit reactive power output if bigger than derated level
        if mpc.gen(contGenListDerSn(contGen), QG) > deratedQMax(contGen)
            mpc.gen(contGenListDerSn(contGen), QG) = deratedQMax(contGen);
        elseif mpc.gen(contGenListDerSn(contGen), QG) < deratedQMin(contGen)
            mpc.gen(contGenListDerSn(contGen), QG) = deratedQMin(contGen);
        end
        % Set absolute Limits on generator output based on deratings
        mpc.gen(contGenListDerSn(contGen), PMAX) = deratedPMax(contGen);
        mpc.gen(contGenListDerSn(contGen), QMAX) = deratedQMax(contGen);
        mpc.gen(contGenListDerSn(contGen), QMIN) = deratedQMin(contGen);
        % Reduce reserves based on deratings
        % Start by reducing R3, then R2 and finally R1
        if mpc.gen(contGenListDerSn(contGen), R1_POS) > deratedPMax(contGen) - ...
            mpc.gen(contGenListDerSn(contGen), PG)
            mpc.gen(contGenListDerSn(contGen), R1_POS) = deratedPMax(contGen) - ...
            mpc.gen(contGenListDerSn(contGen), PG);
            mpc.gen(contGenListDerSn(contGen), [R2_POS, R3_POS]) = 0;
        elseif sum(mpc.gen(contGenListDerSn(contGen), [R1_POS, R2_POS])) > deratedPMax(contGen) - ...
            mpc.gen(contGenListDerSn(contGen), PG)
            mpc.gen(contGenListDerSn(contGen), R2_POS) = deratedPMax(contGen) - ...
            mpc.gen(contGenListDerSn(contGen), PG) - mpc.gen(contGenListDerSn(contGen), R1_POS);
            mpc.gen(contGenListDerSn(contGen), R3_POS) = 0;
        elseif sum(mpc.gen(contGenListDerSn(contGen), [R1_POS, R2_POS, R3_POS])) > deratedPMax(contGen) - ...
            mpc.gen(contGenListDerSn(contGen), PG)
            mpc.gen(contGenListDerSn(contGen), R3_POS) = deratedPMax(contGen) - ...
            mpc.gen(contGenListDerSn(contGen), PG) - sum(mpc.gen(contGenListDerSn(contGen), [R1_POS, R2_POS]));
        end
    end
    
    % Create array with generator reserve corrections based on generator contingencies
    genResCorr = mpcInitial.gen(:, R1_POS:R3_NEG) - mpc.gen(:, R1_POS:R3_NEG);

end

