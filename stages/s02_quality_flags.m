function [T, F, fq] = s02_quality_flags(T, cfg)
% S02_QUALITY_FLAGS Flag questionable raw measurements without changing data.

cols = cfg.colNames;
x = T{:, cols};
F = zeros(size(x));

for j = 1:numel(cols)
    F(:, j) = qflags(x(:, j), cfg, j);
end

%% Summarize quality flags
fq.flagNames = {'implausible', 'spike', 'frozen'};
fq.counts = zeros(numel(cols), 3);
for k = 1:3
    fq.counts(:, k) = sum(F == k, 1).';
end
fq.shareFlagged = sum(F > 0, 1).' / size(F, 1);
fq.totalFlaggedShare = mean(F(:) > 0);

%% Plot raw signals and flagged observations
if ~isfolder(cfg.resultsDir)
    mkdir(cfg.resultsDir);
end
fig = figure('Visible', 'off', 'Color', 'w');
tiledlayout(ceil(numel(cols) / 3), 3, 'TileSpacing', 'compact', 'Padding', 'compact');
for j = 1:numel(cols)
    nexttile;
    hold on;
    plot(T.time, x(:, j), '.', 'MarkerSize', 3, 'Color', [0.55 0.55 0.55]);
    bad = F(:, j) > 0;
    plot(T.time(bad), x(bad, j), '.', 'MarkerSize', 5, 'Color', [0.85 0.1 0.1]);
    title(sprintf('%s (flagged %.2f%%)', cols{j}, 100 * fq.shareFlagged(j)), ...
        'Interpreter', 'none');
    xlabel('Elapsed time');
    ylabel('Raw units');
    grid on;
    hold off;
end
sgtitle('Stage 2: raw measurements and quality flags');
exportgraphics(fig, fullfile(cfg.resultsDir, 'stage_02_flags.png'), 'Resolution', 150);
savefig(fig, fullfile(cfg.resultsDir, 'stage_02_flags.fig'));
close(fig);

cacheVersion = cfg.cacheVersion;
save(fullfile(cfg.resultsDir, 'stage_02.mat'), 'T', 'F', 'fq', 'cacheVersion');
fprintf('Stage 2: %.2f%% of raw values flagged; source data unchanged.\n', ...
    100 * fq.totalFlaggedShare);
end
