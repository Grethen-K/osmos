function [Ztrain, Zval, Ztest, scaleParams] = s08_standardization(X_norm, split, cfg)
% S08_STANDARDIZATION  Этап 8: статистическое масштабирование (Z-стандартизация).
% Вход:  X_norm - матрица признаков (Этап 6); split - разбиение (Этап 7); cfg.
% Выход: Ztrain, Zval, Ztest - автошкалированные матрицы;
%        scaleParams - структура mu/sigma, вычисленная ТОЛЬКО по train.
%
% Критично (защита от утечки данных):
%   mu и sigma вычисляются исключительно на split.idxTrain
%   и затем применяются к val и test. Ни в коем случае не пересчитывать
%   статистики на валид/тест выборках!
% Случай sigma = 0 (константный признак): sigma заменяется на 1 с warning,
% признак становится (x - mu) - это стандартная безопасная обработка.

%% --- Статистики ТОЛЬКО по train ---
Xtr = X_norm(split.idxTrain, :);
mu    = mean(Xtr, 1, 'omitnan');
sigma = std(Xtr, 0, 1, 'omitnan');

%% --- Обработка нулевого СКО ---
zeroSigma = sigma < cfg.sigmaEps;
if any(zeroSigma)
    warning('s08:ZeroSigma', ...
        'Нулевое СКО у признаков %s: sigma:=1 (признак станет x-mu).', ...
        strjoin(string(find(zeroSigma)), ', '));
    sigma(zeroSigma) = 1;
end

%% --- Применение параметров train ко всем частям ---
Ztrain = (X_norm(split.idxTrain, :) - mu) ./ sigma;
Zval   = (X_norm(split.idxVal,   :) - mu) ./ sigma;
Ztest  = (X_norm(split.idxTest,  :) - mu) ./ sigma;

%% --- Контроль ---
scaleParams.mu    = mu;
scaleParams.sigma = sigma;
scaleParams.zeroSigmaCols = find(zeroSigma);
scaleParams.source = 'train only (no data leakage)';

% NaN сохраняются как NaN - так и должно быть для omitnan-статистики
fprintf('\n=== Этап 8: стандартизация ===\n');
fprintf('mu/sigma рассчитаны по train (%d окон). Применены к val (%d) и test (%d).\n', ...
    split.nTrain, split.nVal, split.nTest);
fprintf('Контроль train: среднее ~0 (%.2e), СКО ~1 (%.3f)\n', ...
    mean(mean(Ztrain, 1, 'omitnan'), 'omitnan'), ...
    mean(std(Ztrain, 0, 1, 'omitnan'), 'omitnan'));
if any(zeroSigma)
    fprintf('Константные признаки (sigma=0): %s\n', ...
        strjoin(string(find(zeroSigma)), ', '));
end

S.Ztrain = Ztrain;  S.Zval = Zval;  S.Ztest = Ztest;
S.scaleParams = scaleParams;  S.cacheVersion = cfg.cacheVersion;
save(fullfile(cfg.resultsDir, 'stage_08.mat'), '-struct', 'S');
end