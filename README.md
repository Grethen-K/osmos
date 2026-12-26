# Osmos — PCA Fault Detection & Diagnosis

Проект для моделирования, обнаружения и диагностики аномалий процесса обратного осмоса методом главных компонент (PCA) в среде **MATLAB R2022a**.

## Требования
* MATLAB R2022a (или новее)
* Statistics and Machine Learning Toolbox *(укажите, если используются встроенные функции `pca`)*

## Порядок запуска скриптов

Запускайте скрипты последовательно из корневой папки проекта в MATLAB Command Window:

1. **`main.m`** — обучение базовой PCA-модели и расчет контрольных пределов.
2. **`inspect_osmosis_results.m`** — проверка и визуализация базовых результатов.
3. **`make_fault_copies.m`** — генерация тестовых наборов данных с неисправностями.
4. **`evaluate_fault_pca.m`** — оценка работы PCA-модели на данных с неисправностями.
5. **`diagnose_test_exceedances.m`** — диагностика превышений контрольных пределов.

### Быстрый запуск одной командой (опционально)
```matlab
run('main.m');
run('inspect_osmosis_results.m');
run('make_fault_copies.m');
run('evaluate_fault_pca.m');
run('diagnose_test_exceedances.m');