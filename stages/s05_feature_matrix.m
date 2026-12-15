function [X_pca, X_mask, featInfo] = s05_feature_matrix(Tm, mask, cfg)
% S05_FEATURE_MATRIX  Этап 5: формирование матрицы признаков для МГК.
% Вход:  Tm - таблица минутных окон; mask - маска режима (Этап 4); cfg.
% Выход: X_pca  - матрица признаков для МГК (height(Tm) x p), БЕЗ масштабирования;
%        X_mask - матрица уровней (height(Tm) x numel(cfg.levelCols));
%        featInfo - структура контроля (p, NaN, флаг dP).
% ВАЖНО: NaN не импутируются - только подсчет и предупреждение.
% ВАЖНО: dP считается ТОЛЬКО при cfg.dpOrderConfirmed == true.

n = height(Tm);

%% --- Уровни (в МГК не входят) ---
X_mask = Tm{:, cfg.colNames(cfg.levelCols)};

%% --- Признаки МГК: давления + проводимость ---
pcaNames = cfg.colNames(cfg.pcaCols);
X_pca = Tm{:, pcaNames};

%% --- Перепады давлений dP (только с явным подтверждением порядка) ---
featInfo.dpAdded = false;
featInfo.dpNames = {};
if isfield(cfg, 'dpOrderConfirmed') && cfg.dpOrderConfirmed
    dP = diff(Tm{:, cfg.colNames(cfg.pressureCols)}, 1, 2);
    presNames = cfg.colNames(cfg.pressureCols);
    featInfo.dpNames = strcat(presNames(1:end-1), '_to_', presNames(2:end));
    X_pca = [X_pca, dP];
    featInfo.dpAdded = true;
    fprintf('Этап 5: добавлено %d признаков перепада давления.\n', size(dP,2));
else
    warning('s05:dpSkipped', ...
        ['Перепады давления НЕ рассчитаны: нет подтверждения порядка ', ...
         'датчиков (cfg.dpOrderConfirmed = true). Этап пропущен.']);
end

%% --- СНАЧАЛА все присвоения featInfo ---
featInfo.p            = size(X_pca, 2);
featInfo.n            = n;
featInfo.featureNames = [pcaNames, featInfo.dpNames];
featInfo.nanPerCol    = sum(isnan(X_pca), 1);
featInfo.nanFrac      = sum(isnan(X_pca(:))) / numel(X_pca);

%% --- ТОЛЬКО ПОТОМ их использование ---
rowsFull = nnz(all(~isnan(X_pca), 2));
fprintf('Этап 5: X_pca = %d x %d (p = %d), NaN = %.2f%%, полных строк: %d/%d\n', ...
    n, featInfo.p, featInfo.p, 100*featInfo.nanFrac, rowsFull, n);
fprintf('  NaN по столбцам: %s\n', mat2str(featInfo.nanPerCol));
if featInfo.nanFrac > 0
    warning('s05:NaN', ...
        'В X_pca есть пропуски (NaN). Импутация не выполняется.');
end
if rowsFull < featInfo.p
    error('s05:TooFewRows', ...
        'Полных строк (%d) меньше числа признаков (%d) - МГК невозможен.', ...
        rowsFull, featInfo.p);
end

%% --- Кэш этапа ---
S.X_pca = X_pca;  S.X_mask = X_mask;  S.featInfo = featInfo;
S.cacheVersion = cfg.cacheVersion;
save(fullfile(cfg.resultsDir, 'stage_05.mat'), '-struct', 'S');
end