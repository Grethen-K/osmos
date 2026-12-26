function test_trim_mode_boundaries
root = fileparts(fileparts(mfilename('fullpath')));
addpath(fullfile(root, 'utils'));

modeId = [0; ones(4, 1); 0; 2 * ones(16, 1); 0];
trimmed = trimModeBoundaries(modeId, 7);

assert(all(trimmed(2:5) == 0));
assert(isequal(trimmed(14:15), [2; 2]));
assert(nnz(trimmed == 2) == 2);
fprintf('Mode-boundary trimming test passed.\n');
end
