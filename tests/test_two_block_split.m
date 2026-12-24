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
split = s07_time_split(X, idx, cfg, 'test');
assert(split.nTrain == 350 && split.nTest == 150);
assert(max(split.idxTrainGlobal) < min(split.idxTestGlobal));
[Ztr, Zte, scale] = s08_standardization(X, split, cfg, 'test');
model = s09_pca_model(Ztr, Zte, scale, cfg, 'test');
thr = s10_thresholds(model, cfg, 'test');
assert(model.nTrain == 350 && size(Zte,1) == 150);
assert(isfinite(thr.T2) && isfinite(thr.Q));
warnRes = s11_persistence(model, thr, cfg, split, 'test');
fin = s12_final_test(model, thr, cfg, split, 'test');
assert(warnRes.nValidTest == 150 && fin.nTest == 150);
fprintf('Two-block pipeline test passed.\n');
end

function cleanupTestDirectory(path)
% Only remove the temporary directory created by this test.
if isfolder(path) && strcmpi(fileparts(path), fileparts(fullfile(tempdir, 'placeholder')))
    rmdir(path, 's');
end
end
