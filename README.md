# APEX Universe

Один репозиторий для двух самостоятельных игр одной вселенной. Исходники игр остаются в отдельных папках; логотипы и общие материалы собраны в `shared/`.

## Проекты

- `games/apex-grand-prix-godot` — нативная APEX Grand Prix для Windows и macOS.
- `games/apex-motorsport-manager` — менеджер гоночной команды APEX Motorsport Manager.
- `shared/brand` — общие логотипы APEX Universe и игр.

## Быстрый запуск

### Общая версия Grand Prix для macOS и Windows

Обе системы получают игру из ветки `main`. Сохранения остаются на компьютере.

**Windows x64.** Скачайте [установщик с ярлыком](https://github.com/kirvin0/Apex-Universe/releases/download/windows-main/APEX-Grand-Prix-Windows-x64-Setup.exe) или [отдельный APEXGrandPrix.exe](https://github.com/kirvin0/Apex-Universe/releases/download/windows-main/APEXGrandPrix.exe). С версии 1.5.19 игра при запуске проверяет `main`, показывает объём загрузки и по кнопке «Обновить» скачивает изменения. Для перехода с 1.5.17 или 1.5.18 без скачивания всей игры закройте её и один раз запустите [APEX-Update.exe](https://github.com/kirvin0/Apex-Universe/releases/download/windows-main/APEX-Update.exe). Для переносной версии положите его рядом с `APEXGrandPrix.exe`. Для игры не нужны Git, Godot и вход в GitHub.

**macOS.** Запускайте игру через ярлык APEX Grand Prix или `Start-APEX-Grand-Prix.command` из локального клона. Для сборки нужны Git, Python 3.9+, Godot 4.7.2 и шаблон экспорта macOS. Git получает изменения из `main`. Меню показывает количество изменённых игровых файлов. Приложение собирается на самом Mac. Из корня репозитория командой `./Start-APEX-Grand-Prix.command --update-only` можно обновиться без запуска.

[Проверка обновлений, установка на Mac и сборка для разработки](games/apex-grand-prix-godot/README.md)

Откройте «Профили пилотов» и создайте пилота. При первом запуске можно перенести в профиль уже начатую гостевую карьеру. На этом ПК игра запоминает последнего пилота. Чтобы продолжить на другом ПК, выберите «Сохранить копию», перенесите файл и нажмите «Восстановить профиль» на втором компьютере.

### APEX Motorsport Manager

В Windows из корня репозитория запустите `Start-APEX-Motorsport-Manager.bat`. Он проверит обновления перед стартом и откроет игру. Для ручного локального запуска из папки проекта выполните:

```powershell
python -m http.server 4174 --bind 127.0.0.1
```

Затем откройте <http://127.0.0.1:4174/>. Этот ручной запуск не проверяет обновления Git.

## Проверки

Нужен Node.js 20 или новее.

```powershell
node --test games/apex-grand-prix/tests/*.test.mjs
node --test games/apex-motorsport-manager/tests/*.test.js
```

Сборка HTML5-архива менеджера:

```powershell
cd games/apex-motorsport-manager
python build.py
```

## Работа с нескольких устройств

Один раз в корне клонированного репозитория запустите `Setup-Git.bat` в Windows или `sh tools/git-setup.sh` на Mac. Для отправки изменений нужны права на запись, авторизация Git на этом компьютере и Node.js 20+.

Перед редактированием получите общую версию:

```powershell
git sync
```

После работы зафиксируйте завершённое изменение:

```powershell
git add games shared
git commit -m "Кратко описать изменение"
```

Git автоматически запустит тесты и попытается отправить коммит. Другой разработчик получит опубликованные изменения через `git sync` или при запуске через лаунчер своей системы. Файлы без коммита остаются локальными. В сборках из канала `windows-main` проверка встроена в сам EXE.

Подключение второго компьютера, работа с конфликтами и отдельными ветками — в [CONTRIBUTING.md](CONTRIBUTING.md).

## Архив Grand Prix

Браузерная версия в `games/apex-grand-prix` переведена в архив. Все новые изменения Grand Prix выходят в общем проекте `games/apex-grand-prix-godot` для macOS и Windows.

В архивной папке сохранены сервер сетевых комнат для нативной игры и [средства переноса прежней карьеры](games/apex-grand-prix-godot/README.md#перенос-карьеры-из-браузера).
