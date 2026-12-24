function [modeId, modeInfo] = s04_mode_mask(Tm, cfg)
% S04_MODE_MASK Segment the record into three operating modes on the tank level.
%
%   Modes (intermediate tank level L_mid, column A):
%       1 = steady (level approximately constant)
%       2 = rise   (level increasing)
%       3 = fall   (level decreasing)
%       0 = unknown / invalid (missing level or undefined trend)
%
%   Algorithm (v3, two approaches selectable via cfg.mode3.method):
%
%     'slope' (default, approach A: soft fall + adaptive rise)
%       1. Robust smoothing of the level (moving median + moving mean).
%       2. Local trend = slope of the least-squares line inside a sliding
%          window centered at the current sample, level units per minute.
%       3. Asymmetric/hysteresis thresholds:
%            fall:  enter at -thrFall, exit at -thrFallExit (soft)
%            rise:  enter at +thrRiseSlow (catches slow ramps), exit at
%                   +thrRiseSlow; fast sub-run (> thrRiseFast) inside a
%                   rise keeps the whole run labelled rise.
%          sigma is the robust MAD scale of the trend over the record.
%       4. Morphological cleanup: short gaps inside one mode are closed,
%          short runs are merged into their longer neighbours.
%
%     'band' (approach B: explicit steady corridor)
%       Steady is defined as an explicit slope band
%           steadyBand = [sMin, sMax]  (level units per minute).
%       Everything below sMin -> fall, above sMax -> rise.
%       The band is intersected with the sigma-based thresholds so that
%       extreme noise still cannot create spurious modes.
%
%   Outputs:
%       modeId   - n x 1 vector of mode ids per source observation.
%       modeInfo - struct with thresholds, per-mode statistics, the summary
%                  table (modeInfo.summary) and per-mode data tables
%                  (modeInfo.Tmode, one table per mode). Each Tmode{m}
%                  contains all 13 source columns plus modeId, slopePerMin
%                  and sourceRow (original Excel row number).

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

% Rise/fall sigma multipliers (with fallbacks)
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

% Steady band (approach B)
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
    % Approach B: explicit steady corridor, sign decides outside
    modeId(slopePerMin > bandHi) = 2;   % rise
    modeId(slopePerMin < bandLo) = 3;   % fall
else
    % Approach A: hysteresis state machine
    modeId = assignHysteresis(slopePerMin, bad, thrRiseSlow, thrRiseFast, thrFall, thrFallExit);
end

modeId(bad) = 0;
if ~isempty(m3.levelMin)
    modeId(x < m3.levelMin) = 0;
end

%% --- Morphological cleanup ---
modeId = closeShortGaps(modeId, m3.closeGap);
modeId = mergeShortRuns(modeId, m3.minRun);
modeId(bad) = 0;   % invalid observations stay invalid

%% --- Source Excel row numbers (1-based, including header offset) ---
% cfg.startSample is the first numeric data row in the Excel sheet.
% Observation i (1-based within retained data) corresponds to Excel row
% cfg.startSample + i - 1.
sourceRow = (cfg.startSample + (0:n-1)).';

% --- Trim mode boundaries to remove transition artifacts ---
trimK = 3;  % число точек для удаления с каждой границы (настройте: 2-5)

if trimK > 0
    modeIdTrim = modeId;  % копия для модификации
    
    % Находим границы режимов
    d = [true; diff(modeId) ~= 0];
    rs = find(d);  % начала участков
    re = [rs(2:end)-1; n];  % концы участков
    
    for i = 1:numel(rs)
        if modeId(rs(i)) == 0  % пропускаем invalid
            continue;
        end
        segLen = re(i) - rs(i) + 1;
        if segLen > 2*trimK  % защита от слишком коротких участков
            % Помечаем граничные точки как invalid (0)
            modeIdTrim(rs(i):rs(i)+trimK-1) = 0;
            modeIdTrim(re(i)-trimK+1:re(i)) = 0;
        end
    end
    
    % Обновляем modeId
    modeId = modeIdTrim;
    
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
modeInfo.sourceRow = sourceRow;   % n x 1, original Excel row per observation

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
writetable(summary, fullfile(cfg.resultsDir, 'mode_summary.csv'));

% Save per-mode tables as separate CSV files (all 13 columns + modeId + slopePerMin + sourceRow)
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

exportgraphics(fig, fullfile(cfg.resultsDir, 'fig04_mode_mask.png'), 'Resolution', 150);
savefig(fig, fullfile(cfg.resultsDir, 'fig04_mode_mask.fig'));
close(fig);
end

function modeId = assignHysteresis(s, bad, thrRiseSlow, thrRiseFast, thrFall, thrFallExit)
% ASSIGNHYSTERESIS Label modes with enter/exit thresholds and fast-run hold.
%   State machine per sample:
%     steady -> rise  when s > thrRiseSlow
%     steady -> fall  when s < -thrFall
%     rise   -> steady when s < thrRiseSlow (hysteresis: slow threshold)
%     fall   -> steady when s > -thrFallExit
%   Additionally, any sample with s > thrRiseFast inside a rise run keeps
%   the surrounding slow samples of the same run labelled rise (prevents
%   splitting a refill into steady pieces when the pump changes speed).
n = numel(s);
modeId = ones(n, 1);
state = 1; % start steady
for i = 1:n
    if bad(i)
        state = 1;
        modeId(i) = 0;
        continue;
    end
    switch state
        case 1 % steady
            if s(i) > thrRiseSlow
                state = 2;
            elseif s(i) < -thrFall
                state = 3;
            end
        case 2 % rise
            if s(i) < thrRiseSlow
                state = 1;
            end
        case 3 % fall
            if s(i) > -thrFallExit
                state = 1;
            end
    end
    modeId(i) = state;
end

% Fast-run hold: within each rise run, samples above thrRiseFast are kept;
% neighbours of the same run that dipped below thrRiseSlow are pulled back
% into rise if the run contains at least one fast sample.
d = [true; diff(modeId) ~= 0];
rs = find(d);
re = [rs(2:end) - 1; n];
for r = 1:numel(rs)
    if modeId(rs(r)) ~= 2
        continue;
    end
    seg = rs(r):re(r);
    if any(s(seg) > thrRiseFast)
        % extend rise over internal slow dips
        modeId(seg) = 2;
    end
end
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