function report = make_fault_copies()
% MAKE_FAULT_COPIES Create two semi-synthetic fault copies of source data.
%
% Fault 1: first-stage membrane fouling
%   E decreases, M increases, D remains unchanged.
%
% Fault 2: insufficient raw-water supply
%   B and C decrease.
%
% Important:
%   - source workbook is not modified;
%   - train and validation observations remain unchanged;
%   - perturbations are applied only inside a selected working test segment;
%   - all changes are linear additive perturbations:
%
%       x_fault(t) = x_source(t) + A * r(t)
%
%   where r(t) grows from 0 to 1 and then remains equal to 1.

projectRoot = fileparts(mfilename('fullpath'));
if isempty(projectRoot)
    projectRoot = pwd;
end

cfg = config();

sourceFile = fullfile(projectRoot, cfg.dataDir, cfg.dataFile);

fault1File = fullfile(projectRoot, cfg.dataDir, ...
    '1-5000_fault1_membrane.xlsx');
fault2File = fullfile(projectRoot, cfg.dataDir, ...
    '1-5000_fault2_low_feed.xlsx');

resultsDir = fullfile(projectRoot, cfg.resultsDir);
if ~isfolder(resultsDir)
    mkdir(resultsDir);
end

%% Read source data

if ~isfile(sourceFile)
    error('FaultInjection:SourceNotFound', ...
        'Source workbook not found: %s', sourceFile);
end

X0 = readmatrix(sourceFile, 'Sheet', cfg.sheetName);

[nRows, nCols] = size(X0);

if nCols ~= cfg.nCols
    error('FaultInjection:ColumnCount', ...
        'Expected %d columns, found %d.', cfg.nCols, nCols);
end

if nRows ~= 5000
    error('FaultInjection:UnexpectedRowCount', ...
        ['This scenario was configured for the current 5000-row workbook. ', ...
         'Found %d rows.'], nRows);
end

% Excel columns:
B = 2;
C = 3;
D = 4;
E = 5;
M = 13;

%% Verify chronological test start

nRetained = nRows - cfg.startSample + 1;

nTrainTime = floor(cfg.splitRatio(1) * nRetained);
nValTime   = floor(cfg.splitRatio(2) * nRetained);

% Original workbook row number, not the retained-table index.
testStart = cfg.startSample + nTrainTime + nValTime;

% For the current workbook testStart must be 4090.
fprintf('Test block starts at source row %d.\n', testStart);

%% Scenario window

% Twenty samples = five minutes at the configured sampling interval.
nPersist = cfg.persist.win;

refRows = testStart:(testStart + nPersist - 1);  % 4090:4109
t0 = refRows(end) + 1;                          % 4110

% Last row of the selected continuous first-stage working segment.
tEnd = 4396;

% Twenty samples remain after the end of the linear ramp.
t1 = tEnd - nPersist;                           % 4376

if t0 <= refRows(end) || t1 <= t0 || tEnd >= nRows
    error('FaultInjection:BadScenarioWindow', ...
        'Invalid scenario boundaries.');
end

plateauRows = (t1 + 1):tEnd;
workRows = refRows(1):tEnd;

fprintf('Reference rows: %d:%d\n', refRows(1), refRows(end));
fprintf('Linear ramp:    %d:%d\n', t0, t1);
fprintf('Plateau:        %d:%d\n', plateauRows(1), plateauRows(end));

%% Validate that the selected segment represents first-stage operation

if any(~isfinite(X0(workRows, :)), 'all')
    error('FaultInjection:NonFiniteData', ...
        'The selected working segment contains non-finite values.');
end

% These checks prevent applying the scenario to a stopped/depressurised part.
if any(X0(workRows, B) <= 0.5) || any(X0(workRows, C) <= 0.5)
    error('FaultInjection:UnexpectedFeedState', ...
        'B or C leaves the expected working range inside the scenario.');
end

if any(X0(workRows, D) <= 2) || any(X0(workRows, E) <= 2)
    error('FaultInjection:UnexpectedMembraneState', ...
        'D or E indicates a stop/transition inside the scenario.');
end

%% Build the common linear ramp

r = zeros(nRows, 1);

% r(t0) = 0, r(t1) = 1.
r(t0:t1) = linspace(0, 1, t1 - t0 + 1).';

% Hold maximum deviation until the end of the scenario.
r((t1 + 1):tEnd) = 1;

% Outside t0:tEnd the multiplier remains zero.

%% Determine amplitudes from source data and documented operating limits

% Medians of the unchanged pre-fault reference window.
referenceMedian = median(X0(refRows, :), 1, 'omitnan');

% Targets from the table of operating zones:
% E = 1 bar: lower exploitation limit;
% M = 7: upper exploitation limit in archive units;
% B = C = 1 bar: lower exploitation limit.
targetE = 1.0;
targetM = 7.0;
targetB = 1.0;
targetC = 1.0;

ampE = targetE - referenceMedian(E);
ampM = targetM - referenceMedian(M);
ampB = targetB - referenceMedian(B);
ampC = targetC - referenceMedian(C);

%% Fault copy 1: first-stage membrane fouling

X1 = X0;

