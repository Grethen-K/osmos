function [modeId, modeInfo] = s04_mode_mask(Tm, cfg)
% S04_MODE_MASK Segment the record into three operating modes on the tank level.
%
%   Modes (intermediate tank level L_mid, column A):
%       1 = steady (level approximately constant)
%       2 = rise   (level increasing)
%       3 = fall   (level decreasing)
%       0 = unknown / invalid (missing level or undefined trend)
%
%   Noise-robust algorithm:
%       1. Robust smoothing of the level (moving median + moving mean).
%       2. Local trend = slope of the least-squares line inside a sliding
%          window centered at the current sample, level units per minute.
%          For a centered window E[t] = i and Var(t) = (w^2-1)/12, so the
%          slope is (E[t*x] - i*E[x]) / ((w^2-1)/12).
%       3. Slope threshold: max(absSlopeMin, slopeSigmaK * sigma), where
%          sigma is the robust MAD scale of the trend over the record.
%       4. Morphological cleanup: short gaps inside one mode are closed,
%          short runs are merged into their longer neighbours.
%
%   Outputs:
%       modeId   - n x 1 vector of mode ids per source observation.
%       modeInfo - struct with thresholds, per-mode statistics, the summary
%                  table (modeInfo.summary) and per-mode data tables
%                  (modeInfo.Tmode, one table per mode).

%% --- Level signal (column A) ---
n = height(Tm);
lvlName = cfg.colNames{cfg.mode3.levelCol};
x = Tm{:, lvlName};
idxAll = (1:n).';

%% --- Robust smoothing ---
ks = floor((cfg.mode3.smoothWin - 1) / 2);
xs = movmean(movmedian(x, [ks ks], 'omitnan'), [ks ks], 'omitnan');

%% --- Local trend: least-squares slope inside a centered sliding window ---
w = cfg.mode3.derivWin;
kb = floor((w - 1) / 2);
kf = ceil((w - 1) / 2);
mx  = movmean(xs, [kb kf], 'omitnan');          % E[x]   inside the window
mtx = movmean(xs .* idxAll, [kb kf], 'omitnan');% E[t*x] inside the window
denom = (w * w - 1) / 12;                       % Var(t) of t = i-kb .. i+kf
slope = (mtx - idxAll .* mx) / denom;           % E[t]=i for a centered window
slopePerMin = slope * 60 / cfg.dt;

%% --- Robust slope threshold ---
sValid = slopePerMin(isfinite(slopePerMin));
if numel(sValid) < 10
    error('s04:TooFewValid', 'Too few valid level observations to segment modes.');
end
medS = median(sValid);
sigmaS = 1.4826 * median(abs(sValid - medS));
thrSlope = max(cfg.mode3.absSlopeMin, cfg.mode3.slopeSigmaK * sigmaS);

%% --- Raw mode assignment ---
modeId = ones(n, 1);                        % default: steady
modeId(slopePerMin >  thrSlope) = 2;        % rise
modeId(slopePerMin < -thrSlope) = 3;        % fall
bad = ~isfinite(x) | ~isfinite(slopePerMin);
modeId(bad) = 0;
if ~isempty(cfg.mode3.levelMin)
    modeId(x < cfg.mode3.levelMin) = 0;
end

%% --- Morphological cleanup ---
modeId = closeShortGaps(modeId, cfg.mode3.closeGap);
modeId = mergeShortRuns(modeId, cfg.mode3.minRun);
modeId(bad) = 0;   % invalid observations stay invalid

