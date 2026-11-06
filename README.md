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

Из папки `games/apex-motorsport-manager` запустите:

```powershell
python -m http.server 4174 --bind 127.0.0.1
```

Затем откройте <http://127.0.0.1:4174/>.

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

После клонирования перед началом работы подтягивайте последние изменения:

```powershell
git pull --ff-only
```

Старайтесь не редактировать одну и ту же игру одновременно на нескольких устройствах. После работы зафиксируйте изменения и отправьте их в GitHub:

```powershell
git add games shared
git commit -m "Кратко описать изменение"
git push
```

Подробные правила — в [CONTRIBUTING.md](CONTRIBUTING.md).
