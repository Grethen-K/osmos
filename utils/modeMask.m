function [mask, segInfo] = modeMask(Tm, cfg)
% MODEMASK Identify stable operating observations using training-period limits.

if ~istable(Tm)
    error('modeMask:BadInput', 'Tm must be a table.');
end

n = height(Tm);
sigNames = cfg.colNames;
lvlIdx = cfg.levelCols;
presIdx = cfg.pressureCols;
ruleIdx = [lvlIdx presIdx];

Xrule = Tm{:, sigNames(ruleIdx)};
valid = all(isfinite(Xrule), 2);
nValid = nnz(valid);
if nValid < 10
    error('modeMask:TooFewValid', 'Too few valid observations to identify the operating mode.');
end

%% Estimate limits from the first chronological training block only
baseEnd = floor(cfg.mode.pBase * n);
baseIdx = find(valid(1:baseEnd));
if numel(baseIdx) < 10
    error('modeMask:TooFewBaseline', ...
        'Only %d valid baseline observations are available in the first %.1f%% of the record.', ...
        numel(baseIdx), 100 * cfg.mode.pBase);
end

Xbase = Xrule(baseIdx, :);
pLo = cfg.mode.percentiles(1);
pHi = cfg.mode.percentiles(2);
thrP10 = prctile(Xbase, pLo, 1);
thrP90 = prctile(Xbase, pHi, 1);

%% Apply the fixed training limits to the complete time series
nLevels = numel(lvlIdx);
Xlvl = Xrule(:, 1:nLevels);
Xpres = Xrule(:, nLevels + 1:end);

maskLvl = all(Xlvl >= thrP10(1:nLevels), 2) & ...
          all(Xlvl <= thrP90(1:nLevels), 2) & ...
          all(Xlvl >= cfg.mode.levelMin, 2);
maskPres = all(Xpres >= thrP10(nLevels + 1:end), 2) & ...
           all(Xpres <= thrP90(nLevels + 1:end), 2);
mask = valid & maskLvl & maskPres;

%% Close short gaps only when all measurements in the gap are valid
if cfg.mode.closeGap > 0
    pad = [false; mask; false];
    d = diff(pad);
    runStart = find(d == 1);
    runEnd = find(d == -1) - 1;
    for i = 1:numel(runStart) - 1
        gapStart = runEnd(i) + 1;
        gapEnd = runStart(i + 1) - 1;
        gapIdx = gapStart:gapEnd;
        if numel(gapIdx) <= cfg.mode.closeGap && all(valid(gapIdx))
            mask(gapIdx) = true;
        end
    end
end

%% Summarize the longest continuous stable run for reporting only
idxOn = find(mask);
if isempty(idxOn)
    error('modeMask:EmptyMask', 'No observations passed the stable-mode criteria.');
end
breaks = find(diff(idxOn) > 1);
runStarts = [1; breaks + 1];
runEnds = [breaks; numel(idxOn)];
runLengths = runEnds - runStarts + 1;
[maxRunLength, bestRun] = max(runLengths);

idxStart = idxOn(runStarts(bestRun));
idxEnd = idxOn(runEnds(bestRun));
if maxRunLength < cfg.mode.Lmin
    warning('modeMask:ShortSegment', ...
        'Longest stable run is %d samples; configured minimum is %d samples.', ...
        maxRunLength, cfg.mode.Lmin);
end

segInfo.mask = mask;
segInfo.idxStart = idxStart;
segInfo.idxEnd = idxEnd;
segInfo.segLen = maxRunLength;
segInfo.segDuration_min = maxRunLength * cfg.dt / 60;
segInfo.coverage = nnz(mask) / n;
segInfo.segShare = maxRunLength / nnz(mask);
segInfo.thrP10 = thrP10;
segInfo.thrP90 = thrP90;
segInfo.ruleIdx = ruleIdx;
segInfo.baseIdx = baseIdx;
segInfo.baseEnd = baseEnd;
segInfo.nValid = nValid;
segInfo.levelMin = cfg.mode.levelMin;
segInfo.Lmin = cfg.mode.Lmin;

end
