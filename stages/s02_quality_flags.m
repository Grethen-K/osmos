function [T, F, fq] = s02_quality_flags(T, cfg)
% S02_QUALITY_FLAGS  Stage 2: build quality flags, visual check, report.
%
% INPUT
%   T   - table from s01_import_audit
%   cfg - config struct
% OUTPUT
%   T   - unchanged data table (flags never delete rows)
%   F   - nRows x nCols integer flag matrix (see utils/qflags.m)
%   fq  - summary struct: counts and shares per flag class per column
%
% Expected result: share of flagged samples per column is small (< ~5 %)
% except genuinely faulty channels (e.g. a frozen sensor). Large shares
% indicate wrong physRange limits in config, not "bad data".

cols = cfg.colNames;
x    = T{:, cols};
F    = zeros(size(x));

for j = 1:numel(cols)
    F(:,j) = qflags(x(:,j), cfg, j);
end

%% Summary
fq.flagNames = {'implausible','spike','frozen'};
fq.counts = zeros(numel(cols), 3);
for k = 1:3
    fq.counts(:,k) = sum(F == k, 1).';
end
fq.shareFlagged = sum(F>0,1).' / size(F,1);

%% Visual check figure (all 13 signals + flags)
fig = figure('Units','normalized','Position',[0.02 0.05 0.96 0.85]);
nP = numel(cols);
for j = 1:nP
    subplot(ceil(nP/3), 3, j); hold on;
    plot(T.time, x(:,j), '.', 'MarkerSize', 3, 'Color', [0.6 0.6 0.6]);
    bad = F(:,j) > 0;
    plot(T.time(bad), x(bad,j), '.', 'MarkerSize', 5, 'Color', [0.85 0.1 0.1]);
    title(sprintf('%s (flagged %.2f%%)', cols{j}, 100*fq.shareFlagged(j)), ...
        'Interpreter','none');
    ylabel('raw units'); grid on;
end
sgtitle('Stage 2: raw signals with quality flags (red = flagged)');
print(fig, 'results/stage_02_flags.png', '-dpng', '-r150');
savefig(fig, 'results/stage_02_flags.fig');
close(fig);

cacheVersion = cfg.cacheVersion;
save('results/stage_02.mat', 'T', 'F', 'fq', 'cacheVersion');
fprintf('Stage 2 done: flagged %.2f%% of samples overall\n', 100*mean(F(:)>0));
end
