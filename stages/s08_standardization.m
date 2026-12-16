function [Ztrain, Zval, Ztest, scaleParams] = s08_standardization(X_norm, split, cfg)
% S08_STANDARDIZATION Scale all partitions using train statistics only.

Xtr = X_norm(split.idxTrain, :);
mu = mean(Xtr, 1, 'omitnan');
sigma = std(Xtr, 0, 1, 'omitnan');

if any(~isfinite(mu)) || any(~isfinite(sigma))
    badCols = find(~isfinite(mu) | ~isfinite(sigma));
    error('s08:NoTrainingData', ...
        'Features %s have no finite training data.', strjoin(string(badCols), ', '));
end

zeroSigma = sigma < cfg.sigmaEps;
if any(zeroSigma)
    warning('s08:ZeroSigma', ...
        'Zero-variance features %s are scaled using sigma=1.', ...
        strjoin(string(find(zeroSigma)), ', '));
    sigma(zeroSigma) = 1;
end

Ztrain = (X_norm(split.idxTrain, :) - mu) ./ sigma;
Zval = (X_norm(split.idxVal, :) - mu) ./ sigma;
Ztest = (X_norm(split.idxTest, :) - mu) ./ sigma;

scaleParams.mu = mu;
scaleParams.sigma = sigma;
scaleParams.zeroSigmaCols = find(zeroSigma);
scaleParams.source = 'train only';

fprintf('\n=== Stage 8: standardization ===\n');
fprintf('Train=%d, validation=%d, test=%d complete observations.\n', ...
    split.nTrain, split.nVal, split.nTest);
fprintf('Train mean=%.2e; mean feature SD=%.3f.\n', ...
    mean(mean(Ztrain, 1, 'omitnan'), 'omitnan'), ...
    mean(std(Ztrain, 0, 1, 'omitnan'), 'omitnan'));

S.Ztrain = Ztrain;
S.Zval = Zval;
S.Ztest = Ztest;
S.scaleParams = scaleParams;
S.cacheVersion = cfg.cacheVersion;
save(fullfile(cfg.resultsDir, 'stage_08.mat'), '-struct', 'S');
end
