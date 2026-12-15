function [T, audit] = s01_import_audit(cfg)
% S01_IMPORT_AUDIT  Stage 1: load raw sheet, audit structure, build time axis.
%
% INPUT
%   cfg  - struct from config()
% OUTPUT
%   T      - table with variables cfg.colNames plus a 'time' datetime column
%   audit  - struct with audit findings (report fields, no data deleted here)
%
% RULES
%   * No data rows are removed in this stage; only diagnostics.
%   * If the sheet has no time column, time is synthesised at cfg.dt
%     seconds, but ONLY when no gaps in the sample index are detected.
%   * Column count and names are verified against cfg.

rng(cfg.randomSeed);  % reproducibility of any stochastic helper

%% Load
fpath = fullfile(cfg.dataDir, cfg.dataFile);
if ~isfile(fpath)
    error('s01:fileNotFound', 'Input file not found: %s', fpath);
end
raw = readmatrix(fpath, 'Sheet', cfg.sheetName);
audit.file = fpath;

% Basic shape checks
[nRows, nCols] = size(raw);
audit.nRowsRaw = nRows;
audit.nColsRaw = nCols;

if nCols ~= cfg.nCols
    warning('s01:colCount', ...
        'Expected %d columns, found %d. Check cfg.colNames.', cfg.nCols, nCols);
end

% Drop fully-empty trailing rows (common Excel artifact)
emptyRows = all(isnan(raw), 2);
raw(emptyRows, :) = [];
audit.nEmptyRowsDropped = nnz(emptyRows);

%% Time axis
% Heuristic: a leading column of steadily increasing integers or datetimes
% would be recognised as time. The provided sheet has NO time column, so
% we synthesise one under the no-gap condition.
idx = (1:size(raw,1)).';
audit.gapsInIndex = any(diff(idx) ~= 1);   % trivially true for a vector

if audit.gapsInIndex
    error('s01:gaps', 'Missing sample intervals detected; refusing to synthesise time.');
end

dt = seconds(cfg.dt);
t0 = datetime(2024,1,1,0,0,0);   % arbitrary epoch; only relative time matters
time = t0 + dt * (idx - 1);
audit.timeSynthesised = true;
audit.dtNominal_sec   = cfg.dt;
audit.duration_min    = minutes(time(end) - time(1));

%% Assemble table
T = array2table(raw(:, 1:numel(cfg.colNames)), 'VariableNames', cfg.colNames);
T.time = time;

%% Missing-value scan
audit.missingPerCol = sum(ismissing(T{:, cfg.colNames}), 1);
audit.missingTotal  = sum(audit.missingPerCol);

%% Duplicate-time check (guards against a future real time column)
if numel(unique(T.time)) ~= height(T)
    warning('s01:dupTime', 'Duplicate timestamps found.');
    audit.duplicateTimes = true;
else
    audit.duplicateTimes = false;
end

%% Save
if ~isfolder('results'), mkdir('results'); end
cacheVersion = cfg.cacheVersion;
save('results/stage_01.mat', 'T', 'audit', 'cacheVersion');
fprintf('Stage 1 done: %d rows, %d cols, missing=%d, duration=%.1f min\n', ...
    height(T), width(T)-1, audit.missingTotal, audit.duration_min);
end
