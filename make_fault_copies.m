function report = make_fault_copies()
% MAKE_FAULT_COPIES  Create two semi-synthetic fault copies of the source workbook.
%
% Fault 1 - first-stage membrane fouling (1-5000_fault1_membrane.xlsx):
%   E  : decreases to the lower exploitation limit (1 bar);
%   M  : increases to the upper exploitation limit (7 archive units).
%   F is intentionally NOT shifted: its baseline (~0.2 bar) is far below
%   E's, so repeating E's absolute delta (~-3.7 bar) would drive F below
%   its physical range (see cfg.physRange, column F = [0, 0.472]).
%
% Fault 2 - insufficient raw-water supply (1-5000_fault2_low_feed.xlsx):
%   B,C,D: decrease by 30% of each channel's reference median;
%   G,H,I: decrease by 60% of each channel's reference median;
%   J,K  : decrease by 90% of each channel's reference median.
%
% Each output contains 100 ramp samples and 20 plateau samples (120 x 13).
% The plateau repeats the final ramp row for all 13 channels.
% The scenario window must be
% OPERATING (unit pressurised: B,C > 0.5 bar; D,E > 2 bar) and, whenever
% the mode mask is available, entirely inside one steady mode (id = 1).
% The mask is read from stage_04.mat; in the current pipeline modeId covers
% the RETAINED observations (rows cfg.startSample:5000, 4551 values), so
%       sourceRow = maskIndex + cfg.startSample - 1.
% The old all-rows mask (5000 values) is also accepted.
%
% The level-based mask cannot distinguish a STOPPED unit (tank level flat,
% stage pressures ~0) from an operating steady mode: in the current
% workbook every level-steady segment is a stopped period. The window
% search therefore always requires the operating state ON TOP of mode 1.
% If the default window 4110:4209 is not a steady operating run, the
% scenario is moved to the nearest qualifying run of at least minRunLen
% samples after the reference rows; if no steady operating run exists at
% all, it falls back to the nearest fully operating window and the loss of
% the steady-mode guarantee is reported (console, audit report note,
% saved steadyGuarantee flag).
%
% All perturbations are linear additive:
%   x_fault(t) = x_source(t) + A * r(t),   r: 0 -> 1 on the ramp, then 1.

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

% Excel column indices
B = 2;
C = 3;
D = 4;
E = 5;
F = 6;
G = 7;
H = 8;
I = 9;
J = 10;
K = 11;
M = 13;

%% Operating-state guard (indexed by source row)
% The RO unit must be pressurised on both stages while the scenario runs.
% The level-based mode mask alone labels stopped periods (stage pressures
% ~0, tank level flat) as steady, so every candidate window is checked
% against the working state as well. Thresholds mirror the validation
% block below.
opOK = all(isfinite(X0(:, [B C D E])), 2) & ...
       all(X0(:, [B C]) > 0.5, 2) & ...
       all(X0(:, [D E]) > 2, 2);

%% Load mode mask from stage_04 (optional but recommended)

% New pipeline (3 modes): modeId has one value per RETAINED observation
% (rows cfg.startSample:5000 -> 4551 values). Mapping to source rows:
%   sourceRow = maskIndex + maskOffset,  maskOffset = cfg.startSample - 1.
% The old all-rows mask (numel == nRows) is also accepted.
modeId = [];
maskOffset = 0;   % sourceRow = maskIndex + maskOffset

stage4File = fullfile(resultsDir, 'stage_04.mat');
if isfile(stage4File)
    S = load(stage4File, 'modeId');
    if isfield(S, 'modeId')
        if numel(S.modeId) == nRows
            % Old format: mask covers all source rows 1:5000.
            modeId = S.modeId(:);
            maskOffset = 0;
            fprintf('Mode mask covers all %d source rows.\n', nRows);
        elseif numel(S.modeId) == (nRows - cfg.startSample + 1)
            % Current format: mask covers retained rows cfg.startSample:5000.
            modeId = S.modeId(:);
            maskOffset = cfg.startSample - 1;
            fprintf(['Mode mask covers retained rows %d:%d ', ...
                     '(source row = mask index + %d).\n'], ...
                cfg.startSample, nRows, maskOffset);
        else
            warning('FaultInjection:ModeMaskSize', ...
                ['stage_04.mat modeId has %d entries (expected %d or %d); ', ...
                 'mode validation skipped.'], ...
                numel(S.modeId), nRows, nRows - cfg.startSample + 1);
        end
    end
