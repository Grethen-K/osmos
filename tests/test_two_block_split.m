function test_two_block_split
% Regression test for the 70/30 train+validation / test pipeline.
root = fileparts(fileparts(mfilename('fullpath')));
addpath(genpath(root));
cfg = config();
cfg.splitRatio = [0.70 0.30];
cfg.resultsDir = tempname;
mkdir(cfg.resultsDir);
cleanup = onCleanup(@() cleanupTestDirectory(cfg.resultsDir));
rng(42);
u = randn(500, 2);
X = [u, u(:,1)+u(:,2), u(:,1)-u(:,2)] + 0.05*randn(500,4);
idx = (1:500).';
qualityValid = true(500, 1);
qualityValid([10, 350, 351, 490]) = false;
split = s07_time_split(X, idx, cfg, 'test', qualityValid);
assert(split.nTrain == 348 && split.nTest == 148);
assert(split.nQualityExcludedTrain == 2 && split.nQualityExcludedTest == 2);
assert(max(split.idxTrainGlobal) < min(split.idxTestGlobal));
assert(~any(ismember(split.idxTrain, [10, 350])));
assert(~any(ismember(split.idxTest, [351, 490])));
[Ztr, Zte, scale] = s08_standardization(X, split, cfg, 'test');
model = s09_pca_model(Ztr, Zte, scale, cfg, 'test');
assert(model.k == min(max(model.kKaiser, 1), model.effectiveRank - 1));
assert(model.k < model.effectiveRank);
thr = s10_thresholds(model, cfg, 'test');
assert(model.nTrain == 348 && size(Zte,1) == 148);
assert(isfinite(thr.T2) && isfinite(thr.Q));
assert(strcmp(thr.method, 'Fisher + Jackson-Mudholkar'));
assert(abs(thr.T2 - ((model.nTrain + 1) * model.k / ...
    (model.nTrain - model.k)) * finv(cfg.thrPercentile/100, ...
    model.k, model.nTrain - model.k)) < 1e-8);
warnRes = s11_persistence(model, thr, cfg, split, 'test');
fin = s12_final_test(model, thr, cfg, split, 'test');
assert(warnRes.nValidTest == 148 && fin.nTest == 148);
assert(fin.nQualityExcludedTrain == 2 && fin.nQualityExcludedTest == 2);
fprintf('Two-block pipeline test passed.\n');
end

function cleanupTestDirectory(path)
% Only remove the temporary directory created by this test.
if isfolder(path) && strcmpi(fileparts(path), fileparts(fullfile(tempdir, 'placeholder')))
    rmdir(path, 's');
end
end
