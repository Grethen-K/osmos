function thr = s10_thresholds(model, cfg, modeLabel)
% S10_THRESHOLDS Calibrate empirical limits on complete validation statistics
% of one operating mode. Each mode gets its own T2/Q control limits.

if nargin < 3 || isempty(modeLabel)
    modeLabel = 'mode';
end

pct = getCfg(cfg, 'thrPercentile', 99);
minVal = getCfg(cfg, 'minValN', 200);

T2all = model.statVal.T2(:);
Qall = model.statVal.Q(:);
valid = isfinite(T2all) & isfinite(Qall);
T2v = T2all(valid);
Qv = Qall(valid);
nVal = numel(T2v);

if nVal < 5
    error('s10:ValTooSmall', 'Only %d complete validation observations are available.', nVal);
end
if ~isscalar(pct) || ~isfinite(pct) || pct <= 0 || pct > 99.5
    error('s10:BadPercentile', 'cfg.thrPercentile must be in (0, 99.5].');
end

thr.T2 = prctile(T2v, pct);
thr.Q = prctile(Qv, pct);
thr.percentile = pct;
thr.nVal = nVal;
thr.disclaimer = nVal < minVal;
thr.fracExcValT2 = mean(T2v > thr.T2);
thr.fracExcValQ = mean(Qv > thr.Q);
thr.modeLabel = modeLabel;

fprintf('\n=== Stage 10 [%s]: empirical thresholds (%gth percentile) ===\n', modeLabel, pct);
fprintf('thr_T2 = %.6g, thr_Q = %.6g; complete validation rows = %d.\n', ...
    thr.T2, thr.Q, nVal);
fprintf('Validation exceedances: T2 %.2f%%, Q %.2f%%.\n', ...
    100 * thr.fracExcValT2, 100 * thr.fracExcValQ);

if thr.disclaimer
    warning('s10:SmallVal', ...
        'nVal=%d is below cfg.minValN=%d; percentile estimates are uncertain.', ...
        nVal, minVal);
end

S.thr = thr;
S.cacheVersion = cfg.cacheVersion;
save(fullfile(cfg.resultsDir, sprintf('stage_10_%s.mat', modeLabel)), '-struct', 'S');
end