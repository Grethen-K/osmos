% S09_PCA_MODEL  Этап 9: построение модели МГК по train, выбор числа компонент k.
% Вход:  Ztrain/Zval/Ztest - автошкалированные матрицы (Этап 8);
%        scaleParams - mu/sigma (Этап 8), сохраняются в модель для предсказания
%        на новых данных; cfg.
% Выход: model - структура с нагрузками P, k, собств. значениями latent,
%        статистиками T^2 и Q для train/val/test.
%
% Выбор k (три критерия, берется максимум):
%   1) Правило Кайзера: latent > mean(latent)  (для автошкалированных данных
%      эквивалентно правилу latent > 1);
%   2) Объясненная дисперсия: cumsum(explained) >= cfg.pca.varExplained;
%   3) Минимум ошибки восстановления на val: наименьшее k, дающее ошибку
%      не выше (1+cfg.pca.recTol)*minErr (чистый argmin бессмысленен -
%      ошибка монотонно убывает и argmin всегда дал бы k=p).
% Дополнительно: проверка равенства pca() и ручного SVD.
%
% ЗАПРЕЩЕНО (анти-паттерны из ТЗ): центрирование на всех данных сразу;
% выбор k "по красивому числу" вместо дисперсионных критериев.

function model = s09_pca_model(Ztrain, Zval, Ztest, scaleParams, cfg)
% S09_PCA_MODEL  Этап 9: модель МГК по train, выбор k, сравнение с SVD.

varExplained = getCfg(cfg, 'pca.varExplained', 0.95);
recTol       = getCfg(cfg, 'pca.recTol', 0.02);

%% --- Только полные строки ---
okTr = all(~isnan(Ztrain), 2);
okVa = all(~isnan(Zval),   2);
Xtr = Ztrain(okTr, :);
Xva = Zval(okVa,   :);
p = size(Xtr, 2);
if size(Xva, 2) ~= p
    error('s09:DimMismatch', 'Размерности train/val не совпадают.');
end
if size(Xtr, 1) < p
    error('s09:TooFewRows', ...
        'Полных строк train (%d) < p (%d) - МГК невозможен.', size(Xtr,1), p);
end

%% --- PCA (встроенная) + ручной SVD ---
[coeff, ~, latent, ~, explained, muPca] = pca(Xtr, 'Rows', 'complete');
Xc = Xtr - mean(Xtr, 1);
[~, Sv, ~] = svd(Xc, 'econ');
svLatent = diag(Sv).^2 / (size(Xtr,1) - 1);
svExplained = 100 * svLatent / sum(svLatent);

tol = 1e-8;
model.svdCheck.maxDiffLatent = max(abs(latent - svLatent));
model.svdCheck.maxDiffExpl   = max(abs(explained - svExplained));
if model.svdCheck.maxDiffLatent > tol * max(latent)
    error('s09:SVDMismatch', 'pca() и ручной SVD дают разные собств. значения!');
end

%% --- Критерий 1: Кайзер ---
kKaiser = sum(latent > mean(latent));

%% --- Критерий 2: объясненная дисперсия (с guard на пустой find) ---
cs = cumsum(explained);
kVar = find(cs >= 100 * varExplained, 1, 'first');
if isempty(kVar)
    kVar = p;
    warning('s09:VarNotReached', ...
        'Дисперсия %.0f%% недостижима (макс. %.1f%%). kVar := p.', ...
        100*varExplained, cs(end));
end

%% --- Критерий 3: ошибка восстановления на val ---
recErr = nan(p, 1);
for k = 1:p
    Pk = coeff(:, 1:k);
    recErr(k) = mean(sum((Xva - Xva * Pk * Pk').^2, 2));
end

minErr = min(recErr);
eps0 = 1e-12;   % защита при minErr == 0
kRec = find(recErr <= minErr * (1 + recTol) + eps0, 1, 'first');

%% --- Итоговое k ---
k = min(max([kKaiser, kVar, kRec]), p);
if kRec > max(kKaiser, kVar)
    warning('s09:kRecDominates', ...
        'Val-критерий требует kRec=%d > max(Кайзер=%d, дисперсия=%d).', ...
        kRec, kKaiser, kVar);
end

P = coeff(:, 1:k);
lambda = latent(1:k);
model.P = P;  model.k = k;  model.latent = latent;  model.explained = explained;
model.muPca = muPca;  model.scaleParams = scaleParams;
model.recErrVal = recErr;  model.kKaiser = kKaiser;
model.kVar = kVar;  model.kRec = kRec;

model.statTrain = calcStats(Ztrain, P, lambda);
model.statVal   = calcStats(Zval,   P, lambda);
model.statTest  = calcStats(Ztest,  P, lambda);

fprintf('\n=== Этап 9: модель МГК ===\n');
fprintf('p = %d, k = %d (Кайзер=%d, дисперсия=%d, val=%d), объяснено %.1f%%\n', ...
    p, k, kKaiser, kVar, kRec, sum(explained(1:k)));
fprintf('Проверка SVD: max|Δlatent| = %.2e (ок)\n', model.svdCheck.maxDiffLatent);
if size(Xva, 1) < 30
    warning('s09:SmallVal', ...
        'Полных строк val = %d - критерий kRec надежен слабо.', size(Xva,1));
end

S.model = model;  S.cacheVersion = cfg.cacheVersion;
save(fullfile(cfg.resultsDir, 'stage_09.mat'), '-struct', 'S');
end

function st = calcStats(Z, P, lambda)
    T = Z * P;
    st.T2 = sum(T.^2 ./ lambda', 2);
    st.Q  = sum((Z - T * P').^2, 2);
end