function split = s07_time_split(X_norm, idxMode, cfg, modeLabel, qualityValid)
% S07_TIME_SPLIT Chronological two-block split inside one operating mode.
%   cfg.splitRatio = [trainAndValidationFraction, testFraction].
%
%   split.idxTrain / idxTest       - LOCAL positions (1..n) into X_norm/Z.
%   split.idxTrainGlobal / idxTestGlobal - GLOBAL source row indices.
%   qualityValid                   - optional mask; false rows are excluded
%                                    from train and test before fitting/scoring.

if nargin < 4 || isempty(modeLabel)
    modeLabel = 'mode';
end

n = size(X_norm, 1);
idxMode = idxMode(:);
if numel(idxMode) ~= n
    error('s07:IdxSize', 'idxMode must match X_norm rows.');
end
if any(diff(idxMode) <= 0)
    error('s07:IdxOrder', 'idxMode must be strictly increasing.');
end
if nargin < 5 || isempty(qualityValid)
    qualityValid = true(n, 1);
elseif ~islogical(qualityValid) || numel(qualityValid) ~= n
    error('s07:QualityMaskSize', ...
        'qualityValid must be a logical vector matching the X_norm rows.');
else
    qualityValid = qualityValid(:);
end
completeRows = all(isfinite(X_norm), 2) & qualityValid;

r = cfg.splitRatio(:).';
if numel(r) ~= 2 || any(~isfinite(r)) || any(r <= 0) || abs(sum(r) - 1) > 1e-10
    error('s07:BadRatio', 'cfg.splitRatio must contain two positive values summing to one.');
end

%% Chronological blocks
nTrainTime = floor(r(1) * n);
trainEnd = nTrainTime;

rangeTrain = 1:trainEnd;
rangeTest = trainEnd + 1:n;

% LOCAL indices
split.idxTrain = rangeTrain(completeRows(rangeTrain));
split.idxTest = rangeTest(completeRows(rangeTest));

% GLOBAL indices
split.idxTrainGlobal = idxMode(split.idxTrain);
split.idxTestGlobal = idxMode(split.idxTest);

split.nTrain = numel(split.idxTrain);
split.nTest = numel(split.idxTest);
split.nTimeTrain = numel(rangeTrain);
split.nTimeTest = numel(rangeTest);
split.nQualityExcludedTrain = nnz(~qualityValid(rangeTrain));
split.nQualityExcludedTest = nnz(~qualityValid(rangeTest));
split.ratio = [split.nTimeTrain split.nTimeTest] / n;
split.blockTrain = [1 trainEnd];
split.blockTest = [trainEnd + 1 n];
split.completeIdx = find(completeRows);
split.idxModeGlobal = idxMode;
split.modeLabel = modeLabel;

% Train denotes the combined training/reference block.

if split.nTrain < 10 || split.nTest < 5
    error('s07:TooFewSamples', ...
        'Complete mode samples per block are insufficient: train=%d, test=%d.', ...
        split.nTrain, split.nTest);
end

assert(all(diff(split.idxTrain) > 0), 's07:TrainOrder', 'Train indices are not increasing.');
assert(all(diff(split.idxTest) > 0), 's07:TestOrder', 'Test indices are not increasing.');
assert(max(split.idxTrain) < min(split.idxTest), 's07:TrainTestOverlap', 'Train and test overlap.');
assert(all(diff(split.idxTrainGlobal) > 0), 's07:TrainGlobalOrder', 'Global train indices are not increasing.');
assert(all(diff(split.idxTestGlobal) > 0), 's07:TestGlobalOrder', 'Global test indices are not increasing.');
assert(max(split.idxTrainGlobal) < min(split.idxTestGlobal), 's07:TrainTestGlobalOverlap', 'Train and test overlap.');

fprintf('\n=== Stage 7 [%s]: chronological split (train/test) ===\n', modeLabel);
fprintf('Mode time blocks: train %d, test %d raw samples.\n', ...
    split.nTimeTrain, split.nTimeTest);
fprintf('Mode complete samples: train=%d, test=%d.\n', ...
    split.nTrain, split.nTest);
fprintf('Excluded flagged PCA rows (implausible/spike): train=%d, test=%d.\n', ...
    split.nQualityExcludedTrain, split.nQualityExcludedTest);

if ~isfolder(cfg.resultsDir)
    mkdir(cfg.resultsDir);
end
fig = figure('Visible', 'off', 'Color', 'w');
y = X_norm(:, 1);
plot(idxMode, y, '-', 'Color', [0.75 0.75 0.75], 'LineWidth', 0.6);
hold on;
plot(split.idxTrainGlobal, y(split.idxTrain), 'b.', 'MarkerSize', 5);
plot(split.idxTestGlobal, y(split.idxTest), 'r.', 'MarkerSize', 5);
xline(idxMode(trainEnd), '--k', 'train|test');
title(sprintf('Stage 7 [%s]: chronological %.0f/%.0f split of the mode rows', ...
    modeLabel, 100*r(1), 100*r(2)), 'Interpreter', 'none');
xlabel('Source observation index (15 s sampling)');
ylabel('First normalized feature');
grid on;
legend({'All mode observations', 'Train', 'Test'}, 'Location', 'best');
save_plot_files(fig, cfg.resultsDir, sprintf('fig07_time_split_%s', modeLabel));
close(fig);

S.split = split;
S.cacheVersion = cfg.cacheVersion;
save(fullfile(cfg.resultsDir, sprintf('stage_07_%s.mat', modeLabel)), '-struct', 'S');
end
