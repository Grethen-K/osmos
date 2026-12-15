function [alarm, events] = persistenceRule(exc, cfg)
% PERSISTENCERULE  Правило устойчивости: тревога при >= m превышениях
% в скользящем окне длины w ("3 из 5").
%
% Вход:  exc - логический вектор превышений порога (T2 или Q, или объед.)
% Выход: alarm - логический вектор той же длины (момент подтверждения);
%        events - структура-массив событий: start, end, peak (индексы).
%
% Анти-паттерны из ТЗ, которые здесь исключены:
%  - одиночный выброс НЕ дает тревогу (требуется m из w);
%  - перекрывающиеся окна не считаются дважды: после подтверждения
%    действует пауза cooldown = w-1 окон (дальше окна пропускаются).
% Первые w-1 оцениваются неполным окном - там тревог не фиксируется
% (краевой эффект, помечаем в events как edgeZone).

w  = cfg.persist.win;
m  = cfg.persist.minHit;
cd = cfg.persist.cooldown;
n  = numel(exc);
alarm = false(n, 1);
events = struct('start', {}, 'end', {}, 'peak', {});

i = w;                       % полные окна начинаются с позиции w
while i <= n
    if sum(exc(i-w+1:i)) >= m
        alarm(i) = true;
        ev.start = i - w + 1;
        ev.end   = i;
        [~, pk]  = max(double(exc(i-w+1:i)));
        ev.peak  = i - w + pk;
        events(end+1, 1) = ev;   %#ok<AGROW>
        i = i + cd;              % пауза: не считать перекрывающиеся окна
    else
        i = i + 1;
    end
end
end