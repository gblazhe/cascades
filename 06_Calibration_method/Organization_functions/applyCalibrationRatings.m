function data = applyCalibrationRatings(data, cp, solution)
% Apply the selected calibration ratings in evaluation and saved results.
% Failure-probability-only calibration leaves ratings unchanged. HVDC
% transfer/reactive limits remain fixed; only columns RATE_A:RATE_C scale.

%% History of changes/modifications/upgrades
% When              % Who               % What
% 22.10.2026        B.Gjorgiev          Shared calibration rating application (assisted by Codex, Astra 6.0)

    if cp.calPar == 2, return; end
    if cp.calPar == 1
        alpha = solution;
    else
        alpha = solution(1:size(cp.btrb,1));
    end
    if ~isscalar(alpha)
        [~,groups] = ismember(cp.bv,cp.bvNR);
        alpha = reshape(alpha(groups),[],1);
    end
    ratings = MPTool.brch.RATE_A:MPTool.brch.RATE_C;
    data.adjustedRating(:,ratings) = data.adjustedRating(:,ratings) .* alpha;
    if cp.btrOPF == 1
        data.branch(:,ratings) = data.branch(:,ratings) .* alpha;
    end
end