else
    warning('FaultInjection:NoModeMask', ...
        'stage_04.mat not found; mode validation skipped. Run main first.');
end

%% Verify chronological test start

nRetained  = nRows - cfg.startSample + 1;   % 4551 in the current pipeline
nTrainTime = floor(cfg.splitRatio(1) * nRetained);

% Original workbook row number, not the retained-table index.
% Approximate test start on the full record; PCA splits within each mode.
testStart = cfg.startSample + nTrainTime;

fprintf('Test block starts at source row %d.\n', testStart);

%% Scenario window: 100-point ramp + 20-point plateau

nRamp     = 100;
nPersist  = 20;                       % Set to 30 for a 450 s plateau
nEvent    = nRamp + nPersist;
minRunLen = nEvent;                   % required steady-run length; set to
                                      % 287 here if a longer guard run
                                      % is required by the supervisor

% The global split boundary can fall during a stop. Select an operating
% reference window before placing the scenario.
refStart = findBestRun(opOK, 0, testStart - 1, testStart, 20);
if isempty(refStart)
    error('FaultInjection:NoReferenceRun', 'No operating reference window after the split.');
end
refRows      = refStart:(refStart + 20 - 1);
t0_default   = refRows(end) + 1;                      % 4110
tEnd_default = t0_default + nEvent - 1;               % 4209
t1_default   = tEnd_default - nPersist;               % 4189

if t0_default <= refRows(end) || t1_default <= t0_default || ...
        tEnd_default > nRows
    error('FaultInjection:BadScenarioWindow', ...
        'Invalid default scenario boundaries.');
end

%% Adjust the scenario window: operating state required, steady mode preferred

t0 = t0_default;
t1 = t1_default;
tEnd = tEnd_default;
windowAdjusted  = false;
steadyGuarantee = false;   % true only when the mask confirms mode 1

if ~isempty(modeId)
    % Source row of each mask entry; opOK is indexed by source row, so the
    % operating state is sampled at maskSrc.
    maskSrc  = (1:numel(modeId)).' + maskOffset;
    steadyOp = (modeId == 1) & opOK(maskSrc);

    idx0   = t0_default - maskOffset;
    idxEnd = tEnd_default - maskOffset;

    if idx0 >= 1 && idxEnd <= numel(modeId) && all(steadyOp(idx0:idxEnd))
        steadyGuarantee = true;
        fprintf(['Default scenario window %d:%d is entirely steady and ', ...
                 'operating.\n'], t0_default, tEnd_default);
    else
        fprintf(['Default window %d:%d is not a steady operating run; ', ...
                 'searching for the nearest one (>= %d samples) after ', ...
                 'the reference...\n'], ...
            t0_default, tEnd_default, minRunLen);

        bestStart = findBestRun(steadyOp, maskOffset, refRows(end), ...
                                t0_default, minRunLen);

        if ~isempty(bestStart)
            steadyGuarantee = true;
            t0 = bestStart;
            tEnd = t0 + nEvent - 1;
            t1 = tEnd - nPersist;
            windowAdjusted = true;
            fprintf(['Scenario moved to the nearest steady operating run: ', ...
                     'window %d:%d (ramp %d:%d, plateau %d:%d).\n'], ...
                t0, tEnd, t0, t1, t1 + 1, tEnd);
        else
            % No steady operating run exists after the reference rows (in
            % the current workbook every level-steady segment is a stopped
            % period). Fall back to the nearest fully operating window;
            % the steady-mode guarantee no longer holds and is reported.
            warning('FaultInjection:NoSteadyOperatingRun', ...
                ['No steady (mode 1) operating run of length >= %d exists ', ...
                 'after the reference rows. Falling back to the nearest ', ...
                 'operating window without the steady-mode guarantee.'], ...
                minRunLen);

            bestStart = findBestRun(opOK, 0, refRows(end), ...
                                    t0_default, nEvent);
            if isempty(bestStart)
                error('FaultInjection:NoOperatingRun', ...
                    ['No operating run of length >= %d exists after the ', ...
                     'reference rows; the scenario cannot be placed.'], ...
                    nEvent);
            end

            t0 = bestStart;
            tEnd = t0 + nEvent - 1;
            t1 = tEnd - nPersist;
            windowAdjusted = true;

            fprintf(['Scenario moved to the nearest operating run ', ...
                     '(steady mode unavailable): window %d:%d ', ...
                     '(ramp %d:%d, plateau %d:%d).\n'], ...
                t0, tEnd, t0, t1, t1 + 1, tEnd);
        end
    end
