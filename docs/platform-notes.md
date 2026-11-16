# CORP WARS · заметки по платформе OPEN//77

Живой документ (Ф0.2.7). Возможности, ограничения и грабли.
Последняя сверка: 2026-11-12.

## Lua-рантайм
- `require` есть ТОЛЬКО на клиенте. На сервере его нет (docs/lua-modules).
  Общие данные — через `shared_script` + глобалы: `CW_CONFIG`, `CW_RULES`.
- Порядок исполнения = порядок `*_script` в манифесте. `shared_script` первым.
- `local` не виден между файлами; глобалы ресурса (`CW`) — видны. Поэтому `CW.pid`.
- Язык — Lua 5.4. Линтер `luacheck` со `std = "lua54"`. НЕ 5.5
  (там for-переменные read-only и глобалы объявляются иначе → ложные срабатывания).

## Манифест и старт
- Манифест только с `web_ui_page` + `web_files` отклоняется:
  "Resource contains no scripts or files". Нужен скрипт или `files`.
- `web_ui_page` обязан быть и в `web_files`.
- Правка манифеста → рестарт ресурса (хот-рилоуд не подхватывает).
- `dependency "res >=1.0.0"`: ресурс должен быть в `resources.load`,
  иначе "Resource ... was not found".

## SQLite
- Разрешение `sqlite.access`. `database.enabled` в server.jsonc НЕ нужен
  (это MySQL-мост). Файл в `<resource>/data/` → в `.gitignore`.
- API (проверено): `SQLite.open.await("corpwars.db")` → handle;
  `db.execute/insert/query/scalar/transaction.await(...)`. Внутри `CreateThread`.
- Миграции через `PRAGMA user_version`. Время: `Open77.time.unix()`.

## Команды и ACL
- `RegisterCommand(name, handler, restricted)`. `false` = всем, `true` = нужно
  право `command.<name>`. `source` = playerId (0 = консоль).
- Админ-права: `acl.jsonc`, `Open77.acl.isAllowed(source, "command.<name>")`.

## Уведомления и UI
- `Open77.notifications.send(playerId, def)` — серверный тост. Нужен
  `open77_notifications` в load + dependency. Тест: `/notification.test success`.
- `open77_uikit` — textUI/alert/progress. Серверные твины через
  `Open77.exports.call('open77_uikit', 'textUI', playerId, def)` в `CreateThread`.
  Тест: `/uikit.demo text`.
- `Open77.hud.notify(text)` — нативный тост без зависимостей (клиент).

## Бюджет WebUI
- Страница = отдельный Chromium. Пул 32 на сервер, ~32 МиБ при 1080p.
- Платформа (чат, голос, меню, карта) ест ~10 слотов до нас. Мелкие элементы
  HUD — на одну страницу, не плодить.

## Сеть и запуск сервера
- Сервер при старте идёт по HTTPS к мастеру (регистрация, тикеты).
- ГРАБЛЯ: провайдер с DPI рвёт TLS → `SocketException 10054`, краш в
  `MasterClientIdentityVerifier`. Лечение: `zapret`, стратегия **FAKE TLS AUTO**.
  Держать включённым, пока сервер работает.
- Лицензия: `op77_live_...` из keymaster → `$env:OP77_LICENSE_KEY`.

## Хот-рилоуд (границы)
- Правки `.lua` — на лету (~500 мс). Манифест и `server.jsonc` — рестарт.
- Глобалы при хот-рилоуде не сбрасываются; состояние `CW` восстанавливать лениво.

## Полезные команды
- `/cw.where` — наша диагностика. `/notification.test success` — канал уведомлений.
- `/uikit.demo text` — канал uikit. `acl.list` / `acl.reload` — консоль сервера.