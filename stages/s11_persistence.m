function warnRes = s11_persistence(model, thr, cfg)
% S11_PERSISTENCE  Этап 11: итоговые тревоги по правилу устойчивости.
% Параметры правила (w, m, cooldown) фиксируются в config.m и на train,
% а на val только ПРОВЕРЯЮТСЯ: на чистом участке ложных тревог быть не должно.
% Итоговый признак превышения: T2 > thr ИЛИ Q > thr (объединение карт).

excTr = model.statTrain.T2 > thr.T2 | model.statTrain.Q > thr.Q;
excVa = model.statVal.T2   > thr.T2 | model.statVal.Q   > thr.Q;
excTe = model.statTest.T2  > thr.T2 | model.statTest.Q  > thr.Q;

[alarmTr, evtTr] = persistenceRule(excTr, cfg);
[alarmVa, evtVa] = persistenceRule(excVa, cfg);
% test обрабатывается на Этапе 12 (замороженная модель); здесь - только
% подсчет сырых превышений для сводки
warnRes.excTest = excTe;

%% --- Контроль на train/val: 0 ложных тревог ---
warnRes.nAlarmTrain = nnz(alarmTr);
warnRes.nAlarmVal   = nnz(alarmVa);
if warnRes.nAlarmTrain > 0
    warning('s11:FalseAlarmsTrain', ...
        'На train (предположительно чистый) %d тревог - модель/пороги подстраиваются под выбросы.', ...
        warnRes.nAlarmTrain);
end
if warnRes.nAlarmVal > 0
    warning('s11:FalseAlarmsVal', ...
        'На val %d тревог. Проверьте пороги/правило; параметры НЕ подгоняются.', ...
        warnRes.nAlarmVal);
end

fprintf('\n=== Этап 11: правило %d из %d (cooldown %d) ===\n', ...
    cfg.persist.minHit, cfg.persist.win, cfg.persist.cooldown);
fprintf('Тревог: train = %d, val = %d (ожидание: 0 на чистых участках)\n', ...
    warnRes.nAlarmTrain, warnRes.nAlarmVal);

S.warnRes = warnRes;  S.alarmTr = alarmTr;  S.alarmVa = alarmVa;
S.evtTr = evtTr;  S.evtVa = evtVa;
S.cacheVersion = cfg.cacheVersion;
save(fullfile(cfg.resultsDir, 'stage_11.mat'), '-struct', 'S');
end