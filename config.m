function cfg = config()
% CONFIG Project-wide settings for the osmosis monitoring pipeline.

%% Data source
cfg.dataDir     = 'data';
cfg.dataFile    = '1-5000.xlsx';
cfg.sheetName   = 1;
cfg.nCols       = 13;
cfg.startSample = 450;       % First numeric data row to retain (inclusive)

%% Signal names and groups (column A = L_mid, intermediate tank level)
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
cfg.cacheVersion = 8;        % Two-block split: train+validation / test

%% Quality flags
cfg.flag.kernelConst = 8;
cfg.flag.spikeK      = 8;
cfg.flag.stuckEps    = 1e-6;

%% Operating-mode segmentation (3 modes on the L_mid level, column A)
%   mode ids: 1 = steady, 2 = rise, 3 = fall, 0 = invalid/unknown
cfg.mode3.levelCol       = 1;                     % L_mid (column A)
cfg.mode3.names          = {'steady', 'rise', 'fall'};
cfg.mode3.ids            = [1 2 3];
cfg.mode3.smoothWin      = 5;                     % median+mean smoothing, samples (75 s)
cfg.mode3.derivWin       = 9;                     % local-trend window, samples (135 s)

% --- Method selection ---
% 'slope' = approach A: hysteresis with soft fall + adaptive rise (default)
% 'band'  = approach B: explicit steady corridor [steadyBand(1), steadyBand(2)]
cfg.mode3.method         = 'band';

% --- Approach A thresholds (units/min via sigma multipliers) ---
cfg.mode3.slopeSigmaK_rise     = 1.5;   % legacy hard rise threshold (used for band cap)
cfg.mode3.slopeSigmaK_fall     = 3.0;   % legacy hard fall threshold (used for band cap)
cfg.mode3.slopeSigmaK_fallExit = 1.0;   % soft fall: enter at 3.0*sigma, exit at 1.0*sigma
cfg.mode3.slopeSigmaK_riseSlow = 1.0;   % slow rise enter/exit (catches ramps)
cfg.mode3.slopeSigmaK_riseFast = 2.0;   % fast rise hold: keeps slow neighbours in rise
cfg.mode3.absSlopeMin          = 0.5;   % absolute floor, level units per minute

% --- Approach B steady corridor (used only when method = 'band') ---
% Example: steady = slopes in [-0.3, +0.3] units/min; outside -> fall/rise by sign.
cfg.mode3.steadyBand     = [-0.3 0.3];  % [sMin, sMax], level units per minute

cfg.mode3.trimEdges = 7;         % обрезка 7 точек (105 сек) с каждого края режима
cfg.mode3.steadyGuardRatio = 0.65; % отсечение пограничного дрейфа внутри steady

cfg.mode3.minRun         = ceil(3 * 60 / cfg.dt); % shortest segment kept, samples (3 min)
cfg.mode3.closeGap       = 2;                     % bridge short gaps inside one mode, samples
cfg.mode3.levelMin       = [];                    % optional physical floor; [] disables
cfg.mode3.minModeSamples = 100;                   % skip PCA for a mode with fewer rows

%% Optional pressure-difference features
cfg.dpOrderConfirmed = false; % Enable only after P&ID confirmation

%% Optional temperature compensation
cfg.tempCol   = [];
cfg.alphaCond = 0.02;

%% Chronological split (applied inside the rows of each mode)
cfg.splitRatio = [0.70, 0.30];  % train + validation / test fractions

%% Standardization
cfg.sigmaEps = 1e-12;

%% Output
cfg.resultsDir = 'results';

%% PCA model selection
cfg.pca.varExplained = 0.95;
cfg.pca.recTol       = 0.02;

%% Theoretical control limits
cfg.thrPercentile = 99;     % Confidence level in percent
cfg.minTrainN     = 200;    % Warning threshold for reference block size

%% Persistence rule
cfg.persist.win      = ceil(5 * 60 / cfg.dt); % Five-minute window
cfg.persist.minHit   = ceil(0.60 * cfg.persist.win); % 60 percent of samples
cfg.persist.cooldown = cfg.persist.win - 1;
cfg.winMinutes       = cfg.dt / 60;

cfg.randomSeed = 42;
end
