# APEX Universe

Один репозиторий для двух самостоятельных игр одной вселенной. Исходники игр остаются в отдельных папках; логотипы и общие материалы собраны в `shared/`.

## Проекты

- `games/apex-grand-prix` — гоночная игра APEX Grand Prix.
- `games/apex-motorsport-manager` — менеджер гоночной команды APEX Motorsport Manager.
- `shared/brand` — общие логотипы APEX Universe и игр.

## Быстрый запуск

### APEX Grand Prix

В Windows запустите `games/apex-grand-prix/start.bat`. Нужен Python 3. Сервер игры сам откроет страницу в браузере.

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

Один раз на каждом компьютере запустите `Setup-Git.bat` из корня клонированного репозитория. Нужны доступ к этому репозиторию, Git и Node.js 20+.

Перед редактированием получите общую версию:

```powershell
git sync
```

После работы зафиксируйте завершённое изменение:

```powershell
git add games shared
git commit -m "Кратко описать изменение"
```

Git автоматически запустит тесты и отправит коммит. Другой разработчик получит его через `git sync` или перед запуском игры Windows-ярлыком. Сохранение файла без коммита остаётся локальным. Если интернет недоступен или есть незавершённая работа, игра запускается с текущими файлами.

Подключение второго компьютера, работа с конфликтами и отдельными ветками — в [CONTRIBUTING.md](CONTRIBUTING.md).
