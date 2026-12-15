function [mask, segInfo] = s04_mode_mask(Tm, cfg)
% S04_MODE_MASK  Этап 4: выделение устойчивого режима.
% Input:  Tm  - table min windows; cfg - config.
% Output: mask, segInfo - из utils/modeMask.m.
% Save results/stage_04.mat, figure results/fig04_mode_mask.png/.fig.

[mask, segInfo] = modeMask(Tm, cfg);

fprintf('\n=== Этап 4: устойчивый режим ===\n');
fprintf('All windows: %d, windows in mask: %d (pokrytie %.1f%%)\n', ...
    height(Tm), nnz(mask), 100*segInfo.coverage);
fprintf('Main segment: window %d..%d, длина %d min (%.1f%% mask)\n', ...
    segInfo.idxStart, segInfo.idxEnd, segInfo.segLen, 100*segInfo.segShare);

%% --- Фигура: сигналы + затенение главного сегмента ---
if ~exist(cfg.resultsDir, 'dir'), mkdir(cfg.resultsDir); end
fig = figure('Visible','off', 'Color','w');
tiledlayout(2,1);

% Давления
nexttile;
plot(Tm{:, cfg.colNames(cfg.pressureCols)}, 'LineWidth', 0.8);
hold on;
yl = ylim;
patch([segInfo.idxStart segInfo.idxEnd segInfo.idxEnd segInfo.idxStart], ...
      [yl(1) yl(1) yl(2) yl(2)], [0.3 0.8 0.3], ...
      'FaceAlpha', 0.15, 'EdgeColor', 'none');
hold off;
title('Давления и маска устойчивого режима (зеленая зона)');
xlabel('Номер минутного окна'); ylabel('Давление'); grid on;

% Уровни
nexttile;
plot(Tm{:, cfg.colNames(cfg.levelCols)}, 'LineWidth', 0.9);
hold on;
yl = ylim;
patch([segInfo.idxStart segInfo.idxEnd segInfo.idxEnd segInfo.idxStart], ...
      [yl(1) yl(1) yl(2) yl(2)], [0.3 0.8 0.3], ...
      'FaceAlpha', 0.15, 'EdgeColor', 'none');
yline(cfg.mode.levelMin, '--r', 'L_{min}');
hold off;
title('Уровни и маска устойчивого режима');
xlabel('Номер минутного окна'); ylabel('Уровень, %'); grid on;

exportgraphics(fig, fullfile(cfg.resultsDir, 'fig04_mode_mask.png'), 'Resolution', 150);
savefig(fig, fullfile(cfg.resultsDir, 'fig04_mode_mask.fig'));
close(fig);

%% --- Кэш этапа ---
S.mask = mask;  S.segInfo = segInfo;  S.cacheVersion = cfg.cacheVersion;
save(fullfile(cfg.resultsDir, 'stage_04.mat'), '-struct', 'S');
end