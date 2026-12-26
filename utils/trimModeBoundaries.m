function modeId = trimModeBoundaries(modeId, trimK)
%TRIMMODEBOUNDARIES Remove mode edges and invalidate runs with no safe interior.

if ~isscalar(trimK) || ~isfinite(trimK) || trimK < 0 || trimK ~= floor(trimK)
    error('trimModeBoundaries:BadTrim', 'trimK must be a nonnegative integer.');
end

modeId = modeId(:);
if trimK == 0 || isempty(modeId)
    return;
end

modeIdTrim = modeId;
d = [true; diff(modeId) ~= 0];
rs = find(d);
re = [rs(2:end) - 1; numel(modeId)];

for i = 1:numel(rs)
    if modeId(rs(i)) == 0
        continue;
    end

    if re(i) - rs(i) + 1 <= 2 * trimK
        modeIdTrim(rs(i):re(i)) = 0;
    else
        modeIdTrim(rs(i):rs(i) + trimK - 1) = 0;
        modeIdTrim(re(i) - trimK + 1:re(i)) = 0;
    end
end

modeId = modeIdTrim;
end
