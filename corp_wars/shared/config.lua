-- CORP WARS · все числа геймплея в одном месте.
--
-- ВАЖНО: это shared_script (точка входа), а НЕ модуль.
-- На выделенном сервере require не существует (open2077.net/docs/lua-modules),
-- поэтому конфиг кладётся в ГЛОБАЛ CW_CONFIG. Возвращать таблицу здесь
-- бессмысленно: у entry point результат выбрасывается.
-- Порядок исполнения = порядок в open77.lua, этот файл идёт первым.
--
-- Правило проекта: числа — ЗДЕСЬ, поведение — в коде.

CW_CONFIG = {

  -- Три стороны теневой корпоративной войны.
  -- ПАРИТЕТ: статы айтемов у всех команд одинаковые; различия — только
  -- названия, цвета и ливреи (см. progression.itemParity).
  factions = {
    { id = "arasaka",  name = "Arasaka",  color = "#D2232A", livery = "shadow",
      doctrine = "За Императора!" },
    { id = "militech", name = "Militech", color = "#E8862B", livery = "tactical",
      doctrine = "НСША Вперёд!" },
    { id = "kangtao",  name = "Kang Tao", color = "#20B2C8", livery = "smart",
      doctrine = "Нихао!" },
  },

  -- «Живой фронт»: 3 команды, до 100 участников, до 300 очков,
  -- тик 30 с → потолок 300 тиков = 2,5 часа.
  match = {
    format           = "war",
    teams            = 3,      -- ВСЕ ТРИ стороны в матче (решение 2026-11-12)

    -- Время (Приложение A)
    tickSeconds      = 30,
    maxTicks         = 300,    -- жёсткий лимит тиков; timeLimit — производное ниже

    -- Счёт (Приложение A)
    scoreTarget      = 300,    -- досрочная победа
    pointsPerTick    = 1,      -- держателю хот-зоны за тик
    contestedNoScore = true,   -- спорная зона очков не даёт

    -- Состав (Приложение A + решение 2026-11-12)
    matchSlots       = 102,    -- общий потолок людей в матче
    serverSlots      = 200,    -- сервер: матч + бары + город (проектное)
    teamCap          = 34,     -- потолок на команду (34+34+34); общий лимит выше
    maxHumanDiff     = 2,      -- макс. разница ЖИВЫХ людей между командами

    -- Смерть и возрождение (Приложение A)
    respawnSeconds   = 15,
    buySeconds       = 20,     -- фаза закупки кита при каждом возрождении
    spawnProtection  = 5.0,    -- снимается выстрелом

    lateJoin         = true,   -- поздний вход: слот бота уступается игроку
  },

  -- Боты держат фронт при любом онлайне.
  -- Формула: botsTarget(team) = clamp(perTeam - humans(team), 0, perTeam)
  bots = {
    fillWithBots     = true,
    perTeam          = 20,     -- при нулевом онлайне: 60 ботов на фронт
    replaceByPlayers = true,   -- живой человек вытесняет одного бота
    reclaimOnLeave   = true,   -- ушедшего человека замещает бот
    botDifficulty    = "standard",  -- relaxed | standard | veteran
    vehiclesForBots  = false,  -- боты в технике — поздняя цель
    -- Ростер Kabuki Arena перекрашивается в опергруппы корпораций:
    -- свои имена, цвета, метки; AI остаётся платформенным.
  },

  -- Бары: точки входа на сервер.
  bars = {
    { id = "afterlife",  name = "Посмертие",  district = "Watson" },
    { id = "lizzies",    name = "Лиззис",     district = "Kabuki" },
    { id = "darkmatter", name = "Даркматтер", district = "Corpo Plaza" },
  },

  -- RP-мост «бар → полигон в пустоши» (~3–6 минут).
  travel = {
    window         = 600,   -- окно на дорогу, сек
    rescueTeleport = true,  -- страховка, если игрок застрял
  },

  -- Геометрия арены. По Приложению A радиусы — параметры АРЕНЫ (Ф4),
  -- не матча, поэтому живут здесь.
  zone = {
    arenaId          = "badlands_poly",
    zoneRadius       = 600.0,  -- проектное 450–800; Ф4.2.1 предлагает 150–250 — сверить прототипом
    hotZoneRadius    = 120.0,  -- очаг внутри зоны (проектное 90–150)
    hotZoneWeight    = 2,      -- игрок в очаге считается за двоих
    zoneShiftSeconds = 900,    -- ротация зоны (проектное 600–1200)
    rotationPoints   = 3,
    structureModules = true,   -- вариативные модули раскладки (NCWE)
  },

  -- Экономика «эдди за жизни»: ~8 000 эдди за час активного участия.
  economy = {
    startingCash   = 10000,
    zoneEntry      = 250,
    zonePresence   = 160,     -- за тик присутствия (в очаге x2)
    reviveReward   = 300,
    transportBonus = 200,
    suppressBonus  = 150,
    placement      = { 1000, 700, 400 },  -- три места = три стороны
    kitRefund      = 0.9,     -- ВНИМАНИЕ: Приложение A говорит о возврате ДЕНЕГ
                              -- при смерти, а не стоимости кита. Уточнить в Ф2.4.1.
    bribeStep      = 50,
  },

  vehicles = {
    carRent = 800,
    apcRent = 1800,  -- Ф4+
    avRent  = 2500,  -- поздние фазы / сезон 1
  },

  -- Прогрессия: легендарность (общий XP) + 6 классов.
  progression = {
    legendary = { baseXp = 1000, growth = 1.25 },
    classes = {
      solo      = "Соло",       -- штурм зоны, тяжёлое оружие
      medic     = "Трама",      -- аптечки, реанимации, выкупы
      netrunner = "Нетраннер",  -- взлом вышек и оптики, скан
      tech      = "Техник",     -- турели, ремонт
      nomad     = "Кочевник",   -- доставка бойцов
      pilot     = "Пилот AV",   -- вертикальные доставки, разведка
    },
    itemParity  = true,
    corpLoyalty = "backlog",    -- пер-корп прогрессия (косметика) — сезон 1
  },

  -- ELO: ботов в ладдер не пишем.
  elo = { initial = 1000, k = 32 },
}

-- Производные значения: не тюнятся отдельно, чтобы не разъезжались.
CW_CONFIG.match.timeLimit = CW_CONFIG.match.tickSeconds * CW_CONFIG.match.maxTicks