function warnRes = s11_persistence(model, thr, cfg, split, modeLabel)
%S11_PERSISTENCE Check the reference block without joining temporal gaps.
if nargin < 5 || isempty(modeLabel)
    modeLabel = 'mode';
end
validTr = isfinite(model.statTrain.T2) & isfinite(model.statTrain.Q);
validTe = isfinite(model.statTest.T2) & isfinite(model.statTest.Q);
excTr = model.statTrain.T2(validTr) > thr.T2 | model.statTrain.Q(validTr) > thr.Q;
excTe = model.statTest.T2(validTe) > thr.T2 | model.statTest.Q(validTe) > thr.Q;
[alarmTr, evtTr] = persistenceRule(excTr, cfg, split.idxTrainGlobal(validTr));
warnRes.excTest = excTe;
warnRes.nAlarmTrain = nnz(alarmTr);
warnRes.nValidTrain = nnz(validTr);
warnRes.nValidTest = nnz(validTe);
warnRes.alarmTrain = alarmTr;
warnRes.eventsTrain = evtTr;
warnRes.modeLabel = modeLabel;
if warnRes.nAlarmTrain > 0
    warning('s11:FalseAlarmsTrain', ...
        'Mode %s: reference block contains %d persistent alarms.', modeLabel, warnRes.nAlarmTrain);
end
fprintf('\n=== Stage 11 [%s]: persistence (%d of %d) ===\n', ...
    modeLabel, cfg.persist.minHit, cfg.persist.win);
fprintf('Valid train+validation=%d, test=%d; reference alarms=%d.\n', ...
    warnRes.nValidTrain, warnRes.nValidTest, warnRes.nAlarmTrain);
S.warnRes = warnRes;
S.alarmTr = alarmTr;
S.evtTr = evtTr;
S.cacheVersion = cfg.cacheVersion;
save(fullfile(cfg.resultsDir, sprintf('stage_11_%s.mat', modeLabel)), '-struct', 'S');
end
