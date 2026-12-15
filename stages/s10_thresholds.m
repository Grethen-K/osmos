function thr = s10_thresholds(model, cfg)
% S10_THRESHOLDS  Этап 10: пороги контрольных карт по ВАЛИДАЦИОННОЙ выборке.
% Порог = эмпирический cfg.thrPercentile-й процентиль статистик val.
% На val это ~1% срабатываний (для 99-го процентиля).
%
% ВАЖНО: 99.9-й процентиль на малой выборке ЗАПРЕЩЕН (оценка ненадежна) -
% в коде это жестко не допускается: при cfg.thrPercentile > 99.5 ошибка.
% Если nVal < cfg.minValN - фиксируется оговорка в отчете.


% S10_THRESHOLDS  Этап 10: пороги = эмпирический процентиль статистик val.

pct    = getCfg(cfg, 'thrPercentile', 99);
minVal = getCfg(cfg, 'minValN', 200);

T2v = model.statVal.T2;  T2v = T2v(~isnan(T2v));   % NaN-строки исключаем
Qv  = model.statVal.Q;   Qv  = Qv(~isnan(Qv));
nVal = numel(T2v);

if nVal < 5
    error('s10:ValTooSmall', ...
        'Валидных точек val = %d - пороги оценить невозможно.', nVal);
end
if pct > 99.5
    error('s10:PercentileForbidden', 'Процентиль > 99.5 запрещен ТЗ.');
end

thr.T2 = prctile(T2v, pct);
thr.Q  = prctile(Qv,  pct);
thr.percentile = pct;
thr.nVal       = nVal;
thr.disclaimer = nVal < minVal;

thr.fracExcValT2 = mean(T2v > thr.T2);
thr.fracExcValQ  = mean(Qv  > thr.Q);

fprintf('\n=== Этап 10: пороги (по val, %d-й перцентиль) ===\n', pct);
fprintf('thr_T2 = %.3f, thr_Q = %.3f\n', thr.T2, thr.Q);
fprintf('Превышения на val: T2 %.2f%%, Q %.2f%% (ожидание ~%.0f%%)\n', ...
    100*thr.fracExcValT2, 100*thr.fracExcValQ, 100-pct);
if thr.disclaimer
    warning('s10:SmallVal', ...
        'nVal = %d < %d - пороги ОЦЕНОЧНЫЕ (оговорка зафиксирована).', nVal, minVal);
end

S.thr = thr;  S.cacheVersion = cfg.cacheVersion;
save(fullfile(cfg.resultsDir, 'stage_10.mat'), '-struct', 'S');
end