% D is deliberately unchanged.
X1(:, E) = X0(:, E) + ampE .* r;
X1(:, M) = X0(:, M) + ampM .* r;

%% Fault copy 2: insufficient raw-water supply

X2 = X0;

X2(:, B) = X0(:, B) + ampB .* r;
X2(:, C) = X0(:, C) + ampC .* r;

%% Verify that only permitted cells changed

verifyChanges(X0, X1, [E M], t0, tEnd, 'Fault 1');
verifyChanges(X0, X2, [B C], t0, tEnd, 'Fault 2');

% Check configured physical limits.
checkPhysicalRange(X1, cfg, [E M], 'Fault 1');
checkPhysicalRange(X2, cfg, [B C], 'Fault 2');

%% Write copies; preserve the original workbook

copyfile(sourceFile, fault1File, 'f');
writematrix(X1, fault1File, ...
    'Sheet', cfg.sheetName, 'Range', 'A1');

copyfile(sourceFile, fault2File, 'f');
writematrix(X2, fault2File, ...
    'Sheet', cfg.sheetName, 'Range', 'A1');

%% Build an audit report

scenario = [
    "Fault 1: membrane fouling";
    "Fault 1: membrane fouling";
    "Fault 2: insufficient feed";
    "Fault 2: insufficient feed"
    ];

outputFile = [
    string(fault1File);
    string(fault1File);
    string(fault2File);
    string(fault2File)
    ];

channel = ["E"; "M"; "B"; "C"];

baselineMedian = [
    referenceMedian(E);
    referenceMedian(M);
    referenceMedian(B);
    referenceMedian(C)
    ];

targetValue = [targetE; targetM; targetB; targetC];
amplitude   = [ampE; ampM; ampB; ampC];

plateauMin = [
    min(X1(plateauRows, E));
    min(X1(plateauRows, M));
    min(X2(plateauRows, B));
    min(X2(plateauRows, C))
    ];

plateauMedian = [
    median(X1(plateauRows, E));
    median(X1(plateauRows, M));
    median(X2(plateauRows, B));
    median(X2(plateauRows, C))
    ];

plateauMax = [
    max(X1(plateauRows, E));
    max(X1(plateauRows, M));
    max(X2(plateauRows, B));
    max(X2(plateauRows, C))
    ];

rowRampStart = repmat(t0, 4, 1);
rowRampEnd   = repmat(t1, 4, 1);
rowEventEnd  = repmat(tEnd, 4, 1);

report = table( ...
    scenario, outputFile, channel, ...
    baselineMedian, targetValue, amplitude, ...
    plateauMin, plateauMedian, plateauMax, ...
    rowRampStart, rowRampEnd, rowEventEnd);

writetable(report, ...
    fullfile(resultsDir, 'fault_injection_report.csv'));

save(fullfile(resultsDir, 'fault_injection_report.mat'), ...
    'report', 'refRows', 't0', 't1', 'tEnd', ...
    'ampE', 'ampM', 'ampB', 'ampC');

%% Additional pressure-difference diagnostics

dp1Base = median(X0(refRows, D) - X0(refRows, E));
dp1Fault = median(X1(plateauRows, D) - X1(plateauRows, E));

fprintf('\nFault copies created:\n');
fprintf('  %s\n', fault1File);
fprintf('  %s\n', fault2File);

fprintf('\nFault 1 amplitudes:\n');
fprintf('  A_E = %.6f bar\n', ampE);
fprintf('  A_M = %.6f archive units\n', ampM);
fprintf('  D-E: baseline median %.6f, fault plateau median %.6f bar\n', ...
    dp1Base, dp1Fault);

fprintf('\nFault 2 amplitudes:\n');
fprintf('  A_B = %.6f bar\n', ampB);
fprintf('  A_C = %.6f bar\n', ampC);

fprintf('\nAudit report:\n%s\n', ...
    fullfile(resultsDir, 'fault_injection_report.csv'));

disp(report);

end


function verifyChanges(X0, X1, allowedCols, t0, tEnd, caseName)
% Verify that all cells outside the selected scenario remain unchanged.

[nRows, nCols] = size(X0);
delta = X1 - X0;
outsideRows = [1:(t0 - 1), (tEnd + 1):nRows];

for j = 1:nCols
    if ~ismember(j, allowedCols)
        if any(delta(:, j) ~= 0)
            error('FaultInjection:UnexpectedColumnChange', ...
                '%s: column %d was not allowed to change.', caseName, j);
        end
    else
        if any(delta(outsideRows, j) ~= 0)
            error('FaultInjection:ChangeOutsideEvent', ...
                '%s: column %d changed outside the scenario.', caseName, j);
        end
    end
end

end


function checkPhysicalRange(X, cfg, cols, caseName)
% Check modified channels against configured physical limits.

for j = cols
    lower = cfg.physRange(j, 1);
    upper = cfg.physRange(j, 2);

    bad = (X(:, j) < lower) | (X(:, j) > upper);

    if any(bad)
        error('FaultInjection:PhysicalRange', ...
            ['%s: column %d leaves the configured physical range. ', ...
             'First problematic source row: %d.'], ...
            caseName, j, find(bad, 1, 'first'));
    end
end

end