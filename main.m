function main(varargin)
% MAIN Run the osmosis monitoring pipeline with three operating modes.
%
%   main                  - process all three modes (default)
%   main('-r', k)         - one mode by numeric id: 1 steady, 2 rise, 3 fall
%   main('-r', 'rise')    - one mode by name: 'steady', 'rise', 'fall'
%   main('-r', 'all')     - all three modes (same as no arguments)

%% Locate project and load configuration
projectRoot = fileparts(mfilename('fullpath'));
if isempty(projectRoot)
    projectRoot = pwd;
end
addpath(genpath(projectRoot));

cfg = config();
cfg.dataDir = fullfile(projectRoot, cfg.dataDir);
cfg.resultsDir = fullfile(projectRoot, cfg.resultsDir);
if ~isfolder(cfg.resultsDir)
    mkdir(cfg.resultsDir);
end
% Проверка прав на запись
testFile = fullfile(cfg.resultsDir, 'test_write.tmp');
try
    fid = fopen(testFile, 'w');
    fclose(fid);
    delete(testFile);
catch
    error('No write permission to results directory: %s', cfg.resultsDir);
end
if ~isfolder(cfg.resultsDir)
    mkdir(cfg.resultsDir);
end

%% Parse the -r option
requested = 'all';
i = 1;
while i <= numel(varargin)
    a = varargin{i};
    if (ischar(a) || (isstring(a) && isscalar(a))) && strcmpi(char(a), '-r')
        if i == numel(varargin)
            error('main:MissingMode', 'Option -r requires a mode argument.');
        end
        requested = varargin{i + 1};
        i = i + 2;
    else
        error('main:UnknownOption', 'Unknown argument: %s', char(string(a)));
    end
end
runModes = resolveModes(requested, cfg);

%% Stages 1-3: always reload and preserve the current source workbook
[T, audit] = s01_import_audit(cfg);
[T, F, fq] = s02_quality_flags(T, cfg);
[Tm, winInfo] = s03_aggregate(T, F, cfg);

%% Stage 4: three-mode segmentation of the tank level (always computed)
[modeId, modeInfo] = s04_mode_mask(Tm, cfg);

%% Stages 5-12: one full PCA cycle per requested mode
results = struct('label', {}, 'model', {}, 'thr', {}, 'fin', {}, 'skipped', {});
for im = 1:numel(runModes)
    m = runModes(im);
    label = cfg.mode3.names{cfg.mode3.ids == m};
    nAvail = nnz(modeId == m);

    fprintf('\n########## Mode %d (%s): %d samples (%.1f min) ##########\n', ...
        m, label, nAvail, nAvail * cfg.dt / 60);

    if nAvail < cfg.mode3.minModeSamples
        warning('main:ModeSkipped', ...
            ['Mode %s has only %d samples (< cfg.mode3.minModeSamples=%d); ', ...
             'PCA cycle for this mode is skipped.'], ...
            label, nAvail, cfg.mode3.minModeSamples);
        results(end + 1).label = label; %#ok<AGROW>
        results(end).skipped = true;
        continue;
    end

    idxMode = find(modeId == m);

    [X_pca, featInfo] = s05_feature_matrix(Tm, idxMode, cfg, label);
    [X_norm, normInfo] = s06_tech_normalization(X_pca, Tm, idxMode, cfg, label);
    modeFlags = F(idxMode, cfg.pcaCols);
    % Exclude implausible/spike flags; frozen readings remain eligible.
    qualityValid = ~any(modeFlags == 1 | modeFlags == 2, 2);
    split = s07_time_split(X_norm, idxMode, cfg, label, qualityValid);
    [Ztrain, Ztest, scaleParams] = s08_standardization(X_norm, split, cfg, label);
    model = s09_pca_model(Ztrain, Ztest, scaleParams, cfg, label);
    thr = s10_thresholds(model, cfg, label);
    warnRes = s11_persistence(model, thr, cfg, split, label); %#ok<NASGU>
    fin = s12_final_test(model, thr, cfg, split, label);

    results(end + 1).label = label; %#ok<AGROW>
    results(end).model = model;
    results(end).thr = thr;
    results(end).fin = fin;
    results(end).skipped = false;
end

%% Aggregate
summary.modeInfo = modeInfo;
summary.results = results;

%% --- Диагностика выбросов в test ---
for im = 1:numel(results)
    if results(im).skipped, continue; end
    m = runModes(im);
    label = results(im).label;
    
    T2 = results(im).model.statTest.T2;
    Q = results(im).model.statTest.Q;
    thr_T2 = results(im).thr.T2;
    thr_Q = results(im).thr.Q;
    
    % Находим превышения
    excT2 = find(T2 > thr_T2);
    excQ = find(Q > thr_Q);
    
    if ~isempty(excT2) || ~isempty(excQ)
        fprintf('\n=== Диагностика режима %s ===\n', label);
        fprintf('Превышения T2: %d точек\n', numel(excT2));
        fprintf('Превышения Q: %d точек\n', numel(excQ));
        
        % Показываем контекст вокруг первых 5 превышений
        for j = 1:min(5, numel(excT2))
            idx = excT2(j);
            fprintf('\nT2 превышение #%d, test idx=%d:\n', j, idx);
            fprintf('  T2 = %.2f (UCL=%.2f)\n', T2(idx), thr_T2);
            if idx > 1
                fprintf('  Предыдущая точка: T2=%.2f\n', T2(idx-1));
            end
            if idx < numel(T2)
                fprintf('  Следующая точка: T2=%.2f\n', T2(idx+1));
            end
        end
    end
end

save(fullfile(cfg.resultsDir, 'modes_summary.mat'), 'summary', 'modeId', 'cfg');

fprintf('\nPipeline complete. Raw samples retained: %d.\n', height(Tm));
for j = 1:numel(results)
    if results(j).skipped
        fprintf('Mode %s: SKIPPED (too few samples).\n', results(j).label);
    else
        fprintf(['Mode %s: k=%d, thr_T2=%.4g, thr_Q=%.4g, ', ...
            'test alarms=%d, events=%d.\n'], ...
            results(j).label, results(j).model.k, ...
            results(j).thr.T2, results(j).thr.Q, ...
            results(j).fin.nAlarms, height(results(j).fin.eventsTable));
    end
end
fprintf('Results directory: %s\n', cfg.resultsDir);
end

function runModes = resolveModes(requested, cfg)
% RESOLVEMODES Convert the -r argument into a list of mode ids.
ids = cfg.mode3.ids;
names = cfg.mode3.names;

if isnumeric(requested) && isscalar(requested) && isfinite(requested)
    k = find(ids == requested, 1);
    if isempty(k)
        error('main:BadModeId', 'Mode id must be one of %s.', mat2str(ids));
    end
    runModes = ids(k);
elseif ischar(requested) || (isstring(requested) && isscalar(requested))
    req = lower(strtrim(char(requested)));
    if any(strcmp(req, {'all', '*'}))
        runModes = ids;
    else
        k = find(strcmp(names, req), 1);
        if isempty(k)
            error('main:BadModeName', ...
                'Unknown mode ''%s''. Use one of: %s, or ''all''.', ...
                req, strjoin(names, ', '));
        end
        runModes = ids(k);
    end
else
    error('main:BadModeArg', 'The -r argument must be a mode id or a mode name.');
end
end
