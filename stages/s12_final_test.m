function fin = s12_final_test(model, thr, cfg, split, modeLabel)
%S12_FINAL_TEST  Evaluate the frozen per-mode PCA model on clean test data.
%
%   fin = s12_final_test(model, thr, cfg, split, modeLabel)
%
% Called from main.m after s09/s10/s11.  Do NOT run this file alone:
% it needs the mode-specific model, thresholds and time-split produced
% by the earlier stages.
%
% The test block is HEALTHY data (no injected faults).  Reported metrics:
%   - raw point-wise exceedance rates for T2 and Q
%   - operational false-alarm rate after the persistence rule
%   - number of distinct false-alarm events, alarms per hour
%
% Precision / Recall / F1 are NOT defined here (no fault labels).
% Those come from evaluate_fault_pca on the synthetic fault workbooks.
%
% Expected ranges on healthy test (soft guidelines):
%   fracExcT2, fracExcQ   nominal upper-tail probability ~1% at 99% confidence
%                         soft upper bound = 3 x nominal
%   FAR_persist           ideally ~0, soft max 1% of test points
%   nEvents               ideally 0,  soft max 2
%   alarmsPerHour         ideally ~0, soft max 1 / h
%
% Writes under cfg.resultsDir:
%   events_test_<mode>.csv
%   metrics_test_<mode>.csv
%   fig12_final_test_<mode>.png / .fig
%   stage_12_<mode>.mat
%
% Compatible with MATLAB R2022a.

if nargin < 5 || isempty(modeLabel)
    modeLabel = 'mode';
end

if nargin < 4
    error('s12:NotEnoughArgs', [ ...
        's12_final_test requires 5 inputs: model, thr, cfg, split, modeLabel.\n', ...
        'Run main (or main(''-r'',''%s'')) — do not execute this file alone.'], ...
        modeLabel);
end

if ~isfolder(cfg.resultsDir)
    mkdir(cfg.resultsDir);
end

%% ---- complete test statistics ------------------------------------------
validStats     = isfinite(model.statTest.T2) & isfinite(model.statTest.Q);
validPositions = find(validStats);

T2test        = model.statTest.T2(validStats);
Qtest         = model.statTest.Q(validStats);
idxTestGlobal = split.idxTestGlobal(validStats);   % workbook row numbers

nTest = numel(T2test);
if nTest == 0
    error('s12:NoValidTestRows', ...
        'No complete PCA statistics are available in the test block.');
end

%% ---- raw exceedances + persistence -------------------------------------
exc = (T2test > thr.T2) | (Qtest > thr.Q);
[alarm, events] = persistenceRule(exc, cfg, idxTestGlobal);

%% ---- core rates --------------------------------------------------------
fin.modeLabel        = modeLabel;
fin.nTest            = nTest;
fin.nSelectedTest    = numel(split.idxTest);
fin.nQualityExcludedTrain = split.nQualityExcludedTrain;
fin.nQualityExcludedTest  = split.nQualityExcludedTest;
fin.validSampleHours = nTest * cfg.dt / 3600;
fin.testBlockHours   = split.nTimeTest * cfg.dt / 3600;
fin.testHours        = fin.testBlockHours;
fin.hours            = fin.testBlockHours;

fin.fracExcT2   = mean(T2test > thr.T2);
fin.fracExcQ    = mean(Qtest  > thr.Q);
fin.fracExcAny  = mean(exc);

fin.nAlarms       = nnz(alarm);
fin.FAR_persist   = fin.nAlarms / nTest;
fin.alarmsPerHour = fin.nAlarms / max(fin.hours, eps);

fin.events    = events;
fin.nEvents   = numel(events);
fin.thr       = thr;
fin.modelK    = model.k;
fin.disclaimer = thr.disclaimer;

%% ---- event table (workbook sample numbers) -----------------------------
nEvents         = numel(events);
startSample     = zeros(nEvents, 1);
endSample       = zeros(nEvents, 1);
elapsedStartMin = zeros(nEvents, 1);
durMin          = zeros(nEvents, 1);
T2m             = zeros(nEvents, 1);
Qm              = zeros(nEvents, 1);

