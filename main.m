function main()
% MAIN  Entry point. Runs the pipeline stage by stage, stages 1-3 so far.
% Usage: put the Excel file in ./data, then run  >> main
% Each stage reads results/stage_NN.mat if present; delete the file to redo.

cfg = config();

%% Stage 1: import + audit
if isfile('results/stage_01.mat')
    S = load('results/stage_01.mat');
    if isfield(S, 'cacheVersion') && isequal(S.cacheVersion, cfg.cacheVersion) && ...
            isfield(S, 'T') && isfield(S, 'audit')
        T = S.T; audit = S.audit;
        disp('Stage 1 loaded from cache.');
    else
        [T, audit] = s01_import_audit(cfg);
    end
else
    [T, audit] = s01_import_audit(cfg);
end

%% Stage 2: quality flags
if isfile('results/stage_02.mat')
    S = load('results/stage_02.mat');
    if isfield(S, 'cacheVersion') && isequal(S.cacheVersion, cfg.cacheVersion) && ...
            isfield(S, 'F') && isfield(S, 'fq')
        F = S.F; fq = S.fq;
        disp('Stage 2 loaded from cache.');
    else
        [T, F, fq] = s02_quality_flags(T, cfg);
    end
else
    [T, F, fq] = s02_quality_flags(T, cfg);
end

%% Stage 3: aggregation
if isfile('results/stage_03.mat')
    S = load('results/stage_03.mat');
    if isfield(S, 'cacheVersion') && isequal(S.cacheVersion, cfg.cacheVersion) && ...
            isfield(S, 'Tm') && isfield(S, 'winInfo')
        Tm = S.Tm; winInfo = S.winInfo;
        disp('Stage 3 loaded from cache.');
    else
        [Tm, winInfo] = s03_aggregate(T, F, cfg);
    end
else
    [Tm, winInfo] = s03_aggregate(T, F, cfg);
end

%% Stages 4-8 (после Этапа 3)
[mask, segInfo]  = s04_mode_mask(Tm, cfg);
[X_pca, X_mask, featInfo] = s05_feature_matrix(Tm, mask, cfg);
[X_norm, normInfo] = s06_tech_normalization(X_pca, Tm, mask, cfg);
split = s07_time_split(X_norm, segInfo, cfg);
[Ztrain, Zval, Ztest, scaleParams] = s08_standardization(X_norm, split, cfg);

model = s09_pca_model(Ztrain, Zval, Ztest, scaleParams, cfg);
thr   = s10_thresholds(model, cfg);
warnRes = s11_persistence(model, thr, cfg);
fin   = s12_final_test(model, thr, cfg);

%% Этап 9: модель МГК
cfg.pca.varExplained = 0.95;   % доля объясненной дисперсии (критерий 2)
cfg.pca.recTol       = 0.02;   % допуск 2% к min ошибке восстановления на val

%% Этап 10: пороги
cfg.thrPercentile = 99;        % эмпирический процентиль val; > 99.5 запрещен
cfg.minValN       = 200;       % меньше - оговорка о надежности порогов

%% Этап 11: правило устойчивости («3 из 5»)
cfg.persist.win      = 5;
cfg.persist.minHit   = 3;
cfg.persist.cooldown = 4;      % w-1: защита от двойного учета окон

%% Этап 12: метрики
cfg.winMinutes = 1;            % 1 окно = 1 минута (4 x 15 с)

disp('Stages 1-12 complete. See results/ for figures and .mat files.');
end
