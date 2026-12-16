function main()
% MAIN Run the complete osmosis monitoring pipeline.

projectRoot = fileparts(mfilename('fullpath'));
if isempty(projectRoot)
    projectRoot = pwd;
end
addpath(genpath(projectRoot));

cfg = config();
cfg.dataDir = fullfile(projectRoot, cfg.dataDir);
cfg.resultsDir = fullfile(projectRoot, cfg.resultsDir);
if ~isfolder(cfg.resultsDir)
    mkdir(cfg.resultsDir);
end

%% Stages 1-3: always reload and preserve the current source workbook
[T, audit] = s01_import_audit(cfg);
[T, F, fq] = s02_quality_flags(T, cfg);
[Tm, winInfo] = s03_aggregate(T, F, cfg);

%% Stages 4-8: operating mode, features, scaling, and chronological split
[mask, segInfo] = s04_mode_mask(Tm, cfg);
[X_pca, X_mask, featInfo] = s05_feature_matrix(Tm, mask, cfg);
[X_norm, normInfo] = s06_tech_normalization(X_pca, Tm, mask, cfg);
split = s07_time_split(X_norm, segInfo, cfg);
[Ztrain, Zval, Ztest, scaleParams] = s08_standardization(X_norm, split, cfg);

%% Stages 9-12: PCA, thresholds, persistence, and independent test
model = s09_pca_model(Ztrain, Zval, Ztest, scaleParams, cfg);
thr = s10_thresholds(model, cfg);
warnRes = s11_persistence(model, thr, cfg, split);
fin = s12_final_test(model, thr, cfg, split);

fprintf('\nPipeline complete. Raw samples retained: %d.\n', height(Tm));
fprintf('Stable train/validation: %d / %d; complete test: %d.\n', ...
    split.nTrain, split.nVal, split.nTest);
fprintf('Results directory: %s\n', cfg.resultsDir);
end
