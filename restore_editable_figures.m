function restore_editable_figures
% Create visible, editable copies of existing project FIG files.
% Originals remain unchanged. Run from MATLAB in the project directory.
root = fileparts(mfilename('fullpath'));
addpath(fullfile(root, 'utils'));
cfg = config();
source = fullfile(root, cfg.resultsDir);
destination = fullfile(source, 'editable_figures');
if ~isfolder(destination), mkdir(destination); end
files = dir(fullfile(source, '*.fig'));
for i = 1:numel(files)
    inputFile = fullfile(source, files(i).name);
    outputFile = fullfile(destination, files(i).name);
    if isfile(outputFile)
        fprintf('Already exists, skipped: %s\n', outputFile);
        continue;
    end
    fig = [];
    try
        fig = openfig(inputFile, 'new', 'invisible');
        save_editable_fig(fig, outputFile);
        fprintf('Saved: %s\n', outputFile);
    catch err
        warning('restoreFigures:Failed', '%s: %s', inputFile, err.message);
    end
    if ~isempty(fig) && isgraphics(fig, 'figure'), close(fig); end
end
end
