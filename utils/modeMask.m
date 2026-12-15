function [mask, segInfo] = modeMask(Tm, cfg)
% MODEMASK  Формирование маски устойчивого режима работы установки.
%
% Вход:
%   Tm  - таблица минутных окон (выход Этапа 3), столбцы именованы cfg.colNames
%   cfg - структура конфигурации (нужны cfg.levelCols, cfg.pressureCols,
%         cfg.mode.levelMin, cfg.mode.percentiles, cfg.mode.pBase, cfg.mode.Lmin)
%
% Выход:
%   mask    - логический вектор длины height(Tm); true = окно в устойчивом режиме
%   segInfo - структура с индексами самого длинного непрерывного сегмента,
%             длиной сегмента, долей покрытия и использованными порогами
%
% Логика:
%   1) Правила режима:
%      - давления: значение внутри [P10, P90];
%      - уровни:    значение внутри [P10, P90] И не ниже cfg.mode.levelMin.
%   2) Пороги P10/P90 оцениваются ТОЛЬКО на базовом окне —
%      первые cfg.mode.pBase (60%) валидных строк. Это защита от
%      data leakage: если считать перцентили по всему ряду, реальная
%      аномалия в конце ряда "растянет" границы и останется незамеченной.
%   3) Из всей маски выбирается самый длинный связный (без разрывов)
%      сегмент длиной >= cfg.mode.Lmin.

%% --- 0. Проверки входа ---
if ~istable(Tm)
    error('modeMask:BadInput', 'Tm должен быть таблицей (table).');
end
sigNames = cfg.colNames;   % имена сигналов в Tm
n = height(Tm);

lvlIdx  = cfg.levelCols;      % индексы столбцов уровней
presIdx = cfg.pressureCols;   % индексы столбцов давлений
ruleIdx = [lvlIdx presIdx];   % все столбцы, участвующие в правилах режима

%% --- 1. Валидные строки (без NaN в правилах) ---
Xrule = Tm{:, sigNames(ruleIdx)};
valid = all(~isnan(Xrule), 2);
nValid = nnz(valid);
if nValid < 10
    error('modeMask:TooFewValid', ...
        'Слишком мало валидных окон (%d) для оценки режима.', nValid);
end

%% --- 2. Базовое окно (без утечки данных) ---
% Берем ХРОНОЛОГИЧЕСКИ ПЕРВЫЕ cfg.mode.pBase доли валидных строк.
baseN   = max(10, ceil(cfg.mode.pBase * nValid));
baseIdx = find(valid);
baseIdx = baseIdx(1:baseN);   % индексы базового/обучающего окна

%% --- 3. Оценка порогов [P10, P90] на базовом окне ---
Xbase = Tm{baseIdx, sigNames(ruleIdx)};
pLo = cfg.mode.percentiles(1);
pHi = cfg.mode.percentiles(2);
thrP10 = prctile(Xbase, pLo, 1);   % 1 x numel(ruleIdx)
thrP90 = prctile(Xbase, pHi, 1);

% Индексы внутри Xrule: уровни идут первыми, давления — после
Xlvl  = Xrule(:, 1:numel(lvlIdx));
Xpres = Xrule(:, numel(lvlIdx)+1:end);

%% --- 4. Маска режима ---
maskLvl  = all(Xlvl  >= thrP10(1:numel(lvlIdx)), 2) & ...
           all(Xlvl  <= thrP90(1:numel(lvlIdx)), 2) & ...
           all(Xlvl  >= cfg.mode.levelMin, 2);
maskPres = all(Xpres >= thrP10(numel(lvlIdx)+1:end), 2) & ...
           all(Xpres <= thrP90(numel(lvlIdx)+1:end), 2);
mask = valid & maskLvl & maskPres;

%% --- 5. Замыкание коротких разрывов (между двумя true-пробегами) ---
if cfg.mode.closeGap > 0
    pad = [false; mask; false];
    d = diff(pad);
    runStart = find(d == 1);        % начала true-пробегов
    runEnd   = find(d == -1) - 1;   % концы true-пробегов
    for i = 1:numel(runStart)-1
        gap = runStart(i+1) - runEnd(i) - 1;
        if gap <= cfg.mode.closeGap
            mask(runEnd(i)+1 : runStart(i+1)-1) = true;  % зашить разрыв
        end
    end
end

%% --- 6. Поиск самого длинного связного сегмента ---
idxOn = find(mask);
if isempty(idxOn)
    error('modeMask:EmptyMask', ...
        'Маска режима пуста: ни одно окно не прошло правила.');
end
% Границы связных пробегов: разрыв > 1 между соседними индексами
brk   = find(diff(idxOn) > 1);
segStarts = [1; brk+1];          % позиции начал пробегов в idxOn
segEnds   = [brk; numel(idxOn)]; % позиции концов пробегов в idxOn
segLens   = segEnds - segStarts + 1;
[lmax, kBest] = max(segLens);

if lmax < cfg.mode.Lmin
    warning('modeMask:ShortSegment', ...
        ['Самый длинный связный сегмент (%d окон) короче Lmin=%d. ', ...
         'Используется он, но проверьте cfg.mode.* и качество данных.'], ...
        lmax, cfg.mode.Lmin);
end

idxStart = idxOn(segStarts(kBest));
idxEnd   = idxOn(segEnds(kBest));

%% --- 6. Сборка выходной структуры ---
segInfo.mask         = mask;               % полная маска (все окна)
segInfo.idxStart     = idxStart;           % глобальный индекс начала
segInfo.idxEnd       = idxEnd;             % глобальный индекс конца
segInfo.segLen       = idxEnd - idxStart + 1;
segInfo.coverage     = nnz(mask) / n;      % доля покрытия маской
segInfo.segShare     = segInfo.segLen / nnz(mask); % доля главного сегмента
segInfo.thrP10       = thrP10;
segInfo.thrP90       = thrP90;
segInfo.ruleIdx      = ruleIdx;
segInfo.baseIdx      = baseIdx;            % для аудита (что было базовым окном)
segInfo.levelMin     = cfg.mode.levelMin;
segInfo.Lmin         = cfg.mode.Lmin;
end