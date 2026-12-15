function cfg = config()
% CONFIG  Project-wide constants for the osmosis monitoring prototype.

%% Data source
cfg.dataDir   = 'data';
cfg.dataFile  = '1-5000.xlsx';
cfg.sheetName = 1;
cfg.nCols     = 13;

%% Column naming
cfg.colNames = { ...
    'L_mid', ...
    'P1_1','P1_2','P1_3','P1_4','P1_5', ...
    'P2_1','P2_2','P2_3','P2_4','P2_5', ...
    'L_clean', ...
    'kappa_mid'};

%% ИСПРАВЛЕНО: 12 = L_clean, 13 = kappa_mid
cfg.pressureCols = 2:11;
cfg.levelCols    = [1 12];
cfg.condCols     = 13;
cfg.pcaCols      = [cfg.pressureCols cfg.condCols];

%% Physical plausibility ranges
% Рассчитано по регламенту: эксплуат. диапазон ± 3·Δ,
% где Δ = Верхний_предел_шкалы × (класс_точности/100).
% Для давлений принята шкала 0–16 бар (класс 0,15) → Δ = 0,024.
% Нижние границы = 0 (штатный останов/опорожнение).
cfg.physRange = [ ...
    0      100.6; ...   % L_mid     (0–100 %, кл. 0,2)
    0       16.072; ... % P1_1
    0       16.072; ... % P1_2
    0       16.072; ... % P1_3
    0       16.072; ... % P1_4
    0        0.472; ... % P1_5      (экспл. 0–0,4)
    0       16.072; ... % P2_1
    0       16.072; ... % P2_2
    0       16.072; ... % P2_3
    0       16.072; ... % P2_4
    0        0.872; ... % P2_5      (экспл. 1–0,8 → max 0,8)
    0      100.6; ...   % L_clean   (0–100 %, кл. 0,2)
    0     2000];        % kappa_mid (единица и шкала требуют уточнения)

%% Sampling and aggregation
cfg.dt          = 15;
cfg.dtTolerance = 0.05;
cfg.winLen      = 4;
cfg.maxWindows  = 1250;
cfg.maxBadFrac  = 0.5;
cfg.cacheVersion = 4;     % +1 → пересчёт кэшей этапов 1–3 с новыми границами

%% Quality flags
cfg.flag.kernelConst = 8;
cfg.flag.spikeK      = 8;
cfg.flag.stuckEps    = 1e-6;

%% Этап 4: маска устойчивого режима
cfg.mode.levelMin    = 10;
cfg.mode.percentiles = [5 95];
cfg.mode.pBase       = 0.60;
cfg.mode.Lmin        = 50;    % 59-минутный сегмент есть; 120 - слишком жестко
cfg.mode.closeGap    = 10;

%% Этап 5
cfg.dpOrderConfirmed = false; % TRUE только после подтверждения P&ID!

%% Этап 6
cfg.tempCol   = [];
cfg.alphaCond = 0.02;

%% Этап 7
cfg.splitRatio = [0.60 0.20 0.20];

%% Этап 8
cfg.sigmaEps   = 1e-12;

%% Этапы 9-12
cfg.resultsDir       = 'results';
cfg.pca.varExplained = 0.95;
cfg.pca.recTol       = 0.02;
cfg.thrPercentile    = 99;
cfg.minValN          = 200;
cfg.persist.win      = 5;
cfg.persist.minHit   = 3;
cfg.persist.cooldown = 4;
cfg.winMinutes       = 1;

cfg.randomSeed = 42;
end