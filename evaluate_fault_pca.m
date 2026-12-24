function summary = evaluate_fault_pca(faultKey)
%EVALUATE_FAULT_PCA  Detect and localise a synthetic fault with the mode-specific PCA model.
%
%   summary = evaluate_fault_pca()            % both faults
%   summary = evaluate_fault_pca(1)           % membrane fouling
%   summary = evaluate_fault_pca(2)           % low feed
%   summary = evaluate_fault_pca('membrane')
%   summary = evaluate_fault_pca('low_feed')
%
% Pipeline already built clean per-mode PCA models and theoretical limits.
% This script is the core task of the project:
%   1. load one (or both) fault workbooks from data/;
%   2. take the retained block starting at cfg.startSample (fault lives
%      near rows 4110:4209);
%   3. identify the operating mode of the fault window via stage_04.mat;
%   4. load THAT mode's PCA model (stage_09_<label>.mat) and its
%      Fisher/Jackson-Mudholkar limits (stage_10_<label>.mat);
%   5. scale with the mode's train centre/scale, project, compute T2 and Q;
%   6. detect the fault segment itself as the longest run where
%        T2 > UCL(T2)  OR  Q > UCL(Q)  (length >= minSegLen);
%   7. compute per-channel contributions inside the detected segment and
%      report which columns drive the alarm (localisation).
%
% Outputs written to results/:
%   fault_pca_summary.csv
%   fault_pca_contributions.csv
%   fig_<fault>_T2Q.png
%   fig_<fault>_contrib.png
%   fault_pca_evaluation.mat
%
% Compatible with MATLAB R2022a.

%% ------------------------------------------------------------------ setup
projectRoot = fileparts(mfilename('fullpath'));
if isempty(projectRoot), projectRoot = pwd; end
addpath(genpath(projectRoot));

cfg        = config();
resultsDir = fullfile(projectRoot, cfg.resultsDir);
dataDir    = fullfile(projectRoot, cfg.dataDir);

sourceFile = fullfile(dataDir, cfg.dataFile);

% Catalogue of fault copies
faultCatalog = struct( ...
    'key',   {1, 2}, ...
    'name',  {"fault1_membrane", "fault2_low_feed"}, ...
    'file',  {fullfile(dataDir, '1-5000_fault1_membrane.xlsx'), ...
              fullfile(dataDir, '1-5000_fault2_low_feed.xlsx')});

if nargin < 1 || isempty(faultKey)
    sel = 1:numel(faultCatalog);
else
    sel = resolveFaultKey(faultKey, faultCatalog);
end

alpha     = cfg.thrPercentile / 100;  % confidence level saved in the report
minSegLen = 10;     % minimum consecutive alarm points accepted as event
tolDiff   = 1e-6;   % relative tolerance when locating injected rows

%% ------------------------------------------------------------------ clean source
if ~isfile(sourceFile)
    error('FaultPca:SourceNotFound', 'Source workbook not found: %s', sourceFile);
end
X0 = readmatrix(sourceFile, 'Sheet', cfg.sheetName);
[nRows, nCols] = size(X0);
retainedRows = (cfg.startSample:nRows).';          % rows the pipeline keeps
fullRetainedRows = retainedRows;
nRetained    = numel(retainedRows);

% PCA feature columns (pressures + conductivity; levels excluded)
pcaCols = cfg.pcaCols(:).';
if isempty(pcaCols)
    pcaCols = [2:11, 13];                          % fallback
end
pcaNames = cfg.colNames(pcaCols);

%% ------------------------------------------------------------------ mode mask
modeId     = [];
maskOffset = 0;                                    % sourceRow = maskIdx + maskOffset

stage4File = fullfile(resultsDir, 'stage_04.mat');
if isfile(stage4File)
    S4 = load(stage4File, 'modeId');
    if isfield(S4, 'modeId')
        if numel(S4.modeId) == nRetained
            modeId     = S4.modeId(:);
            maskOffset = cfg.startSample - 1;
        elseif numel(S4.modeId) == nRows
            modeId     = S4.modeId(:);
            maskOffset = 0;
        else
            warning('FaultPca:ModeMaskSize', ...
                'modeId length %d does not match retained (%d) or full (%d).', ...
                numel(S4.modeId), nRetained, nRows);
        end
    end
