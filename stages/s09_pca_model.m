function model = s09_pca_model(Ztrain, Ztest, scaleParams, cfg, modeLabel)
% S09_PCA_MODEL Fit PCA for one operating mode and select components
% using fixed criteria. Each mode gets its own loadings, centering,
% scaling and T2/Q statistics.

if nargin < 5 || isempty(modeLabel)
    modeLabel = 'mode';
end

varExplained = getCfg(cfg, 'pca.varExplained', 0.95);
recTol = getCfg(cfg, 'pca.recTol', 0.02);

%% Select complete observations
okTr = all(isfinite(Ztrain), 2);

Xtr = Ztrain(okTr, :);
pFeatures = size(Xtr, 2);
if size(Xtr, 1) < pFeatures
    error('s09:TooFewRows', 'Complete train rows are fewer than the number of features.');
end

if size(Ztest, 2) ~= pFeatures
    error('s09:DimMismatch', 'Train and test dimensions do not match.');
end
if varExplained <= 0 || varExplained > 1
    error('s09:BadVariance', 'varExplained must be greater than 0 and not exceed 1.');
end

%% Fit PCA
[coeff, ~, latent, ~, explained, muPca] = pca(Xtr, 'Rows', 'complete');

%% Independent SVD check
Xc = Xtr - mean(Xtr, 1);
[~, Sv, ~] = svd(Xc, 'econ');
svLatent = diag(Sv).^2 / (size(Xtr, 1) - 1);
svExplained = 100 * svLatent / sum(svLatent);
tol = 1e-8;

model.svdCheck.maxDiffLatent = max(abs(latent - svLatent));
model.svdCheck.maxDiffExpl = max(abs(explained - svExplained));
if model.svdCheck.maxDiffLatent > tol * max(latent)
    error('s09:SVDMismatch', 'Built-in PCA and manual SVD eigenvalues do not match.');
end

%% Remove numerically null directions
rankTol = max(latent) * 1e-10;
p = nnz(latent > rankTol);
if p < 1
    error('s09:ZeroRank', 'The training matrix has no non-zero principal directions.');
end
if p < pFeatures
    warning('s09:ReducedRank', 'Numerical PCA rank is %d of %d features.', p, pFeatures);
end
coeff = coeff(:, 1:p);
latent = latent(1:p);
explained = explained(1:p);

%% Component-count criteria (train only, no validation)
kKaiser = sum(latent > 1);
cs = cumsum(explained);
kVar = find(cs >= 100 * varExplained, 1, 'first');
if isempty(kVar)
    kVar = p;
end

% Reconstruction diagnostic on TRAIN (было на validation)
XtrCentered = Xtr - muPca;
recErr = nan(p, 1);
for kTest = 1:p
    Pk = coeff(:, 1:kTest);
    Xrec = XtrCentered * Pk * Pk.';
    recErr(kTest) = mean(sum((XtrCentered - Xrec).^2, 2));
end
minErr = min(recErr);
eps0 = 1e-12;
kRec = find(recErr <= minErr * (1 + recTol) + eps0, 1, 'first');

%% Select components
k = min(max(kKaiser, kVar), p);
if k == p
    warning('s09:FullRankModel', ...
        ['Selected PCA model uses all numerical components. ', ...
         'Residual Q may be uninformative.']);
end

P = coeff(:, 1:k);
lambda = latent(1:k);

model.modeLabel = modeLabel;
model.nTrain = size(Xtr, 1);  % Complete observations used to fit PCA
model.P = P;
model.k = k;
model.p = pFeatures;
model.effectiveRank = p;
model.latent = latent;
model.explained = explained;
model.muPca = muPca;
model.scaleParams = scaleParams;
model.recErrTrain = recErr;
model.kKaiser = kKaiser;
model.kVar = kVar;
model.kRec = kRec;

%% Calculate statistics with this mode's own model
model.statTrain = calcStats(Ztrain, P, lambda, muPca);
model.statTest = calcStats(Ztest, P, lambda, muPca);

fprintf('\n=== Stage 9 [%s]: PCA model ===\n', modeLabel);
fprintf(['p=%d, k=%d (Kaiser=%d, variance=%d, reconstruction diagnostic=%d), ', ...
    'explained=%.1f%%.\n'], p, k, kKaiser, kVar, kRec, sum(explained(1:k)));
fprintf('SVD check: max eigenvalue difference = %.2e.\n', model.svdCheck.maxDiffLatent);
fprintf('Training reconstruction error at selected k: %.6g.\n', recErr(k));

S.model = model;
S.cacheVersion = cfg.cacheVersion;
save(fullfile(cfg.resultsDir, sprintf('stage_09_%s.mat', modeLabel)), '-struct', 'S');
end

function st = calcStats(Z, P, lambda, muPca)
% Calculate Hotelling T2 and residual Q using the training center.
Zc = Z - muPca;
T = Zc * P;
R = Zc - T * P.';
% Hotelling T2 is the sum of squared scores divided by their eigenvalues.
% Fisher's F distribution is used for the control limit in stage 10.
st.T2 = sum(T.^2 ./ lambda.', 2);
st.Q = sum(R.^2, 2);  % SPE, sum of squared reconstruction residuals
end
