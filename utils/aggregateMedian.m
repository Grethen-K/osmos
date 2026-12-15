function [Tm, winInfo] = aggregateMedian(T, F, cfg)
% AGGREGATEMEDIAN  Median aggregation of raw signals into 1-minute windows.
%
% INPUT
%   T  - table from s01 (raw step, includes 'time')
%   F  - flag matrix nRows x nCols (0 ok, >0 flagged)
%   cfg- config struct
% OUTPUT
%   Tm     - aggregated table: one row per complete-enough window
%   winInfo- struct: window centres, number of windows, discarded count
%
% RULE
%   Median over cfg.winLen raw samples. A window is DISCARDED if more
%   than cfg.maxBadFrac of its measurements carry a flag.

cols  = cfg.colNames;
x     = T{:, cols};
nW    = floor(size(x,1) / cfg.winLen);
nDrop = 0;

vals = nan(nW, numel(cols));
tW   = NaT(nW, 1);

for w = 1:nW
    rIdx = (w-1)*cfg.winLen + (1:cfg.winLen);
    fracBad = nnz(F(rIdx,:) > 0) / numel(F(rIdx,:));
    if fracBad > cfg.maxBadFrac
        nDrop = nDrop + 1;
        continue;
    end
    % Median per column; flagged samples are excluded, not zeroed.
    for j = 1:numel(cols)
        good = F(rIdx, j) == 0;
        if any(good)
            vals(w, j) = median(x(rIdx(good), j), 'omitnan');
        end
    end
    tW(w) = T.time(rIdx(end));   % window labelled by its last sample
end

keep = ~isnat(tW);
Tm = array2table(vals(keep, :), 'VariableNames', cols);
Tm.time = tW(keep);

winInfo.nWindows   = nnz(keep);
winInfo.nDiscarded = nDrop;
winInfo.winLen     = cfg.winLen;

if winInfo.nWindows > cfg.maxWindows
    warning('agg:tooMany', 'Got %d windows, expected <= %d.', ...
        winInfo.nWindows, cfg.maxWindows);
end
end
