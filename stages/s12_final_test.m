function fin = s12_final_test(model, thr, cfg)
% S12_FINAL_TEST  Этап 12: итоговый тест ЗАМОРОЖЕННОЙ модели на test.
% Модель не переобучается и пороги не пересчитываются - только применение.

cfg.persist.win      = getCfg(cfg, 'persist.win', 5);
cfg.persist.minHit   = getCfg(cfg, 'persist.minHit', 3);
cfg.persist.cooldown = getCfg(cfg, 'persist.cooldown', 4);

exc = model.statTest.T2 > thr.T2 | model.statTest.Q > thr.Q;
[alarm, events] = persistenceRule(exc, cfg);

nTest = numel(model.statTest.T2);
hours = nTest * cfg.winMinutes / 60;   % 1 окно = winMinutes минут

%% --- Метрики ---
fin.nTest          = nTest;
fin.hours          = hours;
fin.fracExcT2      = mean(model.statTest.T2 > thr.T2);
fin.fracExcQ       = mean(model.statTest.Q  > thr.Q);
fin.nAlarms        = nnz(alarm);
fin.alarmsPerHour  = fin.nAlarms / hours;
fin.events         = events;
fin.thr            = thr;
fin.modelK         = model.k;
fin.disclaimer     = thr.disclaimer;

%% --- Таблица событий (пиковые значения внутри окна события) ---
if isempty(events)
    Tevt = table([], [], [], [], [], 'VariableNames', ...
        {'startWin','endWin','durMin','T2max','Qmax'});
else
    s = [events.start]';  e = [events.end]';
    T2m = arrayfun(@(a,b) max(model.statTest.T2(a:b), [], 'omitnan'), s, e);
    Qm  = arrayfun(@(a,b) max(model.statTest.Q(a:b),  [], 'omitnan'), s, e);
    Tevt = table(s, e, (e-s+1)*cfg.winMinutes, T2m(:), Qm(:), 'VariableNames', ...
        {'startWin','endWin','durMin','T2max','Qmax'});
end
fin.eventsTable = Tevt;
writetable(Tevt, fullfile(cfg.resultsDir, 'events_test.csv'));

fprintf('\n=== Этап 12: итоговый тест (модель заморожена) ===\n');
fprintf('test: %d окон (%.1f ч). Превышения: T2 %.2f%%, Q %.2f%%\n', ...
    nTest, hours, 100*fin.fracExcT2, 100*fin.fracExcQ);
fprintf('Итоговых тревог: %d (%.2f/час). Событий: %d (events_test.csv)\n', ...
    fin.nAlarms, fin.alarmsPerHour, height(Tevt));

%% --- Фигура: T2 и Q с порогами и тревогами ---
if ~exist(cfg.resultsDir, 'dir'), mkdir(cfg.resultsDir); end
fig = figure('Visible','off', 'Color','w');
tiledlayout(2,1);
nexttile;
plot(model.statTest.T2, 'b', 'LineWidth', 0.8); hold on;
yline(thr.T2, '--r', 'thr_{T2}');
plot(find(alarm), model.statTest.T2(alarm), 'rv', 'MarkerFaceColor','r');
title('Test: T^2 (замороженная модель)'); grid on; ylabel('T^2');

nexttile;
plot(model.statTest.Q, 'b', 'LineWidth', 0.8); hold on;
yline(thr.Q, '--r', 'thr_Q');
plot(find(alarm), model.statTest.Q(alarm), 'rv', 'MarkerFaceColor','r');
title('Test: Q (SPE)'); grid on; xlabel('Окно'); ylabel('Q');
exportgraphics(fig, fullfile(cfg.resultsDir, 'fig12_final_test.png'), 'Resolution', 150);
savefig(fig, fullfile(cfg.resultsDir, 'fig12_final_test.fig'));
close(fig);

S.fin = fin;  S.cacheVersion = cfg.cacheVersion;
save(fullfile(cfg.resultsDir, 'stage_12.mat'), '-struct', 'S');
end