%% --- Per-mode statistics, combined tables, summary table ---
ids = cfg.mode3.ids;
names = cfg.mode3.names;
Tmode = cell(1, numel(ids));
summary = table();
for m = 1:numel(ids)
    sel = (modeId == ids(m));
    nSel = nnz(sel);

    TmMode = Tm(sel, :);
    TmMode.modeId = repmat(ids(m), nSel, 1);
    TmMode.slopePerMin = slopePerMin(sel);
    Tmode{m} = TmMode;

    idxOn = find(sel);
    longest = 0; idxStart = NaN; idxEnd = NaN;
    if ~isempty(idxOn)
        brk = find(diff(idxOn) > 1);
        rs = [1; brk + 1];
        re = [brk; numel(idxOn)];
        [longest, b] = max(re - rs + 1);
        idxStart = idxOn(rs(b));
        idxEnd = idxOn(re(b));
    end

    if nSel > 0
        lvMean = mean(x(sel), 'omitnan');
        lvMin = min(x(sel));
        lvMax = max(x(sel));
        slMean = mean(slopePerMin(sel), 'omitnan');
    else
        lvMean = NaN; lvMin = NaN; lvMax = NaN; slMean = NaN;
    end

    row = table( ...
        ids(m), {names{m}}, nSel, nSel * cfg.dt / 60, ...
        lvMean, lvMin, lvMax, slMean, ...
        longest, idxStart, idxEnd, ...
        'VariableNames', {'modeId', 'modeName', 'nSamples', 'duration_min', ...
        'levelMean', 'levelMin', 'levelMax', 'slopeMean_perMin', ...
        'longestRun_samples', 'runStartIdx', 'runEndIdx'});
    summary = [summary; row]; %#ok<AGROW>
end

modeInfo.names = names;
modeInfo.ids = ids;
modeInfo.counts = summary.nSamples;
modeInfo.coverage = summary.nSamples / n;
modeInfo.thrSlope_perMin = thrSlope;
modeInfo.sigmaSlope_perMin = sigmaS;
modeInfo.medianSlope_perMin = medS;
modeInfo.slopePerMin = slopePerMin;
modeInfo.smoothedLevel = xs;
modeInfo.smoothWin = cfg.mode3.smoothWin;
modeInfo.derivWin = cfg.mode3.derivWin;
modeInfo.summary = summary;
modeInfo.Tmode = Tmode;

%% --- Report ---
fprintf('\n=== Stage 4: three-mode segmentation of %s ===\n', lvlName);
fprintf('Robust slope scale sigma = %.4f units/min; threshold = %.4f units/min.\n', ...
    sigmaS, thrSlope);
for m = 1:numel(ids)
    fprintf('Mode %d (%s): %d samples (%.1f min, %.1f%% of record), longest run %d samples.\n', ...
        ids(m), names{m}, summary.nSamples(m), summary.duration_min(m), ...
        100 * summary.nSamples(m) / n, summary.longestRun_samples(m));
end
fprintf('Invalid/unknown samples: %d (%.1f%%).\n', nnz(modeId == 0), 100 * nnz(modeId == 0) / n);

%% --- Persist ---
if ~isfolder(cfg.resultsDir)
    mkdir(cfg.resultsDir);
end
writetable(summary, fullfile(cfg.resultsDir, 'mode_summary.csv'));

S.modeId = modeId;
S.modeInfo = modeInfo;
S.cacheVersion = cfg.cacheVersion;
save(fullfile(cfg.resultsDir, 'stage_04.mat'), '-struct', 'S');

save(fullfile(cfg.resultsDir, 'mode_tables.mat'), 'Tmode', 'names', 'ids', 'modeId', 'slopePerMin');

%% --- Visualization: level vs observation index, colored by mode ---
colors = [0.15 0.60 0.15; 0.85 0.10 0.10; 0.10 0.35 0.85]; % steady, rise, fall
marks = {'o', '^', 'v'};

fig = figure('Visible', 'off', 'Color', 'w');
tiledlayout(2, 1);

nexttile;
hold on;
plot(idxAll, x, '-', 'Color', [0.80 0.80 0.80], 'LineWidth', 0.6, ...
    'DisplayName', [lvlName ' (raw)']);
