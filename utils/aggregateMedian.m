function [Tm, winInfo] = aggregateMedian(T, F, cfg)
% AGGREGATEMEDIAN Legacy function name; return raw data without modification.

if nargin < 3
    error('aggregateMedian:BadInput', 'T, F, and cfg are required.');
end
if size(F, 1) ~= height(T) || size(F, 2) ~= numel(cfg.colNames)
    error('aggregateMedian:FlagSize', 'F must match the raw data dimensions.');
end

Tm = T;
winInfo.nWindows = height(T);
winInfo.nDiscarded = 0;
winInfo.winLen = 1;
winInfo.sampleInterval_sec = cfg.dt;
winInfo.aggregationApplied = false;
winInfo.note = 'Raw observations passed through unchanged.';
end
