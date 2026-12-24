function test_pca_control_limits
% Run from the project root after adding utils to the path.
root = fileparts(fileparts(mfilename('fullpath')));
addpath(fullfile(root, 'utils'));

conf = 0.99;
L = pca_control_limits([4 2 0.5 0.5 0.5], 2, 100, conf);
% Closed-form F quantile for numerator degrees of freedom 2.
fExpected = 49 * ((1-conf)^(-1/49) - 1);
assert(abs(L.T2 - (101*2/98)*fExpected) < 1e-9);
% Three equal residual eigenvalues give h0 = 1/3.
z = norminv(conf);
qExpected = 1.5 * (1 - 2/(9*3) + z*sqrt(2/(9*3)))^3;
assert(abs(L.h0 - 1/3) < 1e-12);
assert(abs(L.Q - qExpected) < 1e-9);
assert(isequal(L.theta, [1.5 0.75 0.375]));

try
    pca_control_limits([4 2], 2, 100, conf);
    error('test:MissingError', 'Expected an error for zero residual space.');
catch err
    assert(strcmp(err.identifier, 'pcaLimits:NoResidualSpace'));
end
fprintf('PCA control limit tests passed.\n');
end