for j = 1:nEvents
    s = events(j).start;
    e = events(j).end;
    if s < 1 || e > nTest || s > e
        error('s12:InvalidEventIndex', ...
            'Event %d contains invalid observation indices.', j);
    end
    globalStart = idxTestGlobal(s);
    globalEnd   = idxTestGlobal(e);
    % idxTestGlobal already holds source workbook rows (see s07)
    startSample(j)     = globalStart;
    endSample(j)       = globalEnd;
    elapsedStartMin(j) = (globalStart - cfg.startSample) * cfg.dt / 60;
    durMin(j)          = (e - s + 1) * cfg.dt / 60;
    T2m(j)             = max(T2test(s:e), [], 'omitnan');
    Qm(j)              = max(Qtest(s:e),  [], 'omitnan');
end

Tevt = table(startSample, endSample, elapsedStartMin, durMin, T2m, Qm, ...
    'VariableNames', ...
    {'startSample','endSample','elapsedStartMin','durMin','T2max','Qmax'});
fin.eventsTable = Tevt;
writetable(Tevt, fullfile(cfg.resultsDir, ...
    sprintf('events_test_%s.csv', modeLabel)));

%% ---- pass / soft-warn criteria (healthy data only) ---------------------
pct        = getCfg(cfg, 'thrPercentile', 99);
nominalFAR = max(0, (100 - pct) / 100);   % e.g. 0.01 at 99th pct
tolFactor  = 3;
rawLimit   = tolFactor * nominalFAR;      % soft upper bound on raw FAR

persistLimit  = 0.01;   % 1% of test points after persistence
maxEventsSoft = 2;
maxAlarmsPerH = 1.0;    % per elapsed test hour

fin.criteria = struct( ...
    'nominalFAR_raw',   nominalFAR, ...
    'rawLimit',         rawLimit, ...
    'persistLimit',     persistLimit, ...
    'maxEventsSoft',    maxEventsSoft, ...
    'maxAlarmsPerHour', maxAlarmsPerH);

passRawT2    = fin.fracExcT2    <= rawLimit;
passRawQ     = fin.fracExcQ     <= rawLimit;
passPersist  = fin.FAR_persist  <= persistLimit;
passEvents   = fin.nEvents      <= maxEventsSoft;
passRate     = fin.alarmsPerHour <= maxAlarmsPerH;

fin.pass = struct( ...
    'rawT2',         passRawT2, ...
    'rawQ',          passRawQ, ...
    'persistFAR',    passPersist, ...
    'nEvents',       passEvents, ...
    'alarmsPerHour', passRate, ...
    'overall',       passRawT2 && passRawQ && passPersist);

%% ---- metrics table (one row per mode) ----------------------------------
Tmet = table( ...
    string(modeLabel), fin.nTest, ...
    fin.nQualityExcludedTrain, fin.nQualityExcludedTest, fin.modelK, ...
    thr.T2, thr.Q, pct, ...
    fin.fracExcT2, fin.fracExcQ, fin.fracExcAny, ...
    fin.nAlarms, fin.FAR_persist, fin.alarmsPerHour, fin.nEvents, ...
    passRawT2, passRawQ, passPersist, passEvents, passRate, fin.pass.overall, ...
    'VariableNames', { ...
        'mode', 'nTest', 'nQualityExcludedTrain', 'nQualityExcludedTest', 'k', ...
        'uclT2', 'uclQ', 'thrPercentile', ...
        'fracExcT2', 'fracExcQ', 'fracExcAny', ...
        'nAlarmPts', 'FAR_persist', 'alarmsPerHour', 'nEvents', ...
        'pass_rawT2', 'pass_rawQ', 'pass_persistFAR', ...
        'pass_nEvents', 'pass_alarmsPerHour', 'pass_overall'});
fin.metricsTable = Tmet;
writetable(Tmet, fullfile(cfg.resultsDir, ...
    sprintf('metrics_test_%s.csv', modeLabel)));

%% ---- console report ----------------------------------------------------
fprintf('\n=== Stage 12 [%s]: frozen-model test (HEALTHY data) ===\n', modeLabel);
fprintf('Valid test observations: %d  (block time %.2f h, exposure %.2f h).\n', ...
    nTest, fin.testBlockHours, fin.validSampleHours);
fprintf('Excluded flagged PCA rows (implausible/spike): train=%d, test=%d.\n', ...
    fin.nQualityExcludedTrain, fin.nQualityExcludedTest);
fprintf('UCL: T2 = %.4g,  Q = %.4g  (%g%% confidence).\n', ...
    thr.T2, thr.Q, pct);

