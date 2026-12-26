function report = diagnose_test_exceedances(modeLabel)
% Diagnose saved test results without changing observations or limits.
% Run main first. Example: diagnose_test_exceedances('steady')
if nargin < 1 || isempty(modeLabel), modeLabel = 'steady'; end
root = fileparts(mfilename('fullpath'));
cfg = config();
rd = fullfile(root, cfg.resultsDir);
a = load(fullfile(rd, ['stage_09_' modeLabel '.mat']), 'model');
b = load(fullfile(rd, ['stage_10_' modeLabel '.mat']), 'thr');
c = load(fullfile(rd, ['stage_07_' modeLabel '.mat']), 'split');
d = load(fullfile(rd, ['stage_08_' modeLabel '.mat']), 'Ztest');
e = load(fullfile(rd, 'stage_03.mat'), 'Tm');
q = load(fullfile(rd, 'stage_02.mat'), 'F');
m = a.model; thr = b.thr; split = c.split; Tm = e.Tm;
T2 = m.statTest.T2(:); Q = m.statTest.Q(:);
idx = split.idxTestGlobal(:);
assert(numel(idx) == numel(T2) && size(d.Ztest,1) == numel(T2), ...
    'Saved test arrays are inconsistent. Run main again.');
valid = isfinite(T2) & isfinite(Q);
exT = valid & T2 > thr.T2;
exQ = valid & Q > thr.Q;
sourceRow = Tm.sampleIndex(idx);
flagCount = sum(q.F(idx,:) > 0, 2);
report = table(sourceRow, T2, Q, exT, exQ, flagCount);
fprintf('%s: limits T2=%.5g Q=%.5g; T2=%d/%d, Q=%d/%d exceedances.\n', ...
    modeLabel, thr.T2, thr.Q, nnz(exT), nnz(valid), nnz(exQ), nnz(valid));

% An operating-state proxy from the scenario generator, for diagnosis only.
for part = {'train','test'}
    if strcmp(part{1}, 'train'), rows = split.idxTrainGlobal; else, rows = idx; end
    x = Tm{rows, {'P1_1','P1_2','P1_3','P1_4'}};
    pressurized = all(x(:,1:2) > 0.5, 2) & all(x(:,3:4) > 2, 2);
    fprintf('%s: pressure proxy %d/%d.\n', part{1}, nnz(pressurized), numel(rows));
end
severity = max(T2 / thr.T2, Q / thr.Q);
[~, order] = sort(severity, 'descend');
disp(report(order(1:min(10,numel(order))), :));

names = string(cfg.colNames(cfg.pcaCols)).';
Zc = d.Ztest - m.muPca;
R = Zc - (Zc * m.P) * m.P.';
meanShift = mean(d.Ztest, 1, 'omitnan') - m.muPca;
[~, orderShift] = sort(abs(meanShift), 'descend');
top = orderShift(1:min(5,numel(orderShift)));
disp(table(names(top), meanShift(top).', 'VariableNames', {'channel','shiftInTrainSD'}));
if any(exQ)
    meanQ = mean(R(exQ,:).^2, 1).';
    [~, orderQ] = sort(meanQ, 'descend');
    disp(table(names(orderQ), meanQ(orderQ), ...
        'VariableNames', {'channel','meanQContribution'}));
end
end
