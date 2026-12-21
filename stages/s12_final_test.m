function fin = s12_final_test(model, thr, cfg, split, modeLabel)
% S12_FINAL_TEST Evaluate the frozen per-mode PCA model on independent test
% observations of the same mode.

if nargin < 5 || isempty(modeLabel)
    modeLabel = 'mode';
end

if ~isfolder(cfg.resultsDir)
    mkdir(cfg.resultsDir);
end

validStats = isfinite(model.statTest.T2) & isfinite(model.statTest.Q);
validPositions = find(validStats);

T2test = model.statTest.T2(validStats);
Qtest = model.statTest.Q(validStats);
idxTestGlobal = split.idxTestGlobal(validStats);   % workbook row numbers

exc = T2test > thr.T2 | Qtest > thr.Q;
[alarm, events] = persistenceRule(exc, cfg, idxTestGlobal);

nTest = numel(T2test);
if nTest == 0
    error('s12:NoValidTestRows', ...
        'No complete PCA statistics are available in the test block.');
end

fin.modeLabel = modeLabel;
fin.nTest = nTest;
fin.nSelectedTest = numel(split.idxTest);
fin.validSampleHours = nTest * cfg.dt / 3600;
fin.testBlockHours = split.nTimeTest * cfg.dt / 3600;
fin.testHours = fin.testBlockHours;
fin.hours = fin.testBlockHours;
fin.fracExcT2 = mean(T2test > thr.T2);
fin.fracExcQ = mean(Qtest > thr.Q);
fin.nAlarms = nnz(alarm);
fin.alarmsPerHour = fin.nAlarms / max(fin.hours, eps);
fin.events = events;
fin.thr = thr;
fin.modelK = model.k;
fin.disclaimer = thr.disclaimer;

%% Build event table using original workbook sample numbers
% events(j).start/end are LOCAL positions within the test arrays; the bounds
% check is performed in local coordinates, then mapped to global samples.
nEvents = numel(events);
startSample = zeros(nEvents, 1);
endSample = zeros(nEvents, 1);
elapsedStartMin = zeros(nEvents, 1);
durMin = zeros(nEvents, 1);
T2m = zeros(nEvents, 1);
Qm = zeros(nEvents, 1);

for j = 1:nEvents
    s = events(j).start;
    e = events(j).end;
    if s < 1 || e > nTest || s > e
        error('s12:InvalidEventIndex', 'Event %d contains invalid observation indices.', j);
    end
    globalStart = idxTestGlobal(s);
    globalEnd = idxTestGlobal(e);
    startSample(j) = cfg.startSample + globalStart - 1;
    endSample(j) = cfg.startSample + globalEnd - 1;
    elapsedStartMin(j) = (globalStart - 1) * cfg.dt / 60;
    durMin(j) = (e - s + 1) * cfg.dt / 60;
    T2m(j) = max(T2test(s:e), [], 'omitnan');
    Qm(j) = max(Qtest(s:e), [], 'omitnan');
end

Tevt = table(startSample, endSample, elapsedStartMin, durMin, T2m, Qm, ...
    'VariableNames', ...
    {'startSample', 'endSample', 'elapsedStartMin', 'durMin', 'T2max', 'Qmax'});
fin.eventsTable = Tevt;

writetable(Tevt, fullfile(cfg.resultsDir, sprintf('events_test_%s.csv', modeLabel)));

fprintf('\n=== Stage 12 [%s]: frozen-model test ===\n', modeLabel);
fprintf('Valid test observations: %d; complete test rows selected: %d.\n', ...
    nTest, fin.nSelectedTest);
fprintf('Full test-block time: %.2f h; complete-sample exposure: %.2f h.\n', ...
    fin.testBlockHours, fin.validSampleHours);
fprintf('Threshold exceedances: T2 %.2f%%, Q %.2f%%.\n', ...
    100 * fin.fracExcT2, 100 * fin.fracExcQ);
fprintf('Persistent alarms: %d (%.2f per elapsed test hour); events: %d.\n', ...
    fin.nAlarms, fin.alarmsPerHour, height(Tevt));

%% Plot test statistics (local test positions on the x axis)
fig = figure('Visible', 'off', 'Color', 'w');
tiledlayout(2, 1);

nexttile;
plot(model.statTest.T2, 'b', 'LineWidth', 0.8);
hold on;
yline(thr.T2, '--r', 'thr_{T2}');
alarmPlotPositions = validPositions(alarm);
plot(alarmPlotPositions, model.statTest.T2(alarmPlotPositions), ...
    'rv', 'MarkerFaceColor', 'r');
title(sprintf('Test [%s]: Hotelling T^2', modeLabel), 'Interpreter', 'none');
ylabel('T^2');
grid on;

nexttile;
plot(model.statTest.Q, 'b', 'LineWidth', 0.8);
hold on;
yline(thr.Q, '--r', 'thr_Q');
plot(alarmPlotPositions, model.statTest.Q(alarmPlotPositions), ...
    'rv', 'MarkerFaceColor', 'r');
title(sprintf('Test [%s]: residual Q (SPE)', modeLabel), 'Interpreter', 'none');
xlabel('Complete test observation index');
ylabel('Q');
grid on;

exportgraphics(fig, fullfile(cfg.resultsDir, ...
    sprintf('fig12_final_test_%s.png', modeLabel)), 'Resolution', 150);
savefig(fig, fullfile(cfg.resultsDir, sprintf('fig12_final_test_%s.fig', modeLabel)));
close(fig);

S.fin = fin;
S.cacheVersion = cfg.cacheVersion;
save(fullfile(cfg.resultsDir, sprintf('stage_12_%s.mat', modeLabel)), '-struct', 'S');
end