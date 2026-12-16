function cfg = config()
% CONFIG Project-wide settings for the osmosis monitoring pipeline.

%% Data source
cfg.dataDir     = 'data';
cfg.dataFile    = '1-5000.xlsx';
cfg.sheetName   = 1;
cfg.nCols       = 13;
cfg.startSample = 450;       % First numeric data row to retain (inclusive)

%% Signal names and groups
cfg.colNames = { ...
    'L_mid', ...
    'P1_1','P1_2','P1_3','P1_4','P1_5', ...
    'P2_1','P2_2','P2_3','P2_4','P2_5', ...
    'L_clean', ...
    'kappa_mid'};

cfg.pressureCols = 2:11;
cfg.levelCols    = [1 12];
cfg.condCols     = 13;
cfg.pcaCols      = [cfg.pressureCols cfg.condCols];

%% Physical plausibility limits
cfg.physRange = [ ...
    0      100.6; ... % L_mid
    0       16.072; ... % P1_1
    0       16.072; ... % P1_2
    0       16.072; ... % P1_3
    0       16.072; ... % P1_4
    0        0.472; ... % P1_5
    0       16.072; ... % P2_1
    0       16.072; ... % P2_2
    0       16.072; ... % P2_3
    0       16.072; ... % P2_4
    0        0.872; ... % P2_5
    0      100.6; ... % L_clean
    0     2000];        % kappa_mid; confirm units and sensor range

%% Sampling
cfg.dt           = 15;       % Sampling interval in seconds
cfg.dtTolerance  = 0.05;     % Reserved for data with real timestamps
cfg.winLen       = 1;        % Compatibility only; raw samples are retained
cfg.maxWindows   = inf;      % Compatibility only; no aggregation is performed
cfg.maxBadFrac   = 0.5;      % Compatibility only; no windows are discarded
cfg.cacheVersion = 5;        % Increment after changing cached data semantics

%% Quality flags
cfg.flag.kernelConst = 8;
cfg.flag.spikeK      = 8;
cfg.flag.stuckEps    = 1e-6;

%% Stable operating mode
cfg.mode.levelMin    = 10;
cfg.mode.percentiles = [5 95];
cfg.mode.pBase       = 0.60; % Must match the first chronological split block
cfg.mode.Lmin        = ceil(50 * 60 / cfg.dt); % Minimum stable run: 50 minutes
cfg.mode.closeGap    = 0; % Do not bridge excursions or time gaps

%% Optional pressure-difference features
cfg.dpOrderConfirmed = false; % Enable only after P&ID confirmation

%% Optional temperature compensation
cfg.tempCol   = [];
cfg.alphaCond = 0.02;

%% Chronological split
cfg.splitRatio = [0.60 0.20 0.20];

%% Standardization
cfg.sigmaEps = 1e-12;

%% Output
cfg.resultsDir = 'results';

%% PCA model selection
cfg.pca.varExplained = 0.95;
cfg.pca.recTol       = 0.02;

%% Empirical control limits
cfg.thrPercentile = 99;
cfg.minValN       = 200;

%% Persistence rule
cfg.persist.win      = ceil(5 * 60 / cfg.dt); % Five-minute window
cfg.persist.minHit   = ceil(0.60 * cfg.persist.win); % 60 percent of samples
cfg.persist.cooldown = cfg.persist.win - 1;
cfg.winMinutes       = cfg.dt / 60;

cfg.randomSeed = 42;
end
