function split = s07_time_split(X_norm, segInfo, cfg)
% S07_TIME_SPLIT  Этап 7: хронологическое разбиение на train/val/test.
% Вход:  X_norm - нормализованная матрица признаков (Этап 6);
%        segInfo - структура Этапа 4 (главный непрерывный сегмент).
% Выход: split - структура с ГЛОБАЛЬНЫМИ индексами строк:
%          split.idxTrain / split.idxVal / split.idxTest
%          split.nTrain / split.nVal / split.nTest, split.ratio
%
% Критично:
%   - НИКАКОГО перемешивания (shuffle): только последовательные блоки.
%   - Индексы берутся из НЕПРЕРЫВНОГО сегмента Этапа 4, поэтому в test
%     нет разрывов маски по построению. Это проверяется assert'ами.

%% --- Непрерывный сегмент (без разрывов по определению) ---
seg = (segInfo.idxStart : segInfo.idxEnd)';   % глобальные индексы строк
n   = numel(seg);
if n < 30
    error('s07:SegmentTooShort', ...
        'Непрерывный сегмент слишком короток (%d окон) для разбиения 60/20/20.', n);
end

r = cfg.splitRatio;   % [0.6 0.2 0.2]
nTrain = floor(r(1) * n);
nVal   = floor(r(2) * n);
nTest  = n - nTrain - nVal;   % остаток уходит в test, сумма = n точно
if nTest < 10
    warning('s07:SmallTest', 'Тестовая часть мала: %d окон.', nTest);
end

iTr = 1:nTrain;
iVa = nTrain+1 : nTrain+nVal;
iTe = nTrain+nVal+1 : n;

split.idxTrain = seg(iTr);
split.idxVal   = seg(iVa);
split.idxTest  = seg(iTe);
split.nTrain   = nTrain;
split.nVal     = nVal;
split.nTest    = nTest;
split.ratio    = [nTrain nVal nTest] / n;
split.segIdx   = seg;

%% --- Проверка стыковки границ (нет разрывов и наложений) ---
assert(split.idxTrain(end) + 1 == split.idxVal(1), ...
    's07:GapTrainVal', 'Разрыв между train и val!');
assert(split.idxVal(end) + 1 == split.idxTest(1), ...
    's07:GapValTest', 'Разрыв между val и test!');
assert(numel(unique([split.idxTrain; split.idxVal; split.idxTest])) == n, ...
    's07:Overlap', 'Есть пересечения между частями разбиения!');

fprintf('\n=== Этап 7: разбиение ===\n');
fprintf('Сегмент %d..%d (%d окон) -> train %d, val %d, test %d\n', ...
    segInfo.idxStart, segInfo.idxEnd, n, nTrain, nVal, nTest);
fprintf('Доли: %.3f / %.3f / %.3f (сумма = 1)\n', split.ratio);

%% --- Фигура: границы сплита на временном ряду ---
if ~exist(cfg.resultsDir, 'dir'), mkdir(cfg.resultsDir); end
fig = figure('Visible','off', 'Color','w');
y = X_norm(:, 1);   % первый признак для визуализации
plot(y, 'Color', [0.7 0.7 0.7], 'LineWidth', 0.6); hold on;
plot(split.idxTrain, y(split.idxTrain), 'b', 'LineWidth', 1.0);
plot(split.idxVal,   y(split.idxVal),   'g', 'LineWidth', 1.0);
plot(split.idxTest,  y(split.idxTest),  'r', 'LineWidth', 1.0);
xline(split.idxVal(1),   '--k', 'train|val');
xline(split.idxTest(1),  '--k', 'val|test');
title('Хронологическое разбиение train/val/test (первый признак)');
xlabel('Номер минутного окна'); ylabel('Значение'); grid on; hold off;
legend({'весь ряд','train','val','test'}, 'Location','best');

exportgraphics(fig, fullfile(cfg.resultsDir, 'fig07_time_split.png'), 'Resolution', 150);
savefig(fig, fullfile(cfg.resultsDir, 'fig07_time_split.fig'));
close(fig);

S.split = split;  S.cacheVersion = cfg.cacheVersion;
save(fullfile(cfg.resultsDir, 'stage_07.mat'), '-struct', 'S');
end