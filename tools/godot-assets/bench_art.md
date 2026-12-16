# Узлы для мастерской

В каталоге `art/vehicles/<id>` рядом с кузовом лежит редактируемый файл `<id>-workshop.blend`. При открытии виден передний тормоз. Остальные сборки используют то же начало координат. В Outliner выключите коллекции `RotorF` и `ClampF` и включите нужную группу. Скрытые варианты открываются значком глаза. У деталей с `shop_tier` и `package_tier` одновременно показывают один уровень. Внутренние детали с `revealAt` открываются в разрезе.

## Повторная сборка

Источник геометрии находится в `bench_art.py`. Из корня репозитория в PowerShell можно собрать один комплект, указав путь к Blender 5.3 в `$Blender`.

```powershell
& $Blender --background --factory-startup --threads 4 --python-exit-code 1 --python tools/godot-assets/bench_art.py -- --car nord --out art/vehicles/nord
& $Godot --headless --path games/apex-grand-prix-godot --import
& $Godot --headless --path games/apex-grand-prix-godot --script res://tests/workshop_detail_test.gd
```

Команда пересоздаёт `bench-detail.glb` в папке узлов машины. Ключ `--out` также перезаписывает редактируемый файл Blender. Правки, внесённые вручную в Blender, при следующей генерации надо перенести в источник геометрии. Для литья и резины используются тайлы из `art/vehicles/aurora/textures`.

## Tempest X, лист 04

У Tempest X на стенде используются V10, семиступенчатая коробка с двумя сцеплениями и задний привод. Для отдельной сборки узлов замените в примере выше `--car nord --out art/vehicles/nord` на `--car tempest --out art/vehicles/tempest`.

Кузов и салон собираются по исходным точкам крепления из `Tempest-X.blend`. Открывайте готовую модель в `art/vehicles/tempest/Tempest-X-04.blend`. Исходную модель нужно сохранить для последующих сборок. Для упаковки игровых моделей нужны NumPy, SciPy, xatlas и embreex.

```powershell
$out = Join-Path $env:TEMP ("tempest-" + [guid]::NewGuid())
& $Blender --background --factory-startup --threads 4 --python-exit-code 1 --python tools/godot-assets/tempest_series_04.py -- --out $out --editable
python tools/godot-assets/veloce_bake.py $out games/apex-grand-prix-godot/assets/interiors --car tempest --rays 96 --resolution 2048
& $Godot --headless --path games/apex-grand-prix-godot --import
& $Godot --headless --path games/apex-grand-prix-godot --script res://tests/tempest_series_04_test.gd
```

Новая копия `Tempest-X-04.blend` останется в `$out`. При переносе зеркала меняйте вместе точки крепления в модели и положение отражающей поверхности в `tempest_body.gd` или `tempest_trim.gd`. Проверка обзора учитывает смещение головы пилота и передние стойки.

## Подключение следующей машины

1. Сверьте архитектуру двигателя, тип коробки, ведущую ось и подвеску с каталогом. Задайте размеры и точки креплений в миллиметрах, ось Y направлена вверх, Z вперёд. В экспортируемых координатах Godot используются метры.
2. Определите состав наборов в `workshop_detail.gd`. Aurora сохраняет исходные двигатель, механическую коробку и подвеску. У Veloce заменена кинематика V6, а у Nord весь силовой агрегат создан отдельно. Подвижный диск подключается к `wheel_spin_*`, неподвижный суппорт к `wheel_*`.
3. Обновите варианты узлов, точки осмотра и проверку источника сетки в `fleet_workshop_flow_test.gd`. Сверьте зазоры, нагрев и направление движений. Проверьте общий план, крупные планы, ручной стенд, разрез и возврат из разборки.
4. На вкладке «Детали» проверьте установку, возврат к штатной детали и просмотр без покупки. Шина и антикрыло здесь служат образцами пакетов. Внешность машины в гонке и её физика задаются отдельно.

Скорость вращения замедлена для осмотра. Двойное сцепление показывает выбранную передачу и предварительный выбор соседней. Температуры поступают из общей модели стенда. У отдельных болтов и колец нет самостоятельной тепловой модели.
