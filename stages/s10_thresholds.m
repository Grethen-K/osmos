function thr = s10_thresholds(model, cfg, modeLabel)
%S10_THRESHOLDS Fisher T2 and Jackson–Mudholkar Q limits from training only.
if nargin < 3 || isempty(modeLabel)
    modeLabel = 'mode';
end
pct = getCfg(cfg, 'thrPercentile', 99);
minTrain = getCfg(cfg, 'minTrainN', 200);
T2 = model.statTrain.T2(:);
Q = model.statTrain.Q(:);
valid = isfinite(T2) & isfinite(Q);
T2 = T2(valid);
Q = Q(valid);
nTrain = numel(T2);
if nTrain < 50 || nTrain ~= model.nTrain
    error('s10:InvalidTrain', 'Expected at least 50 finite training observations matching the PCA model.');
end

thr = pca_control_limits(model.latent, model.k, nTrain, pct / 100);
thr.percentile = pct;
thr.modeLabel = modeLabel;
thr.disclaimer = nTrain < minTrain;
thr.fracExcTrainT2 = mean(T2 > thr.T2);
thr.fracExcTrainQ = mean(Q > thr.Q);
fprintf('\n=== Stage 10 [%s]: Fisher / Jackson–Mudholkar ===\n', modeLabel);
fprintf('thr_T2 = %.6g, thr_Q = %.6g; train n=%d.\n', thr.T2, thr.Q, nTrain);
fprintf('Train exceedances: T2=%.2f%%, Q=%.2f%%.\n', ...
    100 * thr.fracExcTrainT2, 100 * thr.fracExcTrainQ);
if thr.disclaimer
    warning('s10:SmallTrain', 'Only %d training observations.', nTrain);
end
S.thr = thr;
S.cacheVersion = cfg.cacheVersion;
save(fullfile(cfg.resultsDir, sprintf('stage_10_%s.mat', modeLabel)), '-struct', 'S');
end
