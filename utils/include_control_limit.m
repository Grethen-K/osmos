function include_control_limit(ax, limit)
%INCLUDE_CONTROL_LIMIT Keep the control limit inside the visible y range.
validateattributes(limit, {'numeric'}, {'scalar','real','finite'});
limits = ylim(ax);
lo = min(limits(1), limit);
hi = max(limits(2), limit);
pad = 0.04 * max(hi - lo, max(abs([lo hi])) * 1e-6);
if pad == 0, pad = 1e-6; end
ylim(ax, [lo - pad, hi + pad]);
end