else
    warning('FaultPca:NoModeMask', ...
        'stage_04.mat not found; mode will be assumed = 3 (fall).');
end

%% ------------------------------------------------------------------ evaluate selected faults
summary   = table();
contrRows = cell(1, numel(sel));

for k = 1:numel(sel)
    fIdx  = sel(k);
    fName = faultCatalog(fIdx).name;
    fFile = faultCatalog(fIdx).file;

    fprintf('\n================ %s ================\n', fName);

    if ~isfile(fFile)
        warning('FaultPca:FileNotFound', 'Skipping missing file: %s', fFile);
        continue;
    end

    Xf = readmatrix(fFile, 'Sheet', cfg.sheetName);
    shortScenario = size(Xf, 1) ~= nRows;
    retainedRows = fullRetainedRows;
    if shortScenario
        metaFile = fullfile(resultsDir, 'fault_injection_report.mat');
        if ~isfile(metaFile)
            error('FaultPca:NoScenarioMetadata', 'Generate the short scenario with make_fault_copies first.');
        end
        meta = load(metaFile, 'outputRows', 'nRamp', 'nPersist');
        if ~isfield(meta, 'outputRows') || ~isfield(meta, 'nRamp') || ...
                ~isfield(meta, 'nPersist') || ...
                ~isequal(size(Xf), [numel(meta.outputRows) nCols]) || ...
                numel(meta.outputRows) ~= meta.nRamp + meta.nPersist
            error('FaultPca:ScenarioSize', 'Short workbook does not match the scenario metadata.');
        end
        retainedRows = meta.outputRows(:);
        if any(retainedRows < cfg.startSample | retainedRows > nRows) || any(diff(retainedRows) ~= 1)
            error('FaultPca:ScenarioRows', 'Invalid source row mapping.');
        end
        % The short workbook contains exactly the monitored interval.
        diffRows = retainedRows;
        Xmonitor = Xf;
    elseif ~isequal(size(Xf), [nRows nCols])
        error('FaultPca:SizeMismatch', ...
            '%s size %dx%d, expected %dx%d.', fFile, size(Xf,1), size(Xf,2), nRows, nCols);
    else
        delta = abs(Xf - X0) > tolDiff .* max(1, abs(X0));
        diffRows = find(any(delta, 2));
        Xmonitor = Xf(retainedRows, :);
    end
    if isempty(diffRows)
        warning('FaultPca:NoChanges', '%s identical to source; skipping.', fName);
        continue;
    end
    fprintf('Injected rows: %d:%d (%d pts).\n', diffRows(1), diffRows(end), numel(diffRows));

    % --- operating mode of the injected window ---
    modeHow = "modeId(mask)";
    if ~isempty(modeId)
        idx = diffRows - maskOffset;
        idx = idx(idx >= 1 & idx <= numel(modeId));
        if isempty(idx)
            modeSel = 3;
            modeHow = "fallback id=3";
            warning('FaultPca:ModeFallback', ...
                'Injected rows outside mode mask; assuming mode 3 (fall).');
        else
            modeSel = mode(modeId(idx));           % modal value of the segment
        end
    else
        modeSel = 3;
        modeHow = "assumed id=3";
    end
    modeLabel = modeLabelOf(modeSel, cfg);
    fprintf('Segment mode: id = %d (%s) [%s].\n', modeSel, modeLabel, modeHow);

    % --- load mode-specific PCA model + thresholds ---
    [pm, thr] = loadModeModel(resultsDir, modeLabel, pcaCols, X0, retainedRows);
    fprintf('Model: %d channels, k=%d PCs. Limits: T2=%.4g  Q=%.4g (%s).\n', ...
        numel(pm.vars), pm.A, thr.T2, thr.Q, thr.source);

    % --- scale & project (retained block only) ---
    Z0 = (X0(retainedRows, pm.vars) - pm.mu) ./ pm.sd - pm.muPca;
    Zf = (Xmonitor(:, pm.vars) - pm.mu) ./ pm.sd - pm.muPca;

    [T2_0, Q0]        = pcaStats(Z0, pm.P, pm.lambda);
    [T2f,  Qf, Tf, Ef] = pcaStats(Zf, pm.P, pm.lambda);

    limT2 = thr.T2;
    limQ  = thr.Q;

    % --- detect fault segment by control-limit exceedance ---
    alarm  = (T2f > limT2) | (Qf > limQ);
    if shortScenario
        [persistentAlarm, events] = persistenceRule(alarm, cfg, retainedRows);
        if any(persistentAlarm)
            segRet = events(1).start:events(1).end;
            segBasis = "first persistent window";
            delay = events(1).end - 1;
        else
            segRet = 1:numel(retainedRows);
            segBasis = "no persistent alarm; full window for contributions";
            delay = NaN;
        end
    else
        segRet = detectSegment(alarm, minSegLen);
        segBasis = "T2/Q exceedance";
    end
    if ~shortScenario && isempty(segRet)
        segBasis = "diff-vs-clean fallback";
        warning('FaultPca:NoAlarmRun', ...
            ['No run of >= %d consecutive alarms; falling back to injected rows.'], ...
            minSegLen);
        segRet = find(retainedRows >= diffRows(1) & retainedRows <= diffRows(end));
    end
    segRows = retainedRows(segRet);

    fracT2 = mean(T2f(segRet) > limT2);
    fracQ  = mean(Qf(segRet)  > limQ);
    if fracT2 == 0 && fracQ == 0
        dominant = "none";
    elseif fracT2 > 0.2 && fracQ > 0.2
        dominant = "T2+Q";
    elseif fracT2 >= fracQ
        dominant = "T2";
    else
        dominant = "Q";
    end

    if ~shortScenario
        delay = segRows(1) - diffRows(1);
    end
    fprintf('Analysis interval: %d:%d (%d pts), basis: %s; delay = %.4g pts.\n', ...
        segRows(1), segRows(end), numel(segRows), segBasis, delay);
    fprintf('Inside segment: %.1f%% T2>UCL, %.1f%% Q>UCL (dominant: %s).\n', ...
        100*fracT2, 100*fracQ, dominant);

    % --- channel contributions inside the detected segment ---
    [cT2, cQ] = pcaContributions(Zf(segRet,:), Tf(segRet,:), Ef(segRet,:), ...
                                 pm.P, pm.lambda);
    meanT2  = mean(cT2, 1).';
    meanQ   = mean(cQ,  1).';
    shareT2 = 100 * meanT2 / max(sum(meanT2), eps);
    shareQ  = 100 * meanQ  / max(sum(meanQ),  eps);

    lab = string(pcaNames);                        % human-readable channel names
    [~, ordT] = sort(shareT2, 'descend');
    [~, ordQ] = sort(shareQ,  'descend');
    fprintf('Top T2 contributors: %s\n', strjoin(lab(ordT(1:min(3,end))), ', '));
    fprintf('Top Q  contributors: %s\n', strjoin(lab(ordQ(1:min(3,end))), ', '));

    % --- figures ---
    if shortScenario
        plotX = (0:numel(retainedRows)-1).' * cfg.dt;
        xLabel = 'Time from scenario start, s';
        plateauStart = meta.nRamp * cfg.dt;
    else
        plotX = retainedRows;
        xLabel = 'Source row';
    end
    fig = figure('Name', char(fName), 'NumberTitle', 'off', 'Position', [80 80 940 620]);
    subplot(2,1,1);
    plot(plotX, T2f, 'Color', [0 0.45 0.74]); hold on;
    yl = ylim;
    if ~shortScenario || any(persistentAlarm)
    ph = patch([plotX(segRet(1)) plotX(segRet(end)) plotX(segRet(end)) plotX(segRet(1))], ...
               [yl(1) yl(1) yl(2) yl(2)], [0.85 0.4 0.4], ...
               'FaceAlpha', 0.25, 'EdgeColor', 'none');
    uistack(ph, 'bottom');
    end
    yline(limT2, '--r', 'UCL', 'LineWidth', 1.2);
    ylim(yl);
    title(sprintf('%s: T^2  (mode-%s PCA)', fName, modeLabel));
    xlabel(xLabel); ylabel('T^2');
    if shortScenario, xline(plateauStart, ':k', 'Plateau'); end
    xlim([plotX(1) plotX(end)]);

    subplot(2,1,2);
    plot(plotX, Qf, 'Color', [0.6 0.2 0.6]); hold on;
    yl = ylim;
    if ~shortScenario || any(persistentAlarm)
    ph = patch([plotX(segRet(1)) plotX(segRet(end)) plotX(segRet(end)) plotX(segRet(1))], ...
               [yl(1) yl(1) yl(2) yl(2)], [0.85 0.4 0.4], ...
               'FaceAlpha', 0.25, 'EdgeColor', 'none');
    uistack(ph, 'bottom');
    end
    yline(limQ, '--r', 'UCL', 'LineWidth', 1.2);
    ylim(yl);
    title('Q (SPE)'); xlabel(xLabel); ylabel('Q');
    if shortScenario, xline(plateauStart, ':k', 'Plateau'); end
    xlim([plotX(1) plotX(end)]);
    exportgraphics(fig, fullfile(resultsDir, sprintf('fig_%s_T2Q.png', fName)), ...
                   'Resolution', 150);

    fig2 = figure('Name', [char(fName) ' contributions'], ...
                  'NumberTitle', 'off', 'Position', [120 120 860 420]);
    bar(1:numel(pm.vars), [shareT2 shareQ], 'grouped');
    set(gca, 'XTick', 1:numel(pm.vars), 'XTickLabel', cellstr(lab));
    ylabel('share of total, %');
    legend({'T^2 contribution', 'Q contribution'}, 'Location', 'best');
    title(sprintf('%s: mean channel contributions, segment %d:%d', ...
          fName, segRows(1), segRows(end)));
    grid on;
    exportgraphics(fig2, fullfile(resultsDir, sprintf('fig_%s_contrib.png', fName)), ...
                   'Resolution', 150);

    % --- accumulate summary ---
    summary = [summary; table( ...
        fName, modeSel, string(modeLabel), modeHow, string(thr.source), ...
        segRows(1), segRows(end), numel(segRows), string(segBasis), ...
        diffRows(1), diffRows(end), delay, ...
        fracT2, fracQ, dominant, ...
        max(T2f(segRet)), limT2, max(Qf(segRet)), limQ, ...
        'VariableNames', { ...
            'file','modelMode','modeLabel','modeHow','limitsHow', ...
            'segStart','segEnd','segLen','segBasis', ...
            'injectedStart','injectedEnd','delayPts', ...
            'fracT2Exceed','fracQExceed','dominantStat', ...
            'maxT2','uclT2','maxQ','uclQ'})]; %#ok<AGROW>

    contrRows{k} = table( ...
        repmat(fName, numel(pm.vars), 1), lab(:), ...
        meanT2, shareT2, meanQ, shareQ, ...
        'VariableNames', {'file','channel', ...
                          'meanContrT2','shareT2Pct','meanContrQ','shareQPct'});
