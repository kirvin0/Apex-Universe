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

## Pinnacle V12, лист 05

Две редактируемые сборки находятся в `art/vehicles/pinnacle`. Для кузова и салона откройте `Pinnacle-V12-05.blend`, для стенда — `pinnacle-workshop.blend`. В исходном `Pinnacle-V12.blend` хранится базовый каркас. Единицы размеров, оси и зависимости те же, что у Tempest.

```powershell
$out = Join-Path $env:TEMP ("pinnacle-" + [guid]::NewGuid())
& $Blender --background --factory-startup --threads 4 --python-exit-code 1 --python tools/godot-assets/pinnacle_series_05.py -- --out $out --editable
python tools/godot-assets/veloce_bake.py $out games/apex-grand-prix-godot/assets/interiors --car pinnacle --rays 96 --resolution 2048
& $Blender --background --factory-startup --threads 4 --python-exit-code 1 --python tools/godot-assets/bench_art.py -- --car pinnacle --out $out
& $Godot --headless --path games/apex-grand-prix-godot --import
& $Godot --headless --path games/apex-grand-prix-godot --script res://tests/pinnacle_series_05_test.gd
& $Godot --headless --path games/apex-grand-prix-godot --script res://tests/workshop_detail_test.gd
```

Перенесите проверенные файлы Blender из `$out` в папку модели. В игре кузов и кокпит крепятся к штатным узлам, колёса используют исходные шины. В гараже крыло стоит под углом 10°, на стенде угол задаёт настройка машины, на трассе его определяет физика. У коробки один первичный вал, семь пар шестерён и одно сцепление. Коленвал синхронизирован с двумя рядами по шесть цилиндров. Двенадцать дросселей открываются при нажатии газа, каждый из 24 толкателей двигает пару клапанов.

## Kerbside Turbo · лист 06

В `art/vehicles/kerbside` храните исходную сцену `Kerbside-Turbo.blend`, сборку кузова с салоном `Kerbside-Turbo-06.blend` и детали стенда `kerbside-workshop.blend`. При каждой сборке указывайте новую папку вывода. Переносите новые сцены после проверки.

```powershell
$out = Join-Path $env:TEMP ("kerbside-" + [guid]::NewGuid())
& $Blender --background --factory-startup --threads 4 --python-exit-code 1 --python tools/godot-assets/kerbside_series_06.py -- --out $out --editable
python tools/godot-assets/veloce_bake.py $out games/apex-grand-prix-godot/assets/interiors --car kerbside --rays 96 --resolution 2048
& $Blender --background --factory-startup --threads 4 --python-exit-code 1 --python tools/godot-assets/bench_art.py -- --car kerbside --out $out
& $Godot --headless --path games/apex-grand-prix-godot --import
& $Godot --headless --path games/apex-grand-prix-godot --script res://tests/kerbside_series_06_test.gd
& $Godot --headless --path games/apex-grand-prix-godot --script res://tests/workshop_detail_test.gd
```

В игре шины и диски вращаются на осях, суппорты остаются на ступицах. Угол крыла задаётся в настройках. Кузов использует краску выбранного игрока. Приборы показывают обороты, скорость, передачу, топливо, распределение тяги, температуры масла и охлаждающей жидкости. Рычаг секвентальной коробки после переключения возвращается в центр.

На стенде у четырёхцилиндрового оппозитного мотора индивидуальные шейки коленвала и четыре распредвала. Барабан переключения делает один шаг на передачу. У коробки один первичный вал, шесть пар шестерён и одно сцепление. Для полного привода на обеих осях есть дифференциалы и подвижные полуоси. Передняя колея 1520 мм, задняя 1540 мм, радиус шины 380 мм. Размеры задаются в `bench_art.py` и `workshop_detail.gd`.

## Подключение следующей машины

1. Сверьте архитектуру двигателя, тип коробки, ведущую ось и подвеску с каталогом. Задайте размеры и точки креплений в миллиметрах, ось Y направлена вверх, Z вперёд. В экспортируемых координатах Godot используются метры.
2. Определите состав наборов в `workshop_detail.gd`. Aurora сохраняет исходные двигатель, механическую коробку и подвеску. У Veloce заменена кинематика V6, а у Nord весь силовой агрегат создан отдельно. Подвижный диск подключается к `wheel_spin_*`, неподвижный суппорт к `wheel_*`.
3. Обновите варианты узлов, точки осмотра и проверку источника сетки в `fleet_workshop_flow_test.gd`. Сверьте зазоры, нагрев и направление движений. Проверьте общий план, крупные планы, ручной стенд, разрез и возврат из разборки.
4. На вкладке «Детали» проверьте установку, возврат к штатной детали и просмотр без покупки. Шина и антикрыло здесь служат образцами пакетов. Внешность машины в гонке и её физика задаются отдельно.

Скорость вращения замедлена для осмотра. Двойное сцепление показывает выбранную передачу и предварительный выбор соседней. Температуры поступают из общей модели стенда. У отдельных болтов и колец нет самостоятельной тепловой модели.