else
    fprintf(['Mode mask unavailable; default window %d:%d is checked ', ...
             'against the operating state only.\n'], ...
        t0_default, tEnd_default);

    if ~all(opOK(t0_default:tEnd_default))
        bestStart = findBestRun(opOK, 0, refRows(end), t0_default, nEvent);
        if isempty(bestStart)
            error('FaultInjection:NoOperatingRun', ...
                ['Default window %d:%d is not fully operating and no ', ...
                 'operating run of length >= %d exists after the ', ...
                 'reference rows.'], t0_default, tEnd_default, nEvent);
        end
        t0 = bestStart;
        tEnd = t0 + nEvent - 1;
        t1 = tEnd - nPersist;
        windowAdjusted = true;
        fprintf(['Scenario moved to the nearest operating run: window ', ...
                 '%d:%d (ramp %d:%d, plateau %d:%d).\n'], ...
            t0, tEnd, t0, t1, t1 + 1, tEnd);
    end
end

plateauRows = (t1 + 1):tEnd;
workRows    = [refRows, t0:tEnd];

fprintf('Reference rows: %d:%d\n', refRows(1), refRows(end));
fprintf('Linear ramp:    %d:%d (%d points)\n', t0, t1, t1 - t0 + 1);
fprintf('Plateau:        %d:%d (%d points)\n', ...
    plateauRows(1), plateauRows(end), numel(plateauRows));
if windowAdjusted
    fprintf('NOTE: scenario window was moved; see messages above.\n');
end
if ~steadyGuarantee
    fprintf(['NOTE: steady-mode guarantee is OFF for this scenario ', ...
             '(no steady operating run in the mask).\n']);
end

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

%% Build the common linear ramp profile

r = zeros(nRows, 1);

% r(t0) = 0, r(t1) = 1.
r(t0:t1) = linspace(0, 1, t1 - t0 + 1).';

% Hold maximum deviation until the end of the scenario.
r((t1 + 1):tEnd) = 1;

% Outside t0:tEnd the multiplier remains zero.

%% Determine amplitudes from the reference-window medians

refMed = median(X0(refRows, :), 1, 'omitnan');

% --- Fault 1: membrane fouling ---
% E -> 1 bar (lower exploitation limit); M -> 7 (upper exploitation limit).
% F stays unchanged: shifting it by E's delta would leave its physical
% range (F baseline ~0.2 bar vs. ampE ~-3.7 bar).
targetE = 1.0;
targetM = 7.0;

ampE = targetE - refMed(E);
ampM = targetM - refMed(M);

% --- Fault 2: insufficient feed ---
% Synthetic drops relative to each channel's own reference median.
dropBCD = 0.30;
dropGHI = 0.60;
dropJK  = 0.90;
ampB = -dropBCD * refMed(B);
ampC = -dropBCD * refMed(C);
ampD = -dropBCD * refMed(D);
ampG = -dropGHI * refMed(G);
ampH = -dropGHI * refMed(H);
ampI = -dropGHI * refMed(I);
ampJ = -dropJK * refMed(J);
ampK = -dropJK * refMed(K);

%% Fault copy 1: first-stage membrane fouling

X1 = X0;

X1(:, E) = X0(:, E) + ampE .* r;
X1(:, M) = X0(:, M) + ampM .* r;

%% Fault copy 2: insufficient raw-water supply

X2 = X0;

X2(:, B) = X0(:, B) + ampB .* r;
X2(:, C) = X0(:, C) + ampC .* r;
X2(:, D) = X0(:, D) + ampD .* r;
X2(:, G) = X0(:, G) + ampG .* r;
X2(:, H) = X0(:, H) + ampH .* r;
X2(:, I) = X0(:, I) + ampI .* r;
X2(:, J) = X0(:, J) + ampJ .* r;
X2(:, K) = X0(:, K) + ampK .* r;

%% Verify that only permitted cells changed

verifyChanges(X0, X1, [E M], t0, tEnd, 'Fault 1');
verifyChanges(X0, X2, [B C D G H I J K], t0, tEnd, 'Fault 2');