end

%% ------------------------------------------------------------------ write reports
if ~isempty(summary)
    writetable(summary, fullfile(resultsDir, 'fault_pca_summary.csv'));
    fprintf('\nSummary written to:\n  %s\n', ...
        fullfile(resultsDir, 'fault_pca_summary.csv'));
    disp(summary);
end

contr = vertcat(contrRows{:});
if ~isempty(contr)
    writetable(contr, fullfile(resultsDir, 'fault_pca_contributions.csv'));
    fprintf('Contributions written to:\n  %s\n', ...
        fullfile(resultsDir, 'fault_pca_contributions.csv'));
end

save(fullfile(resultsDir, 'fault_pca_evaluation.mat'), ...
     'summary', 'contr', 'alpha', 'minSegLen');

end

%% ========================================================================
% Local helpers
% ========================================================================

function sel = resolveFaultKey(key, catalog)
if isnumeric(key)
    sel = find([catalog.key] == key, 1);
elseif ischar(key) || isstring(key)
    k = lower(strtrim(char(key)));
    names = lower(string({catalog.name}));
    sel = find(contains(names, k) | contains(k, names), 1);
    if isempty(sel)
        % also accept short aliases
        if any(strcmp(k, {'1','membrane','fouling'}))
            sel = 1;
        elseif any(strcmp(k, {'2','low_feed','lowfeed','feed'}))
            sel = 2;
        end
    end