fprintf('\n-- Raw point-wise exceedances (before persistence) --\n');
fprintf('  fracExc T2  = %6.2f%%   [expect ~%.1f%%, soft max %.1f%%]  %s\n', ...
    100*fin.fracExcT2, 100*nominalFAR, 100*rawLimit, localPassStr(passRawT2));
fprintf('  fracExc Q   = %6.2f%%   [expect ~%.1f%%, soft max %.1f%%]  %s\n', ...
    100*fin.fracExcQ,  100*nominalFAR, 100*rawLimit, localPassStr(passRawQ));
fprintf('  fracExc any = %6.2f%%\n', 100*fin.fracExcAny);

fprintf('\n-- Persistent alarms (operational false-alarm rate) --\n');
fprintf('  alarm points     = %d / %d   FAR_persist = %.2f%%  [soft max %.1f%%]  %s\n', ...
    fin.nAlarms, nTest, 100*fin.FAR_persist, 100*persistLimit, ...
    localPassStr(passPersist));
fprintf('  alarms per hour  = %.2f      [soft max %.1f / h]  %s\n', ...
    fin.alarmsPerHour, maxAlarmsPerH, localPassStr(passRate));
fprintf('  distinct events  = %d        [soft max %d]  %s\n', ...
    fin.nEvents, maxEventsSoft, localPassStr(passEvents));

fprintf('\n-- Overall healthy-test verdict: %s --\n', localPassStr(fin.pass.overall));
fprintf(['Note: Precision / Recall / F1 are not defined on clean test data.\n', ...
         '      Compute them with evaluate_fault_pca on the fault workbooks.\n']);

if ~passRawT2 || ~passRawQ
    warning('s12:HighRawFAR', ...
        ['Mode %s: raw exceedance rate above soft limit. ', ...
        'Check confidence level, distribution assumptions, mode segmentation, or data quality.'], ...
        modeLabel);
end
if ~passPersist
    warning('s12:HighPersistFAR', ...
        ['Mode %s: persistent FAR above %.1f%%. ', ...
         'Inspect events_test_%s.csv and fig12_final_test_%s.png.'], ...
        modeLabel, 100*persistLimit, modeLabel, modeLabel);
end

%% ---- plot --------------------------------------------------------------
% Persist numeric results even if a graphics export fails.
S.fin = fin;
S.cacheVersion = cfg.cacheVersion;
save(fullfile(cfg.resultsDir, sprintf('stage_12_%s.mat', modeLabel)), ...
    '-struct', 'S');

try
fig = figure('Visible', 'off', 'Color', 'w');
tiledlayout(2, 1);

nexttile;
plot(model.statTest.T2, 'b', 'LineWidth', 0.8); hold on;
yline(thr.T2, '--r', 'UCL T^2', 'LineWidth', 1.5);
alarmPlotPositions = validPositions(alarm);
if ~isempty(alarmPlotPositions)
    plot(alarmPlotPositions, model.statTest.T2(alarmPlotPositions), ...
        'rv', 'MarkerFaceColor', 'r');
end
include_control_limit(gca, thr.T2);
title(sprintf('Test [%s]: Hotelling T^2  (healthy)', modeLabel), ...
    'Interpreter', 'none');
ylabel('T^2'); grid on;

nexttile;
plot(model.statTest.Q, 'b', 'LineWidth', 0.8); hold on;
yline(thr.Q, '--r', 'UCL Q', 'LineWidth', 1.5);
if ~isempty(alarmPlotPositions)
    plot(alarmPlotPositions, model.statTest.Q(alarmPlotPositions), ...
        'rv', 'MarkerFaceColor', 'r');
end
include_control_limit(gca, thr.Q);
title(sprintf('Test [%s]: residual Q (SPE)  (healthy)', modeLabel), ...
    'Interpreter', 'none');
xlabel('Complete test observation index');
ylabel('Q'); grid on;

save_plot_files(fig, cfg.resultsDir, sprintf('fig12_final_test_%s', modeLabel));
close(fig);
catch err
    if exist('fig', 'var') && isgraphics(fig)
        close(fig);
    end
    warning('s12:PlotFailed', 'Mode %s: metrics saved; plot failed: %s', modeLabel, err.message);
end
end

%% ========================================================================
function s = localPassStr(ok)
if ok
    s = '[PASS]';
else
    s = '[WARN]';
end
end
