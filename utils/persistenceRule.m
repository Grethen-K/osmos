function [alarm, events] = persistenceRule(exc, cfg, sampleIdx)
% PERSISTENCERULE Apply the persistence rule without crossing time gaps.

if nargin < 3
    sampleIdx = (1:numel(exc)).';
end
exc = logical(exc(:));
sampleIdx = sampleIdx(:);

if numel(sampleIdx) ~= numel(exc)
    error('persistenceRule:IndexSize', 'sampleIdx and exc must have equal lengths.');
end
if any(diff(sampleIdx) <= 0)
    error('persistenceRule:IndexOrder', 'sampleIdx must be strictly increasing.');
end

w = cfg.persist.win;
m = cfg.persist.minHit;
cd = cfg.persist.cooldown;
if w < 1 || m < 1 || m > w || cd < 0 || ...
        any([w m cd] ~= floor([w m cd]))
    error('persistenceRule:BadSettings', 'Invalid persistence settings.');
end

n = numel(exc);
alarm = false(n, 1);
events = struct('start', {}, 'end', {}, 'peak', {});
if n == 0
    return;
end

%% Split at gaps so separated operating periods are never joined
breaks = find(diff(sampleIdx) > 1);
segStarts = [1; breaks + 1];
segEnds = [breaks; n];

for g = 1:numel(segStarts)
    a = segStarts(g);
    b = segEnds(g);
    [alarmLocal, eventsLocal] = persistenceContiguous(exc(a:b), w, m, cd);
    alarm(a:b) = alarmLocal;
    for j = 1:numel(eventsLocal)
        ev = eventsLocal(j);
        ev.start = ev.start + a - 1;
        ev.end = ev.end + a - 1;
        ev.peak = ev.peak + a - 1;
        events(end + 1, 1) = ev; %#ok<AGROW>
    end
end
end

function [alarm, events] = persistenceContiguous(exc, w, m, cd)
% Evaluate one contiguous run.
n = numel(exc);
alarm = false(n, 1);
events = struct('start', {}, 'end', {}, 'peak', {});
i = w;
while i <= n
    if sum(exc(i-w+1:i)) >= m
        alarm(i) = true;
        ev.start = i - w + 1;
        ev.end = i;
        [~, pk] = max(double(exc(i-w+1:i)));
        ev.peak = i - w + pk;
        events(end + 1, 1) = ev; %#ok<AGROW>
        i = i + cd + 1; % Skip all overlapping windows
    else
        i = i + 1;
    end
end
end