else
    sel = [];
end
if isempty(sel)
    error('FaultPca:BadKey', ...
        'Unknown fault key. Use 1/2 or ''membrane''/''low_feed''.');
end
end


function label = modeLabelOf(id, cfg)
ids   = cfg.mode3.ids;
names = cfg.mode3.names;
k = find(ids == id, 1);
if isempty(k)
    label = sprintf('mode%d', id);
else
    label = names{k};
end
end


function [pm, thr] = loadModeModel(resultsDir, modeLabel, pcaCols, X0, retainedRows)
% Load stage_09_<label>.mat and stage_10_<label>.mat for the given mode.

mFile = fullfile(resultsDir, sprintf('stage_09_%s.mat', modeLabel));
tFile = fullfile(resultsDir, sprintf('stage_10_%s.mat', modeLabel));

if ~isfile(mFile)
    error('FaultPca:NoModel', 'PCA model not found: %s', mFile);
end
S = load(mFile);
if ~isfield(S, 'model')
    error('FaultPca:BadModelFile', 'No ''model'' variable in %s', mFile);
end
m = S.model;

% Loadings / eigenvalues / component count
pm.P      = double(m.P);
pm.lambda = double(m.latent(1:m.k));
pm.A      = m.k;
pm.vars   = pcaCols;                               % absolute column indices

