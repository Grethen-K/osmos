function F = qflags(x, cfg, colIdx)
% QFLAGS  Per-column quality flags on the raw sampling step.
%
% INPUT
%   x   - numeric column vector (one signal, may contain NaN)
%   cfg - config struct
%   colIdx - corresponding row in cfg.physRange
% OUTPUT
%   F   - vector of integer flags, same length as x:
%           0  ok
%           1  physically implausible (outside cfg.physRange)
%           2  spike (sudden jump, robust z of first difference)
%           3  frozen sensor (constant or near-zero variation over kernel)
% NaNs propagate as flag 1 (missing = implausible record).
%
% Nothing is deleted; downstream stages decide how to use the flags.

n  = numel(x);
F  = zeros(n, 1);
ok = ~isnan(x);

%% Flag 1: outside physical range
if colIdx < 1 || colIdx > size(cfg.physRange, 1) || ...
        size(cfg.physRange, 2) ~= 2 || colIdx ~= floor(colIdx)
    error('qflags:invalidColumn', ...
        'colIdx must identify a row in cfg.physRange, which must have two columns.');
end
lo = cfg.physRange(colIdx, 1);
hi = cfg.physRange(colIdx, 2);
if ~isnan(lo) && ~isnan(hi)
    F(ok & (x < lo | x > hi)) = 1;
end
F(isnan(x)) = 1;   % missing values flagged, not silently kept

%% Robust scale for the jump test (median absolute deviation of dx)
dx  = diff(x);
dxr = dx(isfinite(dx));
if numel(dxr) >= 5
    s = 1.4826 * median(abs(dxr - median(dxr)));   % robust sigma
else
    s = 0;
end
if s > 0
    zdx = [0; abs(dx) / s];
    F(zdx > cfg.flag.spikeK & F == 0) = 2;
end

%% Flag 3: frozen / stuck sensor (rolling kernel of |dx|)
if ~isempty(dxr)
    k   = cfg.flag.kernelConst;
    absDx = abs(dx);
    firstFinite = find(isfinite(absDx), 1, 'first');
    lastFinite  = find(isfinite(absDx), 1, 'last');
    pad = [repmat(absDx(firstFinite), k-1, 1); absDx; ...
        repmat(absDx(lastFinite), k-1, 1)];
    mv  = movmedian(pad, [k-1 0]);           % trailing median over k samples
    mv  = mv(k : end-k+1);                   % align with dx
    frozen = [false; mv < cfg.flag.stuckEps];
    F(frozen & F == 0) = 3;
end
end
