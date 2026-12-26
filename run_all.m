function run_all()
% RUN_ALL Последовательный запуск всех основных скриптов пайплайна Osmos.
%   Совместимо с MATLAB R2022a.
%
%   Запуск выполняется в base workspace через evalin('base', ...), чтобы:
%   1) внутренние команды `clear` внутри отдельных скриптов не ломали цикл;
%   2) переменные, созданные в одном скрипте, оставались доступными для
%      следующего (если обмен идет через workspace, а не только через .mat).
%
%   При необходимости измените порядок или закомментируйте нужные шаги
%   в массиве `steps` ниже.

    % Переход в корневую папку проекта (где лежит run_all.m)
    projectRoot = fileparts(mfilename('fullpath'));
    if ~isempty(projectRoot)
        cd(projectRoot);
    end

    % Список скриптов в порядке выполнения:
    % {Имя файла, Краткое описание этапа}
    steps = {
        'main.m',                       'Обучение базовой PCA-модели и расчет пределов';
        'make_fault_copies.m',          'Генерация тестовых данных с неисправностями';
        'evaluate_fault_pca.m',         'Оценка PCA-модели на данных с неисправностями';
        'inspect_osmosis_results.m',    'Проверка и визуализация результатов';
        'diagnose_test_exceedances.m',  'Диагностика превышений контрольных пределов'
    };

    fprintf('============================================================\n');
    fprintf('  Запуск пайплайна Osmos (%s)\n', datestr(now, 'yyyy-mm-dd HH:MM:SS'));
    fprintf('  Рабочая папка: %s\n', pwd);
    fprintf('============================================================\n\n');

    % Предварительная проверка наличия всех файлов
    missingFiles = {};
    for i = 1:size(steps, 1)
        scriptFile = steps{i, 1};
        if ~isfile(fullfile(pwd, scriptFile))
            missingFiles{end+1} = scriptFile; %#ok<AGROW>
        end
    end

    if ~isempty(missingFiles)
        error('run_all:MissingScripts', ...
            'Не найдены следующие скрипты в папке %s:\n  - %s', ...
            pwd, strjoin(missingFiles, '\n  - '));
    end

    totalTimer = tic;

    for i = 1:size(steps, 1)
        scriptFile  = steps{i, 1};
        description = steps{i, 2};

        fprintf('[%d/%d] Запуск: %s — %s\n', i, size(steps, 1), scriptFile, description);
        stepTimer = tic;

        try
            % Выполняем скрипт в base workspace
            [~, functionName] = fileparts(scriptFile);
            feval(functionName);
            fprintf('      Готово за %.2f сек.\n\n', toc(stepTimer));
        catch ME
            fprintf(2, '      ОШИБКА в скрипте %s (через %.2f сек):\n', scriptFile, toc(stepTimer));
            fprintf(2, '      %s\n\n', ME.message);
            rethrow(ME);
        end
    end

    fprintf('============================================================\n');
    fprintf('  Пайплайн успешно завершен за %.2f сек.\n', toc(totalTimer));
    fprintf('============================================================\n');
end
