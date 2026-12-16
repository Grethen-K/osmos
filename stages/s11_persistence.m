function warnRes = s11_persistence(model, thr, cfg, split)
% S11_PERSISTENCE Check alarms without crossing temporal or missing-data gaps.

validTr = isfinite(model.statTrain.T2) & isfinite(model.statTrain.Q);
validVa = isfinite(model.statVal.T2) & isfinite(model.statVal.Q);
validTe = isfinite(model.statTest.T2) & isfinite(model.statTest.Q);

excTr = model.statTrain.T2(validTr) > thr.T2 | model.statTrain.Q(validTr) > thr.Q;
excVa = model.statVal.T2(validVa) > thr.T2 | model.statVal.Q(validVa) > thr.Q;
excTe = model.statTest.T2(validTe) > thr.T2 | model.statTest.Q(validTe) > thr.Q;

[alarmTr, evtTr] = persistenceRule(excTr, cfg, split.idxTrain(validTr));
[alarmVa, evtVa] = persistenceRule(excVa, cfg, split.idxVal(validVa));

warnRes.excTest = excTe;
warnRes.nAlarmTrain = nnz(alarmTr);
warnRes.nAlarmVal = nnz(alarmVa);
warnRes.nValidTrain = nnz(validTr);
warnRes.nValidVal = nnz(validVa);
warnRes.nValidTest = nnz(validTe);
warnRes.alarmTrain = alarmTr;
warnRes.alarmVal = alarmVa;
warnRes.eventsTrain = evtTr;
warnRes.eventsVal = evtVa;

if warnRes.nAlarmTrain > 0
    warning('s11:FalseAlarmsTrain', ...
        'Train contains %d persistent alarms; inspect baseline quality.', ...
        warnRes.nAlarmTrain);
end
if warnRes.nAlarmVal > 0
    warning('s11:FalseAlarmsVal', ...
        'Validation contains %d persistent alarms; do not tune using the test set.', ...
        warnRes.nAlarmVal);
end

fprintf('\n=== Stage 11: persistence rule (%d of %d samples) ===\n', ...
    cfg.persist.minHit, cfg.persist.win);
fprintf('Valid observations: train=%d, validation=%d, test=%d.\n', ...
    warnRes.nValidTrain, warnRes.nValidVal, warnRes.nValidTest);
fprintf('Persistent alarms: train=%d, validation=%d.\n', ...
    warnRes.nAlarmTrain, warnRes.nAlarmVal);

S.warnRes = warnRes;
S.alarmTr = alarmTr;
S.alarmVa = alarmVa;
S.evtTr = evtTr;
S.evtVa = evtVa;
S.cacheVersion = cfg.cacheVersion;
save(fullfile(cfg.resultsDir, 'stage_11.mat'), '-struct', 'S');
end
