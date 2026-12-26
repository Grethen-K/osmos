function save_plot_files(fig, folder, stem)
%SAVE_PLOT_FILES Export via new files; retain them if a target is locked.
if ~isfolder(folder)
    mkdir(folder);
end
for ext = {'.png', '.fig'}
    suffix = ext{1};
    temporary = [tempname(folder) suffix];
    destination = fullfile(folder, [stem suffix]);
    try
        if strcmp(suffix, '.png')
            exportgraphics(fig, temporary, 'Resolution', 150);
        else
            save_editable_fig(fig, temporary);
        end
    catch err
        if isfile(temporary), delete(temporary); end
        warning('savePlot:ExportFailed', 'Could not export %s: %s', destination, err.message);
        continue;
    end
    try
        [ok, message] = movefile(temporary, destination, 'f');
        if ~ok
            warning('savePlot:TargetBusy', 'Could not replace %s (%s). New file: %s', ...
                destination, message, temporary);
        end
    catch err
        warning('savePlot:TargetBusy', 'Could not replace %s (%s). New file: %s', ...
            destination, err.message, temporary);
    end
end
end
