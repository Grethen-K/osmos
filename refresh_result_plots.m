function refresh_result_plots()
%REFRESH_RESULT_PLOTS Redraw healthy test and fault plots from saved models.
% Requires main and make_fault_copies results. Does not refit PCA.
root = fileparts(mfilename('fullpath'));
addpath(genpath(root));
cfg = config();
cfg.resultsDir = fullfile(root, cfg.resultsDir);
for i = 1:numel(cfg.mode3.names)
    name = cfg.mode3.names{i};
    a = load(fullfile(cfg.resultsDir, ['stage_09_' name '.mat']), 'model');
    b = load(fullfile(cfg.resultsDir, ['stage_10_' name '.mat']), 'thr');
    c = load(fullfile(cfg.resultsDir, ['stage_07_' name '.mat']), 'split');
    s12_final_test(a.model, b.thr, cfg, c.split, name);
end
evaluate_fault_pca();
end
