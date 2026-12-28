# Blackstone Valley | APEX Grand Prix

Уровень готов к запуску из обычного проекта Godot 4.7.2. Исходные текстуры, Blender и Python для игры и экспорта готового уровня не нужны. Новая запечённая версия заменяет файлы в `games/apex-grand-prix-godot/assets/blackstone` и таблицы `data/blackstone*.json`. Кэш запекания хранится за пределами проекта. Расширение `.bsv` отмечено в Git как двоичное.

## Устройство мира

- В [roadbook.py](roadbook.py) лежат сплайны, ширина, профиль высот, связи, ключевые точки и зоны. +X направлен на восток, +Z на юг. Размер игровой области 4 × 4 км, основная сетка 4096² с шагом в метр. [landform.py](landform.py) согласует перекрёстки, отсыпки, карманы, дно и уклоны. Переход к дальнему рельефу и его эрозию задаёт [massif.py](massif.py).
- В [игровых скриптах](../../../games/apex-grand-prix-godot/scripts/roam/) карта не привязывает машину к дорожной оси. Высота определяет, на каком ярусе развязки находится автомобиль. Мосты, тоннели, берег, выходы скал, тела сооружений, корни и навигация используют результаты одного запекания. Проезд по просеке не зависит от того, открыта ли она на карте.
- [foundry.py](foundry.py) собирает [редактируемые объекты](../../../art/tracks/blackstone/blackstone.blend) и экспортирует геометрию в метрах. Координаты UV у деталей построек обозначают класс материала. Привязка настоящих сканов скал к рельефу находится в [talus.py](talus.py). Стволы, кроны, затенение, подлесок и корни строятся из одной схемы расположения деревьев.
- [sources.json](sources.json) содержит авторов, ссылки и контрольные суммы 107 исходных файлов из 23 наборов [Poly Haven CC0](https://polyhaven.com/license). Скачивание выполняется только при пересборке материалов. Шум контакта, брызги и удары собраны в [contact_sounds.py](contact_sounds.py). Эти слои смешиваются с общим звуком машины.
- [cartography.py](cartography.py) формирует рельеф карты и граф доступных связей. Навигатор учитывает разницу высот при соединении дорог. Прямой указатель на цель может вести через бездорожье. Скрытый проезд придётся найти самостоятельно.

### Рельеф и подлесок

После генерации леса и коллизий `ecology.py` строит карту влажности, сомкнутости крон, осыпей и придорожных полос с шагом 4 м. Высоту склонов меняет разреженный слой `gullies`. Его читают и отрисовка, и колёса. Генератор отклоняет изменения под дорогами и сооружениями. Порталы используют оси и профиль тоннелей из дорожного проекта. Уступы и валежник получают отдельные статические границы. После изменения гор повторите `horizon.py` для отражений. Экспорт Windows упаковывает готовые файлы BSV.

Трава берёт скорость в м/с из `WakeField`. Вокруг автомобиля обновляется сетка 12 × 12 с шагом 1,5 м. Дальние кроны и тени используют крупные составляющие того же потока. След стеблей хранится на 192 страницах по 3,2 м с шагом 10 см и восстанавливается за 19 секунд игрового времени. У грунта остаётся собственная долговременная память колеи. Проверки находятся в `tests/valley_meadow_test.gd` и `tests/valley_world_test.gd`.

### Кустарники 04B

[thicket.py](thicket.py) создаёт собственные модели, ветви, листовые пластинки и маски побегов по числовым параметрам. Для этих четырёх ресурсов не нужны чужие модели, фото, вспомогательные загрузки или фоновые сервисы. Они распространяются с игрой на условиях проекта. Основа размещения — карта Blackstone Valley, включая почву, рельеф, дороги, коллизии и слои леса. Исходные материалы остальных частей карты описаны выше.

Запустите `python -B tools/godot-assets/blackstone/thicket.py` из корня репозитория после сборки районов и экологии. Нужны NumPy, SciPy, OpenCV и zstandard. Начальное зерно 4230704. Вариант `--layout` повторяет только размещение и маску травы. Параметр `--pilot` ограничивает размещение двумя тестовыми районами. После него обязательно повторите обычную генерацию перед экспортом.

- В `brush_models.bsv` хранятся 18 разных каркасов. На каждый приходится по три уровня детализации с отдельными поверхностями древесины и листвы. Порядок семейств в `HABIT` определяет также жёсткость и оттенок.
- В `brush_sprays.bsv` хранятся 24 варианта дальних побегов с полями и цепочкой mip-уровней. Рядом с автомобилем листья образованы геометрией.
- В `brush_bank.bsv` размещение сгруппировано по квадратам 32 м. При загрузке исключаются действующие площадки и уточняется высота каждого корня. В основном банке леса сохраняются исходные коды 22 и 23, их вывод отключён. Папоротники и тростник продолжают использовать прежнюю схему.
- В `brush_cover.bsv` хранится маска разреживания высокой травы. Она не изменяет карту грунта, воду и физические препятствия.

За порывы и след отвечает `WakeField`, за примятие колёсами — общий слой травы. Движение кузова отклоняет восемь секторов в двух ярусах вокруг корня. Восстановление хранится только в локальном пуле до 128 растений. Смена клетки сохраняет непрерывность на стыках. Сеть передаёт обычные позы машин. Проверки геометрии, банка и отклика находятся в `tests/valley_brush_test.gd`.

## Расчёт контакта

Физика идёт с фиксированным шагом 1/60 с. Для четырёх колёс решаются реакции на продольное и поперечное скольжение, ход подвески, изменение опоры, температура и распределение нагрузки. В `footprints.py` радиусы, колея и ширина сверяются с игровыми моделями всех десяти машин. Нажмите F7 во время поездки, чтобы видеть исходные данные решателя.

В модели используются две зависимости из [материалов Project Chrono о механике грунта](https://www.projectchrono.org/assets/slides_3_0_0/5_Vehicle/1_ChronoVehicle.pdf#page=46). Закон Беккера связывает давление и осадку `p = (kc / b + kφ) zⁿ`. Кривая Яноши–Ханамото задаёт мобилизацию сопротивления сдвигу `1 − exp(−j / K)`. В игре они ограничены глубиной слоя, скоростью деформации и доступной тягой шины. Параметры подобраны для игры. Поле не калибровалось по лабораторным испытаниям почв.

Сетка контакта имеет шаг 10 см и страницы 32 × 32. В памяти находится до 480 горячих страниц. Изменённые дальние страницы временно сохраняются в сжатом виде на диске и перечитываются при возвращении. При выходе из поездки файл удаляется. Размер файла зависит от площади посещённого мягкого грунта. Высота, уплотнение, рыхлость, влажность, перенос материала, направление и след протектора читаются для физики и для отрисовки из одних данных. Движение воды приближено поверхностью над дном, сопротивлением, вытеснением и волновыми импульсами от колёс. Объёмная гидродинамика не рассчитывается.

## Пересборка уровня

Проверенная среда использует Blender 5.3, Godot 4.7.2, Python 3.13, NumPy 2.2.6, SciPy 1.18, OpenCV 4.12, Pillow 11.2.1, zstandard 0.25.0. Запускайте команды из корня репозитория в чистой рабочей копии. Для последних кадров нужен графический драйвер. Скрипты запускайте по одному. Остановитесь при ненулевом коде выхода.

```powershell
$kit = (Resolve-Path tools/godot-assets/blackstone).Path
$game = (Resolve-Path games/apex-grand-prix-godot).Path
$cache = Join-Path ([IO.Path]::GetTempPath()) "apex-blackstone-bake"
$source = Join-Path $cache "surfaces"
python "$kit/fetch_surfaces.py" "$source"
python "$kit/footprints.py"
blender --background --factory-startup --threads 3 --python-exit-code 1 --python "$kit/geology.py" -- "$cache"
blender --background --factory-startup --threads 3 --python-exit-code 1 --python "$kit/foundry.py"
godot --headless --path "$game" --import
godot --headless --path "$game" --script "$kit/pack.gd" -- "$source"
foreach ($tool in "detail","spatter","botany","nursery","littoral","contact_sounds") {
    python "$kit/$tool.py"
    if ($LASTEXITCODE) { throw $tool }
}
python "$kit/landform.py" --level 8 --cache "$cache/paved.npz"
python "$kit/massif.py"
foreach ($tool in "transport","town","furniture","forestry","rootstock","exposure") {
    python "$kit/$tool.py" "$cache"
    if ($LASTEXITCODE) { throw $tool }
}
foreach ($tool in "ecology","horizon","handwork","cartography","thicket") {
    python "$kit/$tool.py"
    if ($LASTEXITCODE) { throw $tool }
}
python "$kit/courtyards/build.py"
if ($LASTEXITCODE) { throw "courtyards" }
godot --path "$game" --script res://tests/valley_postcards.gd
```

После изменения леса обновите проверочные координаты в `valley_world_test.gd` по реальным перепадам высот рядом с дорогой и проедьте их в обоих повторах. При смене исходных моделей перегенерируйте ширину шин. Сверить записанные параметры можно командой `python tools/godot-assets/blackstone/footprints.py --check`.

После изменений старой застройки, леса и адресов повторите последний шаг [проездов и дворов](courtyards/README.md). Он согласует проёмы с дорожными ограждениями и контактами.

## Проверки

`tools/native-build.ps1 -ChecksOnly` включает проверки полигона, карты, общего гаража, меню, покрытия, колеи, звука, дворников и привязки колёс. `tools/godot-release/verify_package.gd` проверяет доступность уровня, сжатых данных, моделей и скриптов внутри экспортированной игры.

Для отдельных измерений на Windows используйте новый процесс PowerShell и временный каталог. Это исключает изменение реального профиля. У каждого параллельного запуска должен быть свой каталог. На macOS вместо APPDATA задайте изолированный HOME и убедитесь, что путь к данным игры начинается с APEX_ISOLATED_ROOT. Тесты с GPU запускайте отдельно от нагружающих систему задач.

```powershell
$game = (Resolve-Path games/apex-grand-prix-godot).Path
$scratch = Join-Path ([IO.Path]::GetTempPath()) ("blackstone-" + [guid]::NewGuid().ToString("N"))
New-Item -ItemType Directory -Path $scratch | Out-Null
$env:APEX_ISOLATED_ROOT = $scratch
$env:APEX_CAPTURE = $scratch
$env:APPDATA = $scratch
foreach ($test in "valley_departures_test","valley_progression_test") {
    godot --headless --path "$game" --script "res://tests/$test.gd"
    if ($LASTEXITCODE) { throw $test }
}
foreach ($mode in "race","valley","contracts","spin") {
    godot --headless --path "$game" --script res://tests/valley_economy_benchmark.gd -- $mode 3600 normal
    if ($LASTEXITCODE) { throw $mode }
}
godot --path "$game" --audio-driver Dummy --script res://tests/valley_terrain_gpu.gd
godot --path "$game" --audio-driver Dummy --script res://tests/valley_gpu_benchmark.gd -- --camera=mixed --car=tempest --warmup=3 --seconds=16 --msaa=2 --vsync --fps=60 --trace --frames "--output=$scratch/sites.json"
godot --path "$game" --audio-driver Dummy --script res://tests/valley_gpu_benchmark.gd -- --camera=mixed --car=aurora --warmup=3 --seconds=1340 --tour --cycle=104 --msaa=2 --vsync --fps=60 --trace --frames "--output=$scratch/tour.json"
```

Контрольный маршрут управляет рулём, тягой и тормозом. В длительном тесте автомобиль не переставляется между секторами. Сравнивайте одинаковые участки на разных кругах. В коротком тесте старт поочерёдно выполняется во всех двенадцати местах. Очки, расходы и время покупки в часовом сравнении зависят от траектории и манеры пилотирования. Время в меню из измерения исключено.

## Свет долины

После изменения рельефа, застройки, растительности или направления солнца обновите освещение после сборки основных данных мира. Нужны NumPy, OpenCV и zstandard из окружения подготовки карты, а также Godot 4.7.2 с графическим устройством. Из корня репозитория в PowerShell укажите путь к Godot в `$godot`.

```powershell
$tools = Join-Path $PWD 'tools/godot-assets/blackstone'
$env:APEX_PROBE_PATH = (New-Item -ItemType Directory -Path (Join-Path $env:TEMP ([guid]::NewGuid().ToString()))).FullName
python "$tools/irradiance.py"
if ($LASTEXITCODE) { throw 'Irradiance bake failed' }
& $godot --path "$PWD/games/apex-grand-prix-godot" --audio-driver Dummy --script "$tools/capture_volumes.gd"
if ($LASTEXITCODE) { throw 'Capture failed' }
python "$tools/pack_volumes.py" $env:APEX_PROBE_PATH
```

- `irradiance.bsv` хранит один диффузный отскок, видимость неба и дальнее перекрытие солнца рельефом. У сетки 1024 × 1024 та же точка отсчёта, что у исходных `altitude`, `survey` и `ground`. Проверьте освещение при смене высоты в тоннеле отдельно от верхнего слоя.
- Центры и границы 16 проб находятся в `scripts/roam/light_volumes.tscn`. Порядок узлов задаёт порядок слоёв в `light_volumes.bsv`. При изменении количества согласуйте размеры массивов в шейдере, загрузчике и упаковщике. После захвата проверьте 96 изображений и `bounds.json` в папке `APEX_PROBE_PATH`. Проезд под эстакадой и пересечение границы тоннеля помогают заметить ошибки привязки.
- В Windows штатный кинематографический режим использует MSAA ×8. Для сопоставления света при ×2 доступен параметр `APEXGrandPrix.exe -- --cinematic-msaa-2`. Вариант `--max-lighting` повышает число выборок лучей и поиска отражений в долине на кинематографическом уровне. Оба параметра можно указать вместе после разделителя `--`. Они действуют только на текущий процесс.

## Street premises (2.2.28)

The fixed plots live in `games/apex-grand-prix-godot/data/blackstone_premises.json`.
World X/Z and dimensions are metres, yaw is in radians, local +Z faces the street.
The plot origin is the centre of the plan at the door sill height. Keep the plot
ID when moving or renaming a unit. The number in the sign is presentation only.
Width, depth and nominal height come from the model table. The height is for
ground collision, excluding rooftop equipment. Leave at least 6.4 m of open
frontage centred on the door, retain route and parking access and avoid
existing barriers, event approaches and water. Run `valley_premises_test.gd`,
`valley_world_test.gd` and `roadside_test.gd` after placement changes.

Run Blender from the repository root with
`blender --background --factory-startup --python-exit-code 1 --python tools/godot-assets/blackstone/precincts.py`
to rebuild the static district kit, then reimport in Godot. Rebuild only for
shape or model changes. Block meshes carry silhouettes and shadows. Trim
meshes share their pivots and weathering seeds and have a shorter visibility
range. No site is generated at random in the game. Previous works.glb
units receive the matching external kit at their original transforms.

The `fascia` list names the new district structures with a flush entrance
panel. Its centre sits 1.449 m forward of the wall at 3.57 m above the
foundation. Preserve their functional paint across both draw distances.
The separate `equipment` list uses `features` dimensions for solid plinths.
It has no door markers or actions. Keep the centre of each plinth and the
approach in sync with the collision grid. Finish slot 29 is reserved for
the rotating windsock assembly, driven by the existing valley wind.

Activity code can look up `field.yards.premises.by_id[id]` or call
`field.yards.premises.nearest(world_position, radius_metres)` on demand.
An address has a world-space door, outward normal and vehicle approach.
Existing yards are keyed by their original model and rounded X/Z. Preserve
these keys if a legacy unit moves. The active fuel, wash and service triggers
remain owned by `roadside.gd`. An address alone does not grant an interaction.

The monitor and loading bays, parapets, and timber window assemblies adapt
the industrial, retail and alpine building techniques in
[Cinematic City Blender](https://github.com/Prithvi-Web/cinematic-city-blender).
The MIT notice is retained in [CINEMATIC_CITY_LICENSE.txt](../CINEMATIC_CITY_LICENSE.txt).
