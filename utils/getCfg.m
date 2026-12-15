function v = getCfg(cfg, name, default)
% GETCFG  Безопасное чтение поля cfg с точечной нотацией и default-значением.
% Пример: v = getCfg(cfg, 'pca.varExplained', 0.95)
% Если поле отсутствует - возвращается default (без ошибки).
parts = strsplit(name, '.');
s = cfg;
for i = 1:numel(parts)
    if ~isstruct(s) || ~isfield(s, parts{i})
        v = default;
        return;
    end
    s = s.(parts{i});
end
v = s;
end