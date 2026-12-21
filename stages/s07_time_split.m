function split = s07_time_split(X_norm, idxMode, cfg, modeLabel)
% S07_TIME_SPLIT Chronological split inside one operating mode.
% The mode rows are already in chronological order (idxMode is increasing);
% the 60/20/20 split is applied to them. The test block retains all complete
% mode observations without additional fault/mode filtering.
%
% Index conventions:
%   split.idxTrain / idxVal / idxTest       - LOCAL positions (1..n) into the
%                                             rows of X_norm/Z matrices.
%   split.idxTrainGlobal / idxValGlobal /
%   split.idxTestGlobal                     - GLOBAL source row indices
%                                             (workbook order), used for
%                                             gap-aware persistence and the
%                                             event table.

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
completeRows = all(isfinite(X_norm), 2);

r = cfg.splitRatio(:).';
if numel(r) ~= 3 || any(r <= 0) || abs(sum(r) - 1) > 1e-10
    error('s07:BadRatio', 'cfg.splitRatio must contain three positive values summing to one.');
end

%% Chronological blocks over the mode rows
nTrainTime = floor(r(1) * n);
nValTime = floor(r(2) * n);
valEnd = nTrainTime + nValTime;

rangeTrain = 1:nTrainTime;
rangeVal = nTrainTime + 1:valEnd;
rangeTest = valEnd + 1:n;

%% Fit and calibrate on the mode observations; retain all complete test rows
% LOCAL indices (positions within the mode rows)
split.idxTrain = rangeTrain(completeRows(rangeTrain));
split.idxVal = rangeVal(completeRows(rangeVal));
split.idxTest = rangeTest(completeRows(rangeTest));

% GLOBAL indices (source workbook row numbers)
split.idxTrainGlobal = idxMode(split.idxTrain);
split.idxValGlobal = idxMode(split.idxVal);
split.idxTestGlobal = idxMode(split.idxTest);

split.nTrain = numel(split.idxTrain);
split.nVal = numel(split.idxVal);
split.nTest = numel(split.idxTest);
split.nTimeTrain = numel(rangeTrain);
split.nTimeVal = numel(rangeVal);
split.nTimeTest = numel(rangeTest);
split.ratio = [split.nTimeTrain split.nTimeVal split.nTimeTest] / n;
split.blockTrain = [1 nTrainTime];
split.blockVal = [nTrainTime + 1 valEnd];
split.blockTest = [valEnd + 1 n];
split.completeIdx = find(completeRows);
split.idxModeGlobal = idxMode;
split.modeLabel = modeLabel;

if split.nTrain < 10 || split.nVal < 5 || split.nTest < 5
    error('s07:TooFewSamples', ...
        ['Complete mode samples per block are insufficient: train=%d, val=%d, test=%d. ', ...
         'Review the mode segmentation, missing values, and split ratios.'], ...
        split.nTrain, split.nVal, split.nTest);
end

assert(all(diff(split.idxTrain) > 0), 's07:TrainOrder', 'Train indices are not increasing.');
assert(all(diff(split.idxVal) > 0), 's07:ValOrder', 'Validation indices are not increasing.');
assert(all(diff(split.idxTest) > 0), 's07:TestOrder', 'Test indices are not increasing.');
assert(max(split.idxTrain) < min(split.idxVal), 's07:TrainValOverlap', 'Train and validation overlap.');
assert(max(split.idxVal) < min(split.idxTest), 's07:ValTestOverlap', 'Validation and test overlap.');
assert(all(diff(split.idxTrainGlobal) > 0), 's07:TrainGlobalOrder', 'Global train indices are not increasing.');
assert(all(diff(split.idxValGlobal) > 0), 's07:ValGlobalOrder', 'Global validation indices are not increasing.');
assert(all(diff(split.idxTestGlobal) > 0), 's07:TestGlobalOrder', 'Global test indices are not increasing.');
assert(max(split.idxTrainGlobal) < min(split.idxValGlobal), 's07:TrainValGlobalOverlap', 'Train and validation overlap.');
assert(max(split.idxValGlobal) < min(split.idxTestGlobal), 's07:ValTestGlobalOverlap', 'Validation and test overlap.');

fprintf('\n=== Stage 7 [%s]: chronological split ===\n', modeLabel);
fprintf('Mode time blocks: train %d, val %d, test %d raw samples.\n', ...
    split.nTimeTrain, split.nTimeVal, split.nTimeTest);
fprintf('Mode complete samples: train=%d, val=%d, test=%d.\n', ...
    split.nTrain, split.nVal, split.nTest);

if ~isfolder(cfg.resultsDir)
    mkdir(cfg.resultsDir);
end
fig = figure('Visible', 'off', 'Color', 'w');
y = X_norm(:, 1);
plot(idxMode, y, '-', 'Color', [0.75 0.75 0.75], 'LineWidth', 0.6);
hold on;
plot(split.idxTrainGlobal, y(split.idxTrain), 'b.', 'MarkerSize', 5);
plot(split.idxValGlobal, y(split.idxVal), 'g.', 'MarkerSize', 5);
plot(split.idxTestGlobal, y(split.idxTest), 'r.', 'MarkerSize', 5);
xline(idxMode(nTrainTime), '--k', 'train|val');
xline(idxMode(valEnd), '--k', 'val|test');
title(sprintf('Stage 7 [%s]: chronological 60/20/20 split of the mode rows', modeLabel), ...
    'Interpreter', 'none');
xlabel('Source observation index (15 s sampling)');
ylabel('First normalized feature');
grid on;
legend({'All mode observations', 'Train', 'Validation', 'Test'}, 'Location', 'best');
exportgraphics(fig, fullfile(cfg.resultsDir, sprintf('fig07_time_split_%s.png', modeLabel)), ...
    'Resolution', 150);
savefig(fig, fullfile(cfg.resultsDir, sprintf('fig07_time_split_%s.fig', modeLabel)));
close(fig);

S.split = split;
S.cacheVersion = cfg.cacheVersion;
save(fullfile(cfg.resultsDir, sprintf('stage_07_%s.mat', modeLabel)), '-struct', 'S');
end