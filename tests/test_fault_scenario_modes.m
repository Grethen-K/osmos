function test_fault_scenario_modes()
% Check saved scenarios against the source mask and the chronological split.
root = fileparts(fileparts(mfilename('fullpath')));
addpath(genpath(root));
cfg = config();
rd = fullfile(root, cfg.resultsDir);
dd = fullfile(root, cfg.dataDir);
S = load(fullfile(rd, 'stage_04.mat'), 'modeId');
mask = S.modeId(:);
X = readmatrix(fullfile(dd, cfg.dataFile), 'Sheet', cfg.sheetName);
if numel(mask) == size(X,1) - cfg.startSample + 1
    mask = [zeros(cfg.startSample-1,1); mask];
end
sc = readtable(fullfile(rd, 'fault_scenarios.csv'), 'TextType', 'string');
assert(height(sc) == 4);
for i = 1:height(sc)
    m = sc(i,:);
    rows = (m.startRow:m.endRow).';
    assert(all(mask(rows) == m.modeId));
    modeRows = find(mask == m.modeId);
    testStart = modeRows(floor(cfg.splitRatio(1)*numel(modeRows)) + 1);
    assert(rows(1) >= testStart && m.refEnd < testStart);
    assert(all(mask(m.refStart:m.refEnd) == m.modeId));
    Y = readmatrix(fullfile(dd, char(m.fileName)), 'Sheet', cfg.sheetName);
    assert(isequal(size(Y), [numel(rows) cfg.nCols]));
    assert(numel(rows) == m.nRamp + m.nPersist);
    assert(isequal(Y(:,1), X(rows,1)), 'Level trajectory was changed.');
    if contains(m.fileName, 'membrane')
        cols = [5 13];
    else
        cols = [2 3 4 7 8 9 10 11];
    end
    plateau = Y(m.nRamp:end, cols);
    assert(all(abs(plateau - plateau(1,:)) < 1e-10, 'all'));
end
fprintf('All four fault scenarios have a single source mode.\n');
end
