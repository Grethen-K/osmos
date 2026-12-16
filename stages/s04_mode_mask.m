function [mask, segInfo] = s04_mode_mask(Tm, cfg)
% S04_MODE_MASK Apply stable-mode limits and report selected observations.

[mask, segInfo] = modeMask(Tm, cfg);

fprintf('\n=== Stage 4: stable operating mode ===\n');
fprintf('All samples: %d; stable samples: %d (coverage %.1f%%).\n', ...
    height(Tm), nnz(mask), 100 * segInfo.coverage);
fprintf('Longest stable run: %d..%d (%d samples; %.1f min).\n', ...
    segInfo.idxStart, segInfo.idxEnd, segInfo.segLen, segInfo.segDuration_min);

if ~isfolder(cfg.resultsDir)
    mkdir(cfg.resultsDir);
end

x = (1:height(Tm)).';
fig = figure('Visible', 'off', 'Color', 'w');
tiledlayout(2, 1);

nexttile;
plot(x, Tm{:, cfg.colNames(cfg.pressureCols)}, 'LineWidth', 0.7);
hold on;
for j = 1:numel(cfg.pressureCols)
    y = Tm{:, cfg.colNames{cfg.pressureCols(j)}};
    plot(x(mask), y(mask), '.', 'Color', [0.0 0.55 0.15], 'MarkerSize', 5);
end
hold off;
title('Pressure signals; selected stable observations marked');
xlabel('Source observation index (15 s sampling)');
ylabel('Pressure');
grid on;

nexttile;
plot(x, Tm{:, cfg.colNames(cfg.levelCols)}, 'LineWidth', 0.8);
hold on;
for j = 1:numel(cfg.levelCols)
    y = Tm{:, cfg.colNames{cfg.levelCols(j)}};
    plot(x(mask), y(mask), '.', 'Color', [0.0 0.55 0.15], 'MarkerSize', 5);
end
yline(cfg.mode.levelMin, '--r', 'L_{min}');
hold off;
title('Tank levels; selected stable observations marked');
xlabel('Source observation index (15 s sampling)');
ylabel('Level');
grid on;

exportgraphics(fig, fullfile(cfg.resultsDir, 'fig04_mode_mask.png'), 'Resolution', 150);
savefig(fig, fullfile(cfg.resultsDir, 'fig04_mode_mask.fig'));
close(fig);

S.mask = mask;
S.segInfo = segInfo;
S.cacheVersion = cfg.cacheVersion;
save(fullfile(cfg.resultsDir, 'stage_04.mat'), '-struct', 'S');
end
