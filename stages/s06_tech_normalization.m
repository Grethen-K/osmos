function [X_norm, normInfo] = s06_tech_normalization(X_pca, Tm, mask, cfg)
% S06_TECH_NORMALIZATION  Этап 6: технологическая нормализация.
% Вход:  X_pca - матрица признаков (Этап 5); Tm - таблица окон;
%        mask  - маска устойчивого режима; cfg.
% Выход: X_norm - X_pca с температурно-скомпенсированной проводимостью;
%        normInfo - структура контроля (применена ли компенсация, корреляции).
%
% Температурная компенсация проводимости к 25 C:
%   kappa25 = kappa / (1 + alpha*(T - 25)),  alpha = 0.02 1/C.
% Знак формулы корректен: проводимость раствора растет с температурой,
% поэтому измерение при T > 25 C завышено и делится на множитель > 1.
%
% Компенсация выполняется ТОЛЬКО если:
%   - канал температуры задан в cfg.tempCol и присутствует в данных;
%   - его дисперсия на маске > 0 (не константа).
% Иначе этап корректно пропускается с записью в normInfo.

X_norm = X_pca;
normInfo.applied     = false;
normInfo.alpha       = cfg.alphaCond;
normInfo.corrBefore  = NaN;
normInfo.corrAfter   = NaN;
normInfo.condCol     = find(cfg.pcaCols == cfg.condCols, 1); % столбец kappa в X_pca

%% --- Есть ли температурный канал? ---
if isempty(cfg.tempCol) || ~ismember(cfg.colNames{cfg.tempCol}, Tm.Properties.VariableNames)
    normInfo.skipReason = 'Температурный канал отсутствует в cfg/data';
    warning('s06:noTemp', ...
        ['Этап 6 пропущен: канал температуры не задан (cfg.tempCol) ', ...
         'или отсутствует в данных. Температурная компенсация не выполнялась.']);
    return;
end

T = Tm{:, cfg.colNames{cfg.tempCol}};

%% --- Температура не константа? (проверка на маске режима) ---
idxOn = find(mask & ~isnan(T));
if numel(idxOn) < 10
    normInfo.skipReason = 'Мало валидных точек температуры на маске';
    warning('s06:tooFewT', 'Этап 6 пропущен: мало валидных значений температуры.');
    return;
end
if var(T(idxOn), 'omitnan') <= 0
    normInfo.skipReason = 'Температура константа (вариации нет)';
    warning('s06:constTemp', ...
        'Этап 6 пропущен: температура неизменна, компенсация бессмысленна.');
    return;
end

%% --- Компенсация проводимости ---
kCol  = normInfo.condCol;
kappa = X_pca(idxOn, kCol);
Ti    = T(idxOn);
validK = ~isnan(kappa) & ~isnan(Ti);

% Корреляция ДО
normInfo.corrBefore = corr(kappa(validK), Ti(validK));

% Формула приведения к 25 C
kappa25 = kappa ./ (1 + cfg.alphaCond .* (Ti - 25));

% Корреляция ПОСЛЕ
normInfo.corrAfter = corr(kappa25(validK), Ti(validK));

% Запись результата ТОЛЬКО на строки маски (вне маски - исходные значения)
X_norm(idxOn, kCol) = kappa25;

%% --- Контроль: корреляция должна снизиться ---
normInfo.applied = true;
fprintf('Этап 6: температурная компенсация проводимости (alpha=%.3f)\n', ...
    cfg.alphaCond);
fprintf('  corr(kappa, T): до = %.3f, после = %.3f\n', ...
    normInfo.corrBefore, normInfo.corrAfter);
if normInfo.corrAfter > normInfo.corrBefore
    warning('s06:corrNotReduced', ...
        ['Корреляция проводимости с температурой НЕ снизилась ', ...
         '(до %.3f, после %.3f). Проверьте знак alpha и единицы T.'], ...
        normInfo.corrBefore, normInfo.corrAfter);
end

S.X_norm = X_norm;  S.normInfo = normInfo;  S.cacheVersion = cfg.cacheVersion;
save(fullfile(cfg.resultsDir, 'stage_06.mat'), '-struct', 'S');
end