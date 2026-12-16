function [T, audit] = s01_import_audit(cfg)
% S01_IMPORT_AUDIT Import raw measurements and preserve source row indices.

rng(cfg.randomSeed);

%% Load source data
fpath = fullfile(cfg.dataDir, cfg.dataFile);
if ~isfile(fpath)
    error('s01:fileNotFound', 'Input file not found: %s', fpath);
end

raw = readmatrix(fpath, 'Sheet', cfg.sheetName);
if isempty(raw) || ~isnumeric(raw)
    error('s01:emptyInput', 'The input sheet contains no numeric data.');
end

[nRowsRaw, nColsRaw] = size(raw);
audit.file = fpath;
audit.nRowsRaw = nRowsRaw;
audit.nColsRaw = nColsRaw;

if nColsRaw < cfg.nCols
    error('s01:colCount', ...
        'Expected at least %d columns, found %d.', cfg.nCols, nColsRaw);
elseif nColsRaw > cfg.nCols
    warning('s01:extraColumns', ...
        'Found %d columns; only the first %d configured signal columns are used.', ...
        nColsRaw, cfg.nCols);
    raw = raw(:, 1:cfg.nCols);
end

%% Remove trailing empty spreadsheet rows only
emptyRows = all(isnan(raw), 2);
lastDataRow = find(~emptyRows, 1, 'last');
if isempty(lastDataRow)
    error('s01:noData', 'No non-empty numeric rows were found.');
end

audit.nEmptyRowsDropped = size(raw, 1) - lastDataRow;
raw = raw(1:lastDataRow, :);

%% Apply configurable starting sample
if ~isscalar(cfg.startSample) || ~isfinite(cfg.startSample) || ...
        cfg.startSample < 1 || cfg.startSample ~= floor(cfg.startSample)
    error('s01:badStartSample', 'cfg.startSample must be a positive integer.');
end
if cfg.startSample > size(raw, 1)
    error('s01:startOutOfRange', ...
        'cfg.startSample=%d exceeds the available data rows (%d).', ...
        cfg.startSample, size(raw, 1));
end

sampleIndex = (cfg.startSample:size(raw, 1)).';
raw = raw(cfg.startSample:end, :);

%% Build relative time axis
% The workbook has no timestamp column; elapsed time is reconstructed from row order.
time = seconds(cfg.dt .* (sampleIndex - cfg.startSample));

audit.startSample = cfg.startSample;
audit.nRowsUsed = size(raw, 1);
audit.timeSynthesised = true;
audit.timeSource = 'elapsed time from first retained sample';
audit.sampleInterval_sec = cfg.dt;
audit.realTimestampsAvailable = false;
audit.duration_min = minutes(time(end) - time(1));

%% Assemble table
T = array2table(raw, 'VariableNames', cfg.colNames);
T.sampleIndex = sampleIndex;
T.time = time;

%% Missing-value audit
missingPerCol = sum(ismissing(T{:, cfg.colNames}), 1);
audit.missingPerCol = missingPerCol;
audit.missingTotal = sum(missingPerCol);
audit.emptyRowsInsideRange = nnz(all(isnan(raw), 2));

audit.duplicateTimesChecked = false; % No source timestamps are available.

%% Save stage output
if ~isfolder(cfg.resultsDir)
    mkdir(cfg.resultsDir);
end
cacheVersion = cfg.cacheVersion;
save(fullfile(cfg.resultsDir, 'stage_01.mat'), ...
    'T', 'audit', 'cacheVersion');

fprintf('Stage 1: %d rows retained from source sample %d; missing values: %d.\n', ...
    height(T), cfg.startSample, audit.missingTotal);
end