% Check configured physical limits for all modified channels.
checkPhysicalRange(X1, cfg, [E M], 'Fault 1');
checkPhysicalRange(X2, cfg, [B C D G H I J K], 'Fault 2');

%% Write only the ramp and plateau, without trailing source observations
outputRows = (t0:tEnd).';
Y1 = X1(outputRows, :);
Y2 = X2(outputRows, :);
Y1(nRamp+1:end, :) = repmat(Y1(nRamp, :), nPersist, 1);
Y2(nRamp+1:end, :) = repmat(Y2(nRamp, :), nPersist, 1);
assert(isequal(size(Y1), [nEvent cfg.nCols]));
assert(isequal(size(Y2), [nEvent cfg.nCols]));

% Fresh workbooks prevent old rows from remaining in the output files.
writeShortWorkbook(Y1, fault1File);
writeShortWorkbook(Y2, fault2File);

%% Build an audit report

cols   = [E M B C D G H I J K];
Xs     = [{Y1, Y1}, repmat({Y2}, 1, 8)];
ampAll = [ampE; ampM; ampB; ampC; ampD; ampG; ampH; ampI; ampJ; ampK];

scenario = [repmat("Fault 1: membrane fouling", 2, 1); ...
            repmat("Fault 2: insufficient feed", 8, 1)];

outputFile = [repmat(string(fault1File), 2, 1); ...
              repmat(string(fault2File), 8, 1)];

channel = ["E"; "M"; "B"; "C"; "D"; "G"; "H"; "I"; "J"; "K"];

baselineMedian = refMed(cols).';
targetValue    = baselineMedian + ampAll;

plateauMin    = zeros(numel(cols), 1);
plateauMedian = zeros(numel(cols), 1);
plateauMax    = zeros(numel(cols), 1);
for k = 1:numel(cols)
    v = Xs{k}(nRamp+1:end, cols(k));
    plateauMin(k)    = min(v);
    plateauMedian(k) = median(v);
    plateauMax(k)    = max(v);
end

rowRampStart = repmat(t0, numel(cols), 1);
rowRampEnd   = repmat(t1, numel(cols), 1);
rowEventEnd  = repmat(tEnd, numel(cols), 1);
windowMoved  = repmat(windowAdjusted, numel(cols), 1);

if windowAdjusted && steadyGuarantee
    note = repmat("moved to nearest steady operating run (see console)", numel(cols), 1);
elseif windowAdjusted
    note = repmat("moved to nearest operating run; NOT steady per mode mask (see console)", numel(cols), 1);
elseif ~steadyGuarantee
    note = repmat("default window; NOT steady per mode mask (no steady operating run)", numel(cols), 1);
else
    note = repmat("default window", numel(cols), 1);
end

report = table( ...
    scenario, outputFile, channel, ...
    baselineMedian, targetValue, ampAll, ...
    plateauMin, plateauMedian, plateauMax, ...
    rowRampStart, rowRampEnd, rowEventEnd, windowMoved, note, ...
    'VariableNames', { ...
    'scenario', 'outputFile', 'channel', ...
    'baselineMedian', 'targetValue', 'amplitude', ...
    'plateauMin', 'plateauMedian', 'plateauMax', ...
    'rowRampStart', 'rowRampEnd', 'rowEventEnd', ...
    'windowAdjusted', 'note'});

writetable(report, ...
    fullfile(resultsDir, 'fault_injection_report.csv'));

save(fullfile(resultsDir, 'fault_injection_report.mat'), ...
    'report', 'refRows', 't0', 't1', 'tEnd', 'windowAdjusted', ...
    'steadyGuarantee', 'nRamp', 'nPersist', 'outputRows', ...
    'ampE', 'ampM', 'ampB', 'ampC', 'ampD', ...
    'ampG', 'ampH', 'ampI', 'ampJ', 'ampK', 'maskOffset', 'minRunLen');

%% Pressure-difference diagnostics

dFE_base  = median(X0(refRows, F) - X0(refRows, E));
dFE_fault = median(Y1(nRamp+1:end, F) - Y1(nRamp+1:end, E));

dDE_base  = median(X0(refRows, D) - X0(refRows, E));
dDE_fault = median(Y1(nRamp+1:end, D) - Y1(nRamp+1:end, E));

dBC_base  = median(X0(refRows, B) - X0(refRows, C));
dBC_fault = median(Y2(nRamp+1:end, B) - Y2(nRamp+1:end, C));

