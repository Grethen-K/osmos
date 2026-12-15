function [Tm, winInfo] = s03_aggregate(T, F, cfg)
% S03_AGGREGATE  Stage 3: median aggregation to 1-minute windows.
%
% INPUT
%   T, F - from stages 1 and 2
%   cfg  - config struct
% OUTPUT
%   Tm      - aggregated table (<= cfg.maxWindows rows)
%   winInfo - window statistics
%
% Expected result: ~1250 windows for a full ~20.8 h record. A 5-minute
% variant (winLen = 20) is intentionally NOT used here; it is kept only
% for a robustness check in later stages (~250 windows is too few).

[Tm, winInfo] = aggregateMedian(T, F, cfg);

if isempty(Tm)
    error('s03:empty', 'Aggregation produced no windows; check flags/limits.');
end

%% Visual check: raw vs aggregated on a few channels
showCols = [cfg.pressureCols(1), cfg.pressureCols(6), cfg.condCols, cfg.levelCols];
nPlotCols = ceil(sqrt(numel(showCols)));
nPlotRows = ceil(numel(showCols) / nPlotCols);
fig = figure('Units','normalized','Position',[0.05 0.1 0.9 0.75]);
for i = 1:numel(showCols)
    j = showCols(i);
    subplot(nPlotRows,nPlotCols,i); hold on;
    plot(T.time, T{:,j}, '.', 'MarkerSize', 3, 'Color', [0.75 0.75 0.75]);
    plot(Tm.time, Tm{:,j}, '-', 'LineWidth', 1.2);
    title(Tm.Properties.VariableNames{j}, 'Interpreter','none');
    legend('raw 15 s','median 1 min','Location','best'); grid on;
end
sgtitle('Stage 3: raw vs median-aggregated (1-minute windows)');
print(fig, 'results/stage_03_aggregate.png', '-dpng', '-r150');
savefig(fig, 'results/stage_03_aggregate.fig');
close(fig);

cacheVersion = cfg.cacheVersion;
save('results/stage_03.mat', 'Tm', 'winInfo', 'cacheVersion');
fprintf('Stage 3 done: %d windows kept, %d discarded\n', ...
    winInfo.nWindows, winInfo.nDiscarded);
end
