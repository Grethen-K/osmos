function [modeId, modeInfo] = s04_mode_mask(Tm, cfg)
% S04_MODE_MASK Segment the record into three operating modes on the tank level.
%
%   Modes (intermediate tank level L_mid, column A):
%       1 = steady (level approximately constant)
%       2 = rise   (level increasing)
%       3 = fall   (level decreasing)
%       0 = unknown / invalid (missing level or undefined trend)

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
mx  = movmean(xs, [kb kf], 'omitnan');           % E[x]   inside the window
mtx = movmean(xs .* idxAll, [kb kf], 'omitnan'); % E[t*x] inside the window
denom = (w * w - 1) / 12;                        % Var(t) of t = i-kb .. i+kf
slope = (mtx - idxAll .* mx) / denom;            % E[t]=i for a centered window
slopePerMin = slope * 60 / cfg.dt;

%% --- Robust slope scale ---
sValid = slopePerMin(isfinite(slopePerMin));
if numel(sValid) < 10
    error('s04:TooFewValid', 'Too few valid level observations to segment modes.');
end
medS = median(sValid);
sigmaS = 1.4826 * median(abs(sValid - medS));

%% --- Thresholds ---
m3 = cfg.mode3;
if isfield(m3, 'absSlopeMin'), absMin = m3.absSlopeMin; else, absMin = 0; end

if isfield(m3, 'slopeSigmaK_rise'), kRise = m3.slopeSigmaK_rise; else, kRise = 1.5; end
if isfield(m3, 'slopeSigmaK_fall'), kFall = m3.slopeSigmaK_fall; else, kFall = 3.0; end
if isfield(m3, 'slopeSigmaK_fallExit'), kFallExit = m3.slopeSigmaK_fallExit; else, kFallExit = 1.0; end
if isfield(m3, 'slopeSigmaK_riseSlow'), kRiseSlow = m3.slopeSigmaK_riseSlow; else, kRiseSlow = 1.0; end
if isfield(m3, 'slopeSigmaK_riseFast'), kRiseFast = m3.slopeSigmaK_riseFast; else, kRiseFast = 2.0; end

thrRise      = max(absMin, kRise      * sigmaS);
thrFall      = max(absMin, kFall      * sigmaS);
thrFallExit  = max(absMin, kFallExit  * sigmaS);
thrRiseSlow  = max(absMin, kRiseSlow  * sigmaS);
thrRiseFast  = max(absMin, kRiseFast  * sigmaS);

if isfield(m3, 'steadyBand') && ~isempty(m3.steadyBand)
    band = m3.steadyBand;
    bandLo = max(band(1), -thrFall);
    bandHi = min(band(2),  thrRise);
else
    bandLo = -thrFallExit;
    bandHi =  thrRiseSlow;
end

%% --- Mode assignment ---
method = 'slope';
if isfield(m3, 'method') && ~isempty(m3.method)
    method = m3.method;
end

bad = ~isfinite(x) | ~isfinite(slopePerMin);
modeId = ones(n, 1);   % default steady

if strcmpi(method, 'band')
    modeId(slopePerMin > bandHi) = 2;   % rise
    modeId(slopePerMin < bandLo) = 3;   % fall
else
    modeId = assignHysteresis(slopePerMin, bad, thrRiseSlow, thrRiseFast, thrFall, thrFallExit);
end

modeId(bad) = 0;
if isfield(m3, 'levelMin') && ~isempty(m3.levelMin)
    modeId(x < m3.levelMin) = 0;
end

%% --- Morphological cleanup ---
modeId = mergeShortRuns(modeId, m3.minRun);
modeId(bad) = 0;   % invalid observations stay invalid

%% --- Source Excel row numbers (1-based, including header offset) ---
sourceRow = (cfg.startSample + (0:n-1)).';

%% --- Gentle boundary trimming (preserves natural mode variance) ---
if isfield(m3, 'trimEdges') && ~isempty(m3.trimEdges)
    trimK = m3.trimEdges;
else
    trimK = 3;
end

if trimK > 0
    modeId = trimModeBoundaries(modeId, trimK);
    fprintf('Boundary trimming: removed %d samples from each mode edge.\n', trimK);
end

%% --- Per-mode statistics, combined tables, summary table ---
ids = m3.ids;
names = m3.names;
Tmode = cell(1, numel(ids));
summary = table();
for m = 1:numel(ids)
    sel = (modeId == ids(m));
    nSel = nnz(sel);

    TmMode = Tm(sel, :);
    TmMode.modeId = repmat(ids(m), nSel, 1);
    TmMode.slopePerMin = slopePerMin(sel);
    TmMode.sourceRow = sourceRow(sel);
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
modeInfo.method = method;
modeInfo.thrRise_perMin = thrRise;
modeInfo.thrFall_perMin = thrFall;
modeInfo.thrFallExit_perMin = thrFallExit;
modeInfo.thrRiseSlow_perMin = thrRiseSlow;
modeInfo.thrRiseFast_perMin = thrRiseFast;
modeInfo.steadyBand_perMin = [bandLo bandHi];
modeInfo.sigmaSlope_perMin = sigmaS;
modeInfo.medianSlope_perMin = medS;
modeInfo.slopePerMin = slopePerMin;
modeInfo.smoothedLevel = xs;
modeInfo.smoothWin = m3.smoothWin;
modeInfo.derivWin = m3.derivWin;
modeInfo.summary = summary;
modeInfo.Tmode = Tmode;
modeInfo.sourceRow = sourceRow;

