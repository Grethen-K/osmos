function [Tm, winInfo] = s03_aggregate(T, F, cfg)
% S03_AGGREGATE Preserve the original sampling interval without aggregation.

[Tm, winInfo] = aggregateMedian(T, F, cfg);

if isempty(Tm)
    error('s03:empty', 'No source samples are available after import.');
end

if height(Tm) ~= height(T) || ~isequaln(Tm{:, cfg.colNames}, T{:, cfg.colNames})
    error('s03:dataChanged', 'The raw-data pass-through changed source values.');
end

if ~isfolder(cfg.resultsDir)
    mkdir(cfg.resultsDir);
end
cacheVersion = cfg.cacheVersion;
save(fullfile(cfg.resultsDir, 'stage_03.mat'), ...
    'Tm', 'winInfo', 'cacheVersion');

fprintf('Stage 3: %d original samples retained; no aggregation performed.\n', height(Tm));
end
