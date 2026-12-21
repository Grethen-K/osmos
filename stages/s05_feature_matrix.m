function [X_pca, featInfo] = s05_feature_matrix(Tm, idxMode, cfg, modeLabel)
% S05_FEATURE_MATRIX Build the PCA feature matrix for one operating mode.
%
%   Tm        - aggregated source table (stage 3).
%   idxMode   - global row indices of Tm that belong to the current mode.
%   modeLabel - 'steady' | 'rise' | 'fall'; used in reports and file names.
%
%   Tank levels are used only for mode segmentation (stage 4) and are not
%   part of the PCA feature matrix.

if nargin < 4 || isempty(modeLabel)
    modeLabel = 'mode';
end
idxMode = idxMode(:);
if isempty(idxMode) || any(idxMode < 1) || any(idxMode > height(Tm)) || ...
        any(idxMode ~= floor(idxMode))
    error('s05:BadIdx', 'idxMode must contain valid integer row indices into Tm.');
end

n = numel(idxMode);

%% PCA features: pressures and conductivity (levels excluded)
pcaNames = cfg.colNames(cfg.pcaCols);
X_pca = Tm{idxMode, pcaNames};

%% Add pressure differences only after confirming the sensor order
featInfo.dpAdded = false;
featInfo.dpNames = {};
if isfield(cfg, 'dpOrderConfirmed') && cfg.dpOrderConfirmed
    dP = diff(Tm{idxMode, cfg.colNames(cfg.pressureCols)}, 1, 2);
    presNames = cfg.colNames(cfg.pressureCols);
    featInfo.dpNames = strcat(presNames(1:end-1), '_to_', presNames(2:end));
    X_pca = [X_pca, dP];
    featInfo.dpAdded = true;
    fprintf('Stage 5 [%s]: added %d pressure-difference features.\n', ...
        modeLabel, size(dP, 2));
else
    warning('s05:dpSkipped', ...
        'Pressure differences were not added; confirm the P&ID sensor order first.');
end

featInfo.modeLabel = modeLabel;
featInfo.idxMode = idxMode;
featInfo.p = size(X_pca, 2);
featInfo.n = n;
featInfo.featureNames = [pcaNames, featInfo.dpNames];
featInfo.nanPerCol = sum(isnan(X_pca), 1);
featInfo.nanFrac = sum(isnan(X_pca(:))) / numel(X_pca);

rowsFull = nnz(all(isfinite(X_pca), 2));
fprintf('Stage 5 [%s]: X_pca = %d x %d; missing entries = %.2f%%; complete rows = %d/%d.\n', ...
    modeLabel, n, featInfo.p, 100 * featInfo.nanFrac, rowsFull, n);
if featInfo.nanFrac > 0
    warning('s05:NaN', 'Missing values are retained; incomplete rows are excluded from PCA fitting.');
end
if rowsFull < featInfo.p
    error('s05:TooFewRows', ...
        'Complete rows (%d) are fewer than the number of PCA features (%d).', ...
        rowsFull, featInfo.p);
end

S.X_pca = X_pca;
S.featInfo = featInfo;
S.cacheVersion = cfg.cacheVersion;
save(fullfile(cfg.resultsDir, sprintf('stage_05_%s.mat', modeLabel)), '-struct', 'S');
end