%% --- Report ---
fprintf('\n=== Stage 4: three-mode segmentation of %s (method = %s) ===\n', lvlName, method);
fprintf('Robust slope scale sigma = %.4f units/min.\n', sigmaS);
if strcmpi(method, 'band')
    fprintf('Steady corridor: [%.4f, %.4f] units/min (sigma-limits: rise +%.4f, fall -%.4f).\n', ...
        bandLo, bandHi, thrRise, thrFall);
else
    fprintf('Thresholds: rise enter +%.4f (slow) / +%.4f (fast), exit +%.4f; fall enter -%.4f, exit -%.4f units/min.\n', ...
        thrRiseSlow, thrRiseFast, thrRiseSlow, thrFall, thrFallExit);
end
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
try
    writetable(summary, fullfile(cfg.resultsDir, 'mode_summary.csv'));
    for m = 1:numel(ids)
        if ~isempty(Tmode{m})
            fname = sprintf('mode_%d_%s.csv', ids(m), names{m});
            writetable(Tmode{m}, fullfile(cfg.resultsDir, fname));
        end
    end
    S.modeId = modeId;
    S.modeInfo = modeInfo;
    S.cacheVersion = cfg.cacheVersion;
    save(fullfile(cfg.resultsDir, 'stage_04.mat'), '-struct', 'S');
    save(fullfile(cfg.resultsDir, 'mode_tables.mat'), 'Tmode', 'names', 'ids', 'modeId', 'slopePerMin', 'sourceRow');
catch ME
    warning('s04:SaveError', 'Failed to save Stage 4 results: %s', ME.message);
end

%% --- Visualization ---
colors = [0.15 0.60 0.15; 0.85 0.10 0.10; 0.10 0.35 0.85];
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
title(sprintf('Stage 4: %s segmentation into three operating modes (%s)', lvlName, method), ...
    'Interpreter', 'none');
xlabel('Source observation index (15 s sampling)');
ylabel('Level');
grid on;
legend('show', 'Location', 'best');

nexttile;
hold on;
if strcmpi(method, 'band')
    plot(nan, nan, '--', 'Color', colors(2, :), 'DisplayName', sprintf('+%.3g band edge', bandHi));
    plot(nan, nan, '--', 'Color', colors(3, :), 'DisplayName', sprintf('-%.3g band edge', bandLo));
else
    plot(nan, nan, '--', 'Color', colors(2, :), 'DisplayName', sprintf('+%.3g rise enter', thrRiseSlow));
    plot(nan, nan, '-.', 'Color', colors(2, :), 'DisplayName', sprintf('+%.3g rise fast', thrRiseFast));
    plot(nan, nan, '--', 'Color', colors(3, :), 'DisplayName', sprintf('-%.3g fall enter', thrFall));
    plot(nan, nan, '-.', 'Color', colors(3, :), 'DisplayName', sprintf('-%.3g fall exit', thrFallExit));
end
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

try
    save_plot_files(fig, cfg.resultsDir, 'fig04_mode_mask');
catch ME
    warning('s04:PlotSaveError', 'Failed to save Stage 4 figure: %s', ME.message);
end
close(fig);
end

function modeId = assignHysteresis(s, bad, thrRiseSlow, thrRiseFast, thrFall, thrFallExit)
n = numel(s);
modeId = ones(n, 1);
state = 1;
for i = 1:n
    if bad(i)
        state = 1;
        modeId(i) = 0;
        continue;
    end
    switch state
        case 1
            if s(i) > thrRiseSlow
                state = 2;
            elseif s(i) < -thrFall
                state = 3;
            end
        case 2
            if s(i) < thrRiseSlow
                state = 1;
            end
        case 3
            if s(i) > -thrFallExit
                state = 1;
            end
    end
    modeId(i) = state;
end

d = [true; diff(modeId) ~= 0];
rs = find(d);
re = [rs(2:end) - 1; n];
for r = 1:numel(rs)
    if modeId(rs(r)) ~= 2
        continue;
    end
    seg = rs(r):re(r);
    if any(s(seg) > thrRiseFast)
        modeId(seg) = 2;
    end
end
end

function modeId = mergeShortRuns(modeId, minRun)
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
end
end