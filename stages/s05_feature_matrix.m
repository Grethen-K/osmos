function [X_pca, X_mask, featInfo] = s05_feature_matrix(Tm, mask, cfg)
% S05_FEATURE_MATRIX Build PCA features from the unchanged raw observations.

n = height(Tm);

%% Tank levels are used only for operating-mode selection
X_mask = Tm{:, cfg.colNames(cfg.levelCols)};

%% PCA features: pressures and conductivity
pcaNames = cfg.colNames(cfg.pcaCols);
X_pca = Tm{:, pcaNames};

%% Add pressure differences only after confirming the sensor order
featInfo.dpAdded = false;
featInfo.dpNames = {};
if isfield(cfg, 'dpOrderConfirmed') && cfg.dpOrderConfirmed
    dP = diff(Tm{:, cfg.colNames(cfg.pressureCols)}, 1, 2);
    presNames = cfg.colNames(cfg.pressureCols);
    featInfo.dpNames = strcat(presNames(1:end-1), '_to_', presNames(2:end));
    X_pca = [X_pca, dP];
    featInfo.dpAdded = true;
    fprintf('Stage 5: added %d pressure-difference features.\n', size(dP, 2));
else
    warning('s05:dpSkipped', ...
        'Pressure differences were not added; confirm the P&ID sensor order first.');
end

featInfo.p = size(X_pca, 2);
featInfo.n = n;
featInfo.featureNames = [pcaNames, featInfo.dpNames];
featInfo.nanPerCol = sum(isnan(X_pca), 1);
featInfo.nanFrac = sum(isnan(X_pca(:))) / numel(X_pca);

rowsFull = nnz(all(isfinite(X_pca), 2));
fprintf('Stage 5: X_pca = %d x %d; missing entries = %.2f%%; complete rows = %d/%d.\n', ...
    n, featInfo.p, 100 * featInfo.nanFrac, rowsFull, n);
if featInfo.nanFrac > 0
    warning('s05:NaN', 'Missing values are retained; incomplete rows are excluded from PCA fitting.');
end
if rowsFull < featInfo.p
    error('s05:TooFewRows', ...
        'Complete rows (%d) are fewer than the number of PCA features (%d).', ...
        rowsFull, featInfo.p);
end

S.X_pca = X_pca;
S.X_mask = X_mask;
S.featInfo = featInfo;
S.cacheVersion = cfg.cacheVersion;
save(fullfile(cfg.resultsDir, 'stage_05.mat'), '-struct', 'S');
end
