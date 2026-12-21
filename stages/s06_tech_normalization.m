function [X_norm, normInfo] = s06_tech_normalization(X_pca, Tm, idxMode, cfg, modeLabel)
% S06_TECH_NORMALIZATION  Температурная компенсация проводимости (этап 6).
%   Вход:  X_pca - признаки текущего режима (Этап 5); Tm - таблица данных;
%          idxMode - индексы строк Tm текущего режима; cfg; modeLabel.
%   Выход: X_norm - X_pca со скомпенсированной проводимостью;
%          normInfo - структура контроля.
%
%   Компенсация выполняется ТОЛЬКО если канал температуры задан в cfg.tempCol,
%   присутствует в данных и не является константой. Иначе этап корректно
%   пропускается с записью в normInfo.

if nargin < 5 || isempty(modeLabel)
    modeLabel = 'mode';
end

X_norm = X_pca;
normInfo.applied     = false;
normInfo.alpha       = cfg.alphaCond;
normInfo.corrBefore  = NaN;
normInfo.corrAfter   = NaN;
normInfo.condCol     = find(cfg.pcaCols == cfg.condCols, 1); % столбец kappa в X_pca
normInfo.modeLabel   = modeLabel;

%% --- Есть ли температурный канал? ---
if isempty(cfg.tempCol) || ~ismember(cfg.colNames{cfg.tempCol}, Tm.Properties.VariableNames)
    normInfo.skipReason = 'Температурный канал отсутствует в cfg/data';
    warning('s06:noTemp', ...
        ['Этап 6 [%s] пропущен: канал температуры не задан (cfg.tempCol) ', ...
         'или отсутствует в данных.'], modeLabel);
    S.X_norm = X_norm;  S.normInfo = normInfo;  S.cacheVersion = cfg.cacheVersion;
    save(fullfile(cfg.resultsDir, sprintf('stage_06_%s.mat', modeLabel)), '-struct', 'S');
    return;
end

T = Tm{idxMode, cfg.colNames{cfg.tempCol}};

%% --- Температура не константа? ---
idxOn = find(~isnan(T));
if numel(idxOn) < 10
    normInfo.skipReason = 'Мало валидных точек температуры';
    warning('s06:tooFewT', 'Этап 6 [%s] пропущен: мало валидных значений температуры.', modeLabel);
    S.X_norm = X_norm;  S.normInfo = normInfo;  S.cacheVersion = cfg.cacheVersion;
    save(fullfile(cfg.resultsDir, sprintf('stage_06_%s.mat', modeLabel)), '-struct', 'S');
    return;
end
if var(T(idxOn), 'omitnan') <= 0
    normInfo.skipReason = 'Температура константа (вариации нет)';
    warning('s06:constTemp', ...
        'Этап 6 [%s] пропущен: температура неизменна, компенсация бессмысленна.', modeLabel);
    S.X_norm = X_norm;  S.normInfo = normInfo;  S.cacheVersion = cfg.cacheVersion;
    save(fullfile(cfg.resultsDir, sprintf('stage_06_%s.mat', modeLabel)), '-struct', 'S');
    return;
end

%% --- Компенсация проводимости к 25 C ---
kCol  = normInfo.condCol;
kappa = X_pca(idxOn, kCol);
Ti    = T(idxOn);
validK = ~isnan(kappa) & ~isnan(Ti);

normInfo.corrBefore = corr(kappa(validK), Ti(validK));
kappa25 = kappa ./ (1 + cfg.alphaCond .* (Ti - 25));
normInfo.corrAfter = corr(kappa25(validK), Ti(validK));

X_norm(idxOn, kCol) = kappa25;

%% --- Контроль ---
normInfo.applied = true;
fprintf('Этап 6 [%s]: температурная компенсация проводимости (alpha=%.3f)\n', ...
    modeLabel, cfg.alphaCond);
fprintf('  corr(kappa, T): до = %.3f, после = %.3f\n', ...
    normInfo.corrBefore, normInfo.corrAfter);
if normInfo.corrAfter > normInfo.corrBefore
    warning('s06:corrNotReduced', ...
        ['Корреляция проводимости с температурой НЕ снизилась ', ...
         '(до %.3f, после %.3f). Проверьте знак alpha и единицы T.'], ...
        normInfo.corrBefore, normInfo.corrAfter);
end

S.X_norm = X_norm;  S.normInfo = normInfo;  S.cacheVersion = cfg.cacheVersion;
save(fullfile(cfg.resultsDir, sprintf('stage_06_%s.mat', modeLabel)), '-struct', 'S');
end