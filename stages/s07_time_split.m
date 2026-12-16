function split = s07_time_split(X_norm, segInfo, cfg)
% S07_TIME_SPLIT Split chronologically; do not filter faults from the test block.

n = size(X_norm, 1);
mask = segInfo.mask(:);
if numel(mask) ~= n
    error('s07:MaskSize', 'The stable-mode mask must match X_norm rows.');
end
completeRows = all(isfinite(X_norm), 2);

r = cfg.splitRatio(:).';
if numel(r) ~= 3 || any(r <= 0) || abs(sum(r) - 1) > 1e-10
    error('s07:BadRatio', 'cfg.splitRatio must contain three positive values summing to one.');
end
if abs(cfg.mode.pBase - r(1)) > 1e-10
    error('s07:BaselineMismatch', ...
        'cfg.mode.pBase must match the first chronological split ratio.');
end

%% Define chronological blocks using all retained source rows
nTrainTime = floor(r(1) * n);
nValTime = floor(r(2) * n);
valEnd = nTrainTime + nValTime;

rangeTrain = 1:nTrainTime;
rangeVal = nTrainTime + 1:valEnd;
rangeTest = valEnd + 1:n;

%% Fit and calibrate on stable observations; retain all complete test observations
split.idxTrain = rangeTrain(mask(rangeTrain) & completeRows(rangeTrain));
split.idxVal = rangeVal(mask(rangeVal) & completeRows(rangeVal));
split.idxTest = rangeTest(completeRows(rangeTest));
split.idxTestMode = rangeTest(mask(rangeTest) & completeRows(rangeTest));

split.nTrain = numel(split.idxTrain);
split.nVal = numel(split.idxVal);
split.nTest = numel(split.idxTest);
split.nModeTest = numel(split.idxTestMode);
split.nTimeTrain = numel(rangeTrain);
split.nTimeVal = numel(rangeVal);
split.nTimeTest = numel(rangeTest);
split.ratio = [split.nTimeTrain split.nTimeVal split.nTimeTest] / n;
split.stableRatio = [split.nTrain split.nVal split.nModeTest] / max(nnz(mask), 1);
split.blockTrain = [1 nTrainTime];
split.blockVal = [nTrainTime + 1 valEnd];
split.blockTest = [valEnd + 1 n];
split.segIdx = find(mask);
split.completeIdx = find(completeRows);
split.testModeFilterApplied = false;

if split.nTrain < 10 || split.nVal < 5 || split.nTest < 5
    error('s07:TooFewSamples', ...
        ['Complete samples per block are insufficient: train=%d, val=%d, test=%d. ', ...
         'Review the operating-mode limits, missing values, and split ratios.'], ...
        split.nTrain, split.nVal, split.nTest);
end

assert(all(diff(split.idxTrain) > 0), 's07:TrainOrder', 'Train indices are not increasing.');
assert(all(diff(split.idxVal) > 0), 's07:ValOrder', 'Validation indices are not increasing.');
assert(all(diff(split.idxTest) > 0), 's07:TestOrder', 'Test indices are not increasing.');
assert(max(split.idxTrain) < min(split.idxVal), 's07:TrainValOverlap', 'Train and validation overlap.');
assert(max(split.idxVal) < min(split.idxTest), 's07:ValTestOverlap', 'Validation and test overlap.');

fprintf('\n=== Stage 7: chronological split ===\n');
fprintf('Time blocks: train %d, val %d, test %d raw samples.\n', ...
    split.nTimeTrain, split.nTimeVal, split.nTimeTest);
fprintf('Training/validation stable samples: %d / %d.\n', ...
    split.nTrain, split.nVal);
fprintf('Test samples retained without mode filtering: %d (of which %d pass the mode mask).\n', ...
    split.nTest, split.nModeTest);

if ~isfolder(cfg.resultsDir)
    mkdir(cfg.resultsDir);
end
fig = figure('Visible', 'off', 'Color', 'w');
y = X_norm(:, 1);
plot(1:n, y, 'Color', [0.75 0.75 0.75], 'LineWidth', 0.6);
hold on;
plot(split.idxTrain, y(split.idxTrain), 'b.', 'MarkerSize', 5);
plot(split.idxVal, y(split.idxVal), 'g.', 'MarkerSize', 5);
plot(split.idxTest, y(split.idxTest), 'r.', 'MarkerSize', 5);
xline(nTrainTime, '--k', 'train|val');
xline(valEnd, '--k', 'val|test');
title('Chronological 60/20/20 split; stable train/validation and unfiltered test');
xlabel('Source observation index (15 s sampling)');
ylabel('First normalized feature');
grid on;
legend({'All observations', 'Train stable', 'Validation stable', 'Test complete'}, ...
    'Location', 'best');
exportgraphics(fig, fullfile(cfg.resultsDir, 'fig07_time_split.png'), 'Resolution', 150);
savefig(fig, fullfile(cfg.resultsDir, 'fig07_time_split.fig'));
close(fig);

S.split = split;
S.cacheVersion = cfg.cacheVersion;
save(fullfile(cfg.resultsDir, 'stage_07.mat'), '-struct', 'S');
end
