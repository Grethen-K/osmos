function save_editable_fig(fig, filename)
%SAVE_EDITABLE_FIG Save a FIG that opens visibly for interactive editing.
% Restore the original visibility after saving (batch plots are hidden).
originalVisibility = fig.Visible;
restore = onCleanup(@() restoreVisibility(fig, originalVisibility));
fig.Visible = 'on';
savefig(fig, filename);
end

function restoreVisibility(fig, visibility)
if isgraphics(fig, 'figure')
    fig.Visible = visibility;
end
end
