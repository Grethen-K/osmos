function report = make_fault_copies()
%MAKE_FAULT_COPIES Create separate rise/fall scenarios from clean source rows.
% Each workbook contains 75 ramp samples and 30 plateau samples (15 s each).
% The level-mode mask is always taken from the unmodified source.
root = fileparts(mfilename('fullpath'));
addpath(genpath(root));
cfg = config();
dataDir = fullfile(root, cfg.dataDir);
resultsDir = fullfile(root, cfg.resultsDir);
if ~isfolder(resultsDir), mkdir(resultsDir); end
X = readmatrix(fullfile(dataDir, cfg.dataFile), 'Sheet', cfg.sheetName);
assert(size(X,2) == cfg.nCols, 'Unexpected source column count.');
S = load(fullfile(resultsDir, 'stage_04.mat'), 'modeId');
mask = S.modeId(:);
if numel(mask) == size(X,1) - cfg.startSample + 1
    mask = [zeros(cfg.startSample-1,1); mask];
elseif numel(mask) ~= size(X,1)
    error('FaultInjection:MaskSize', 'Run main to refresh the mode mask.');
end
% The operating-state guard is evaluated on the clean source only.
op = all(isfinite(X),2) & X(:,2)>0.5 & X(:,3)>0.5 & X(:,4)>2 & X(:,5)>2;
nRamp = 75;
nPersist = 30;
n = nRamp + nPersist;
names = {'rise','fall'};
ids = [2 3];
preferred = [4747 4033];
files = {{'1-5000_fault1_membrane.xlsx','1-5000_fault2_low_feed.xlsx'}, ...
         {'1-5000_fault1_membrane_fall.xlsx','1-5000_fault2_low_feed_fall.xlsx'}};
ramp = [linspace(0,1,nRamp).'; ones(nPersist,1)];
report = table();
for m = 1:numel(ids)
    eligible = op & mask == ids(m);
    modeRows = find(mask == ids(m));
    cut = floor(cfg.splitRatio(1) * numel(modeRows));
    testStart = modeRows(cut + 1);
    starts = find(conv(double(eligible), ones(n,1), 'valid') == n);
    starts = starts(starts >= max(cfg.startSample, testStart));
    if isempty(starts)
        error('FaultInjection:NoPureRun', 'No %d-point operating %s run.', n, names{m});
    end
    [~, j] = min(abs(starts - preferred(m)));
    first = starts(j);
    rows = (first:first+n-1).';
    % Reference is a separate earlier operating block of the same mode.
    refStarts = find(conv(double(eligible), ones(20,1), 'valid') == 20);
    refStarts = refStarts(refStarts >= cfg.startSample & refStarts+19 < testStart);
    if isempty(refStarts)
        error('FaultInjection:NoReference', 'No earlier %s reference block.', names{m});
    end
    refStart = refStarts(end);
    ref = median(X(refStart:refStart+19,:), 1);
    Y1 = X(rows,:);
    Y2 = Y1;
    % Reach the specified targets at the end of the ramp in each mode.
    Y1(:,5) = Y1(:,5) + (1-X(rows(nRamp),5))*ramp;
    Y1(:,13) = Y1(:,13) + (7-X(rows(nRamp),13))*ramp;
    cols = [2 3 4 7 8 9 10 11];
    drops = [0.30 0.30 0.30 0.60 0.60 0.60 0.90 0.90];
    Y2(:,cols) = Y2(:,cols) - ramp .* (ref(cols).*drops);
    % Hold only the affected channels. Preserve the source level trajectory
    % and all other channels so the level mode remains rise or fall.
    Y1(nRamp+1:end,[5 13]) = repmat(Y1(nRamp,[5 13]), nPersist, 1);
    Y2(nRamp+1:end,cols) = repmat(Y2(nRamp,cols), nPersist, 1);
    for f = 1:2
        if f == 1, Y = Y1; else, Y = Y2; end
        fileName = files{m}{f};
        writeScenario(Y, fullfile(dataDir, fileName));
        row = table(string(fileName), ids(m), string(names{m}), first, rows(end), ...
            nRamp, nPersist, refStart, refStart+19, ...
            'VariableNames', {'fileName','modeId','modeLabel','startRow','endRow', ...
            'nRamp','nPersist','refStart','refEnd'});
        report = [report; row]; %#ok<AGROW>
        fprintf('%s: %s, source %d:%d, %d + %d samples.\n', ...
            fileName, names{m}, first, rows(end), nRamp, nPersist);
    end
end
writetable(report, fullfile(resultsDir, 'fault_scenarios.csv'));
save(fullfile(resultsDir, 'fault_scenarios.mat'), 'report');
end

function writeScenario(Y, destination)
tmp = [tempname(fileparts(destination)) '.xlsx'];
cleanup = onCleanup(@() removeTemp(tmp));
writematrix(Y, tmp, 'Sheet', 1, 'Range', 'A1');
[ok, msg] = movefile(tmp, destination, 'f');
if ~ok, error('FaultInjection:WriteFailed', '%s', msg); end
end

function removeTemp(path)
if isfile(path), delete(path); end
end