plot(idxAll, xs, '-', 'Color', [0.20 0.20 0.20], 'LineWidth', 1.0, ...
    'DisplayName', 'Smoothed');
for m = 1:numel(ids)
    sel = (modeId == ids(m));
    plot(idxAll(sel), x(sel), marks{m}, 'LineStyle', 'none', 'MarkerSize', 4, ...
        'MarkerFaceColor', colors(m, :), 'Color', colors(m, :) * 0.7, ...
        'DisplayName', names{m});
end
hold off;
title(sprintf('Stage 4: %s segmentation into three operating modes', lvlName), ...
    'Interpreter', 'none');
xlabel('Source observation index (15 s sampling)');
ylabel('Level');
grid on;
legend('show', 'Location', 'best');

nexttile;
hold on;
plot(nan, nan, '--', 'Color', colors(2, :), 'DisplayName', sprintf('+%.3g threshold', thrSlope));
plot(nan, nan, '--', 'Color', colors(3, :), 'DisplayName', sprintf('-%.3g threshold', thrSlope));
plot(nan, nan, ':', 'Color', [0.5 0.5 0.5], 'DisplayName', 'Zero');
for m = 1:numel(ids)
    sel = (modeId == ids(m));
    plot(idxAll(sel), slopePerMin(sel), '.', 'MarkerSize', 5, 'Color', colors(m, :), ...
        'DisplayName', names{m});
end
hold off;
title('Local trend of the smoothed level (least-squares slope per minute)', ...
    'Interpreter', 'none');
xlabel('Source observation index (15 s sampling)');
ylabel('Slope, level units per minute');
grid on;
legend('show', 'Location', 'best');

exportgraphics(fig, fullfile(cfg.resultsDir, 'fig04_mode_mask.png'), 'Resolution', 150);
savefig(fig, fullfile(cfg.resultsDir, 'fig04_mode_mask.fig'));
close(fig);
end

function modeId = closeShortGaps(modeId, maxGap)
% CLOSHORTGAPS Bridge short gaps between two runs of the same non-zero mode.
if maxGap < 1
    return;
end
n = numel(modeId);
d = [true; diff(modeId) ~= 0];
rs = find(d);
re = [rs(2:end) - 1; n];
for i = 1:numel(rs) - 1
    gapLen = rs(i + 1) - re(i) - 1;
    if gapLen >= 1 && gapLen <= maxGap
        mPrev = modeId(rs(i));
        mNext = modeId(rs(i + 1));
        if mPrev ~= 0 && mPrev == mNext
            modeId(re(i) + 1:rs(i + 1) - 1) = mPrev;
        end
    end
end
end

function modeId = mergeShortRuns(modeId, minRun)
% MERGESHORTRUNS Relabel runs shorter than minRun into the neighbouring mode.
if minRun < 2
    return;
end
n = numel(modeId);
d = [true; diff(modeId) ~= 0];
rs = find(d);
re = [rs(2:end) - 1; n];
nRuns = numel(rs);
for i = 1:nRuns
    if modeId(rs(i)) == 0 || re(i) - rs(i) + 1 >= minRun
        continue;
    end
    prevMode = 0;
    nextMode = 0;
    for j = i - 1:-1:1
        if modeId(rs(j)) ~= 0
            prevMode = modeId(rs(j));
            break;
        end
    end
    for j = i + 1:nRuns
        if modeId(rs(j)) ~= 0
            nextMode = modeId(rs(j));
            break;
        end
    end
    if prevMode ~= 0 && prevMode == nextMode
        modeId(rs(i):re(i)) = prevMode;
    elseif prevMode ~= 0 && nextMode == 0
        modeId(rs(i):re(i)) = prevMode;
    elseif nextMode ~= 0 && prevMode == 0
        modeId(rs(i):re(i)) = nextMode;
    end
    % If the neighbours are different non-zero modes, the short run is kept:
    % it likely marks a genuine fast transition.
end
end