% Centering / scaling (prefer the stored train parameters)
if isfield(m, 'scaleParams') && isstruct(m.scaleParams)
    sp = m.scaleParams;
    pm.mu = double(sp.mu(:)).';
    pm.sd = double(sp.sigma(:)).';
    pm.scalerSource = 'model.scaleParams';
else
    warning('FaultPca:NoScaler', ...
        'scaleParams missing; using clean retained-block statistics.');
    pm.mu = mean(X0(retainedRows, pm.vars), 1, 'omitnan');
    pm.sd = std(X0(retainedRows, pm.vars), 0, 1, 'omitnan');
    pm.scalerSource = 'clean-data stats';
end
pm.sd(pm.sd == 0 | ~isfinite(pm.sd)) = 1;

% Optional extra PCA centering (muPca) – applied on already scaled data
if isfield(m, 'muPca') && ~isempty(m.muPca)
    pm.muPca = double(m.muPca(:)).';
else
    pm.muPca = zeros(1, size(pm.P, 1));
end

% Require limits generated by the current theoretical calculation.
if ~isfile(tFile)
    error('FaultPca:NoLimits', 'Run main to generate %s.', tFile);
end
ST = load(tFile, 'thr');
if ~isfield(ST, 'thr') || ~isfield(ST.thr, 'method') || ...
        ~strcmp(ST.thr.method, 'Fisher + Jackson-Mudholkar') || ...
        ~isfield(m, 'nTrain') || ST.thr.nTrain ~= m.nTrain || ST.thr.k ~= m.k
    error('FaultPca:OldLimits', 'Rerun main to generate matching Fisher/Jackson-Mudholkar limits.');
end
thr = ST.thr;
thr.source = sprintf('stage_10_%s (Fisher/Jackson-Mudholkar)', modeLabel);
end


function [T2, Q, T, E] = pcaStats(Z, P, lambda)
% Project already-scaled (and optionally muPca-centred) data.
A  = size(P, 2);
T  = Z * P;
T2 = sum((T.^2) ./ lambda(1:A).', 2);
E  = Z - T * P.';
Q  = sum(E.^2, 2);
end


function [cT2, cQ] = pcaContributions(Z, T, E, P, lambda)
% Per-channel contributions that sum exactly to T2 and Q per row:
%   cQ_i  = e_i^2
%   cT2_i = z_i * sum_a (t_a * p_ia / lambda_a)
A   = size(P, 2);
Tm  = T ./ lambda(1:A).';          % weighted scores
cT2 = Z .* (Tm * P.');             % n x nvars
cQ  = E.^2;
end


function seg = detectSegment(alarm, minLen)
% Longest contiguous run of true values with length >= minLen.
alarm = alarm(:);
d  = diff([false; alarm; false]);
st = find(d == 1);
en = find(d == -1) - 1;
len = en - st + 1;
keep = len >= minLen;
seg = [];
if ~any(keep), return; end
st  = st(keep);  en = en(keep);  len = len(keep);
[~, k] = max(len);                 % longest; ties -> earliest
seg = st(k):en(k);
end