dGH_base  = median(X0(refRows, G) - X0(refRows, H));
dGH_fault = median(Y2(nRamp+1:end, G) - Y2(nRamp+1:end, H));

dHI_base  = median(X0(refRows, H) - X0(refRows, I));
dHI_fault = median(Y2(nRamp+1:end, H) - Y2(nRamp+1:end, I));

fprintf('\nFault copies created:\n');
fprintf('  %s\n', fault1File);
fprintf('  %s\n', fault2File);

fprintf('\nFault 1 amplitudes:\n');
fprintf('  A_E = %.6f bar (E -> 1 bar)\n', ampE);
fprintf('  A_M = %.6f archive units (M -> 7)\n', ampM);
fprintf('  F unchanged (E''s delta would drive F below its physical range)\n');
fprintf('  F-E: baseline %.6f, fault plateau %.6f (|diff| = %.3e)\n', ...
    dFE_base, dFE_fault, abs(dFE_base - dFE_fault));
fprintf('  D-E: baseline %.6f, fault plateau %.6f bar (D unchanged)\n', ...
    dDE_base, dDE_fault);

fprintf('\nFault 2 amplitudes:\n');
fprintf('  B, C, D (%.0f%%): %.6f, %.6f, %.6f bar\n', 100*dropBCD, ampB, ampC, ampD);
fprintf('  G, H, I (%.0f%%): %.6f, %.6f, %.6f bar\n', 100*dropGHI, ampG, ampH, ampI);
fprintf('  J, K (%.0f%%): %.6f, %.6f bar\n', 100*dropJK, ampJ, ampK);
fprintf('  B-C: baseline %.6f, fault plateau %.6f (|diff| = %.3e)\n', ...
    dBC_base, dBC_fault, abs(dBC_base - dBC_fault));
fprintf('  G-H: baseline %.6f, fault plateau %.6f (|diff| = %.3e)\n', ...
    dGH_base, dGH_fault, abs(dGH_base - dGH_fault));
fprintf('  H-I: baseline %.6f, fault plateau %.6f (|diff| = %.3e)\n', ...
    dHI_base, dHI_fault, abs(dHI_base - dHI_fault));

fprintf('\nAudit report:\n%s\n', ...
    fullfile(resultsDir, 'fault_injection_report.csv'));

disp(report);

end


function bestStart = findBestRun(ok, offset, refEnd, target, minLen)
% FINDBESTRUN Starting source row of the qualifying run nearest to TARGET.
%   ok     - logical vector; each maximal run of consecutive true values
%            is a candidate
%   offset - source row of ok-index i is i + offset (0 when ok is already
%            indexed by source row)
%   refEnd - the scenario must not overlap the reference rows: the
%            candidate start is clamped to refEnd + 1
%   target - preferred starting source row; distance is minimised
%   minLen - the run must provide at least minLen samples from the
%            candidate start onwards
%
%   A run may begin before refEnd; it is then clamped so the scenario
%   starts right after the reference rows.

bestStart = [];
bestDist  = inf;

n  = numel(ok);
d  = [true; diff(ok) ~= 0];
rs = find(d);
re = [rs(2:end) - 1; n];

for k = 1:numel(rs)
    if ~ok(rs(k)) || re(k) - rs(k) + 1 < minLen
        continue;
    end

    srcStart = rs(k) + offset;
    srcEnd   = re(k) + offset;

    candStart = max(srcStart, refEnd + 1);
    if srcEnd - candStart + 1 < minLen
        continue;
    end

    dist = abs(candStart - target);
    if dist < bestDist || (dist == bestDist && ~isempty(bestStart) && ...
            candStart > bestStart)
        bestDist  = dist;
        bestStart = candStart;
    end
end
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

function writeShortWorkbook(Y, destination)
% Create a fresh workbook so no old rows survive from a previous run.
temporaryFile = [tempname(fileparts(destination)) '.xlsx'];
cleanup = onCleanup(@() removeTemporaryWorkbook(temporaryFile));
writematrix(Y, temporaryFile, 'Sheet', 1, 'Range', 'A1');
[ok, message] = movefile(temporaryFile, destination, 'f');
if ~ok
    error('FaultInjection:WriteFailed', '%s', message);
end
end

function removeTemporaryWorkbook(path)
if isfile(path)
    delete(path);
end
end
