function inspect_osmosis_results(showFigures)
% Read-only inspection of saved results. Run from the project folder.
if nargin < 1
    showFigures = true;
end
root = fileparts(mfilename('fullpath'));
addpath(fullfile(root, 'utils'));
cfg = config();
rd = fullfile(root, cfg.resultsDir);
dd = fullfile(root, cfg.dataDir);
disp(readtable(fullfile(rd, 'mode_summary.csv')));
names = {'steady','rise','fall'};
for i = 1:numel(names)
    name = names{i};
    a = load(fullfile(rd, ['stage_09_' name '.mat']), 'model');
    b = load(fullfile(rd, ['stage_10_' name '.mat']), 'thr');
    c = load(fullfile(rd, ['stage_12_' name '.mat']), 'fin');
    m = a.model; t = b.thr; f = c.fin;
    fprintf('\n%s: p=%d, k=%d, explained=%.2f%%, val=%d\n', ...
        name, m.p, m.k, sum(m.explained(1:m.k)), t.nTrain);
    fprintf('UCL T2=%.5g Q=%.5g; test n=%d, T2=%.2f%% Q=%.2f%%, alarms=%d\n', ...
        t.T2, t.Q, f.nTest, 100*f.fracExcT2, 100*f.fracExcQ, f.nAlarms);
end

% Compare the two synthetic copies with the source. Use the saved mask
% to select the model for the injected interval.
X0 = readmatrix(fullfile(dd, cfg.dataFile), 'Sheet', cfg.sheetName);
s = load(fullfile(rd, 'stage_04.mat'), 'modeId');
files = {'1-5000_fault1_membrane.xlsx','1-5000_fault2_low_feed.xlsx', ...
    '1-5000_fault1_membrane_fall.xlsx','1-5000_fault2_low_feed_fall.xlsx'};
scenarios = readtable(fullfile(rd, 'fault_scenarios.csv'), 'TextType', 'string');
faultModes = {};
for i = 1:numel(files)
    faultFile = fullfile(dd, files{i});
    if ~isfile(faultFile)
        warning('InspectOsmosis:MissingWorkbook', 'Skipping missing workbook: %s', faultFile);
        continue;
    end
    X = readmatrix(faultFile, 'Sheet', cfg.sheetName);
    X = X(:, 1:cfg.nCols);
    base = X0(:, 1:cfg.nCols);
    meta = scenarios(scenarios.fileName == string(files{i}), :);
    if height(meta) == 1
        rows = (meta.startRow:meta.endRow).';
        Xscenario = X;
        assert(size(Xscenario, 1) == numel(rows), 'Scenario metadata mismatch.');
    elseif size(X, 1) ~= size(base, 1)
        meta = load(fullfile(rd, 'fault_injection_report.mat'), 'outputRows');
        rows = meta.outputRows(:);
        Xscenario = X;
        assert(size(Xscenario, 1) == numel(rows), 'Scenario metadata mismatch.');
    else
        rows = find(any(abs(X-base) > 1e-6 .* max(1,abs(base)), 2));
        Xscenario = X(rows, :);
    end
    if isempty(rows), continue; end
    mi = rows - cfg.startSample + 1;
    assert(all(mi >= 1 & mi <= numel(s.modeId)), 'Injection outside retained data.');
    modeId = mode(s.modeId(mi));
    if height(meta) == 1
        assert(all(s.modeId(mi) == meta.modeId), 'Scenario crosses a mode boundary.');
        modeId = meta.modeId;
    end
    if ~ismember(modeId, cfg.mode3.ids)
        warning('InspectOsmosis:UnknownMode', ...
            'Skipping %s: the most frequent mode is unknown (%d).', files{i}, modeId);
        continue;
    end
    name = cfg.mode3.names{cfg.mode3.ids == modeId};
    faultModes{end+1} = name; %#ok<AGROW>
    a = load(fullfile(rd, ['stage_09_' name '.mat']), 'model');
    b = load(fullfile(rd, ['stage_10_' name '.mat']), 'thr');
    m = a.model; t = b.thr;
    Z = (Xscenario(:,cfg.pcaCols) - m.scaleParams.mu) ./ m.scaleParams.sigma - m.muPca;
    scores = Z * m.P;
    E = Z - scores * m.P.';
    T2 = sum(scores.^2 ./ m.latent(1:m.k).', 2);
    Q = sum(E.^2, 2);
    exc = T2 > t.T2 | Q > t.Q;
    [alarm, ~] = persistenceRule(exc, cfg, rows);
    fprintf('\n%s: rows %d:%d, mode %s, n=%d\n', ...
        files{i}, rows(1), rows(end), name, numel(rows));
    fprintf('max T2=%.4g / %.4g; max Q=%.4g / %.4g; exceed T2=%d Q=%d\n', ...
        max(T2), t.T2, max(Q), t.Q, nnz(T2 > t.T2), nnz(Q > t.Q));
    if any(alarm)
        fprintf('First persistent alarm at row %d\n', rows(find(alarm,1)));
    else
        fprintf('No persistent alarm in the injected interval.\n');
    end
end
if showFigures
    % Show the healthy test plots for the modes actually used by the faults.
    figures = {'fig04_mode_mask'};
    modes = unique(faultModes, 'stable');
    for i = 1:numel(modes)
        figures{end+1} = ['fig12_final_test_' modes{i}]; %#ok<AGROW>
    end
    figures = [figures, {'fig_fault1_membrane_T2Q','fig_fault1_membrane_contrib', ...
        'fig_fault2_low_feed_T2Q','fig_fault2_low_feed_contrib', ...
        'fig_fault1_membrane_fall_T2Q','fig_fault1_membrane_fall_contrib', ...
        'fig_fault2_low_feed_fall_T2Q','fig_fault2_low_feed_fall_contrib'}];
    for i = 1:numel(figures)
        showSavedPlot(rd, figures{i});
    end
end
end

function showSavedPlot(folder, stem)
% Prefer the editable FIG when the PNG is missing or unreadable.
pngFile = fullfile(folder, [stem '.png']);
figFile = fullfile(folder, [stem '.fig']);
if isfile(pngFile)
    try
        pixels = imread(pngFile);
        figure('Name', stem, 'NumberTitle', 'off');
        image(pixels);
        axis image off;
        title(stem, 'Interpreter', 'none');
        return;
    catch err
        warning('InspectOsmosis:UnreadablePNG', 'Cannot display %s: %s', pngFile, err.message);
    end
end
if isfile(figFile)
    try
        openfig(figFile, 'new', 'visible');
        return;
    catch err
        warning('InspectOsmosis:UnreadableFIG', 'Cannot open %s: %s', figFile, err.message);
    end
end
warning('InspectOsmosis:MissingPlot', ...
    'No readable plot for %s. Run main for mode plots and evaluate_fault_pca for fault plots.', stem);
end
