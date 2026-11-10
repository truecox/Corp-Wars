# CORP WARS · стартовый пакет (Фаза 0 → Фаза 1)

Скелет гейммод-ресурса для **OPEN//77** по плану работ
`CORP_WARS_план_работ_сервера.pdf` **v2.0** (гл. 5, 7–8, Приложение B).
Он не заменяет документацию платформы — он экономит первые вечеры.

## Что внутри

```
corp_wars/                  гейммод-ресурс
  open77.lua                манифест (формат документации OPEN//77)
  shared/config.lua         ВСЕ числа геймплея: 3 корпорации (паритет),
                            живой фронт (300 очков / тик 30 с / 2,5 ч),
                            бары, дорога, легендарность + классы, боты 20
  server/main.lua           ростер, стейт-машина BAR→INVITE→TRAVEL→ROUND (TODO Фазы 1)
  server/match.lua          цикл фронта: зоны, счёт, late join (TODO Фаз 1–4)
  client/main.lua           презентация (TODO Фаз 1–2)
  web/index.html            заготовка HUD: счёт трёх корпораций, таймер
corp_wars_hud/              WebUI-ресурс экранов (магазин китов и т.п., Фаза 3+)
DECISIONS.md                дневник решений (14 записей: рамка + живой фронт)
```

⚠️ Платформа в альфе: **имена API-функций сверять** с актуальной справкой
(<https://open2077.net/docs/resource-runtime.md>). Референс живого кода —
`open77_deathmatch`, поставляется вместе с сервером.

## Установка (когда есть сервер и альфа-доступ)

1. Скопировать `corp_wars/` и `corp_wars_hud/` в папку ресурсов сервера
   (рядом с `open77_*` из комплекта).
2. Включить оба ресурса в набор сервера (server.jsonc), рядом с
   `open77_death`, `open77_zones`, `open77_groundcircle`, `open77_voice` —
   полный список в главе 7 плана.
3. `git init`, первый коммит — это и есть репозиторий `resources-corp-wars`.
4. Правишь `shared/config.lua` → сохраняешь → hot-reload подхватывает:
   это главный цикл разработки на весь проект.

## Чек-лист Фазы 0 (месяц 1, ~50 часов)

- [ ] Заявка на альфа-доступ: аккаунт на open2077.net, команда `/alpha apply`
      в официальном Discord платформы (текст заявки — ниже).
- [ ] Лаунчер + игра **билд 2.5 + Phantom Liberty** (Windows 10/11), проверка
      своего билда; пару вечеров поиграть на чужих серверах — «как выглядит
      хорошо».
- [ ] Скачать серверный пакет, пройти first-run: аккаунт, лицензионный ключ
      в keymaster, server.jsonc, запуск — сервер виден в лаунчере.
- [ ] Собрать hello-world ресурс по туториалу платформы; освоить hot-reload.
- [ ] Прочитать доки: *How the platform works*, *Server resources*,
      *The Lua resource runtime*, *Writing a gamemode*, *Deathmatch*;
      держать `llms.txt` под рукой.
- [ ] Положить этот скелет в репозиторий, развернуть DECISIONS.md.

**Definition of Done:** сервер виден в лаунчере и принимает второго игрока;
hello-ресурс реагирует на команду; hot-reload освоен; структура манифеста понятна.

## Текст заявки на альфа-доступ (Discord, канал платформы)

На английском (рекомендую продублировать русский вариант ниже):

> Hi! I'd like to request alpha access to run a dedicated server. I'm building
> a session-based PvP gamemode — a "shadow corporate war" in Night City with
> three factions (Arasaka / Militech / Kang Tao), a persistent control-zone
> front for up to 100 players (late join, backfilled by 20 bots per team),
> an economy ported from another tactical shooter's rules, and a light RP
> layer on top. Solo dev, ~10–15 hrs/week, planning a 12-month roadmap to
> open alpha. Happy to share devlogs and feedback on the API along the way. Thanks!

По-русски (если канал допускает):

> Привет! Запрашиваю альфа-доступ для своего выделенного сервера. Делаю
> сессионный PvP-гейммод «теневая корпоративная война»: три стороны
> (Arasaka / Militech / Kang Tao), живой фронт за зону контроля до 100
> участников с поздним входом (состав добирают 20 ботов на команду),
> экономика из тактического шутера-донора и лёгкий RP-слой сверху.
> Разрабатываю один, 10–15 часов в неделю, горизонт — 12 месяцев до
> открытой альфы. Готов делиться девлогом и фидбеком по API. Спасибо!

## Что делать в Фазе 1 (скелет уже здесь)

1. Сгенерировать штатный шаблон (`scripts/new-resource.ps1`, категория
   `gamemodes` по умолчанию) и **сверить** со скелетом: структуру файла,
   способ подключения `shared/config.lua` (у генератора может отличаться).
2. Изучить исходники `open77_deathmatch` — референс ростера, очереди,
   инстансов и ELO.
3. Реализовать по TODO-комментариям в `server/main.lua`:
   события входа/выхода игроков, спавн в одном из баров (Config.bars),
   ленивое восстановление ростера после hot-reload, команду `cw.where`.
4. Дальше — по TODO в `server/match.lua`: заявка в баре → окно дороги
   (Config.travel) → спавн на респ полигона → FFA-прототип с лестницей
   ботов 12 → 30 → 60 (DoD Фазы 1). Техспайк: стрельба с пассажирского
   места машины — риск Фазы 4 снимается рано.

## Ссылки

- Платформа: <https://open2077.net/> · доки: <https://open2077.net/docs>
- План работ: `CORP_WARS_план_работ_сервера.pdf` (гл. 7–8, Приложения B–D)
- Лор-справка: Четвёртая корпоративная война —
  <https://cyberpunk.fandom.com/wiki/Fourth_Corporate_War>
