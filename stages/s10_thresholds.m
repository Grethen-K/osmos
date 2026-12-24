function thr = s10_thresholds(model, cfg, modeLabel)
%S10_THRESHOLDS Fisher T2 and Jackson–Mudholkar Q limits from train+validation.
% The test block is never used for fitting or setting limits.
if nargin < 3 || isempty(modeLabel)
    modeLabel = 'mode';
end
pct = getCfg(cfg, 'thrPercentile', 99);
minTrain = getCfg(cfg, 'minTrainN', 200);
if ~isscalar(pct) || ~isfinite(pct) || pct <= 50 || pct >= 100
    error('s10:BadConfidence', 'cfg.thrPercentile must be between 50 and 100.');
end
if ~isfield(model, 'nTrain')
    error('s10:OldModel', 'Retrain stage 9 to save the training count.');
end
thr = pca_control_limits(model.latent, model.k, model.nTrain, pct/100);
thr.percentile = pct;
thr.modeLabel = modeLabel;
thr.disclaimer = model.nTrain < minTrain;
T2 = model.statTrain.T2(:);
Q = model.statTrain.Q(:);
valid = isfinite(T2) & isfinite(Q);
thr.fracExcTrainT2 = mean(T2(valid) > thr.T2);
thr.fracExcTrainQ = mean(Q(valid) > thr.Q);
fprintf('\n=== Stage 10 [%s]: Fisher/Jackson-Mudholkar limits ===\n', modeLabel);
fprintf('T2=%.6g, Q=%.6g; train+validation n=%d, confidence=%.2f%%.\n', ...
    thr.T2, thr.Q, model.nTrain, pct);
fprintf('Training exceedances: T2=%.2f%%, Q=%.2f%%.\n', ...
    100*thr.fracExcTrainT2, 100*thr.fracExcTrainQ);
if thr.disclaimer
    warning('s10:SmallTrain', 'Only %d complete training observations.', model.nTrain);
end
S.thr = thr;
S.cacheVersion = cfg.cacheVersion;
save(fullfile(cfg.resultsDir, sprintf('stage_10_%s.mat', modeLabel)), '-struct', 'S');
end
