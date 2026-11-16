-- CORP WARS · слой данных. Схема по Приложению B (адаптация под 3 стороны + ботов).
-- Проверено по https://open2077.net/docs/sqlite
assert(CW, "CW не инициализирован: db.lua должен идти после main.lua")

local DB = {}
CW.db = DB

local MIGRATIONS = {
  [1] = [[
    -- Игроки
    CREATE TABLE IF NOT EXISTS players (
      id           INTEGER PRIMARY KEY,
      user_id      TEXT UNIQUE,              -- прочный ID платформы (не имя!)
      name         TEXT,
      created_at   INTEGER NOT NULL,
      money        INTEGER NOT NULL DEFAULT 10000,
      legendary_xp INTEGER NOT NULL DEFAULT 0
    );
    CREATE INDEX IF NOT EXISTS idx_players_user ON players(user_id);

    -- Классы игроков (6 из WarDogs)
    CREATE TABLE IF NOT EXISTS player_classes (
      player_id INTEGER NOT NULL REFERENCES players(id),
      class_id  TEXT NOT NULL,               -- solo|medic|netrunner|tech|nomad|pilot
      level     INTEGER NOT NULL DEFAULT 1,
      xp        INTEGER NOT NULL DEFAULT 0,
      PRIMARY KEY (player_id, class_id)
    );

    -- Разблокировки предметов
    CREATE TABLE IF NOT EXISTS unlocks (
      player_id  INTEGER NOT NULL REFERENCES players(id),
      item_id    TEXT NOT NULL,
      source     TEXT NOT NULL CHECK(source IN ('legendary','class','store')),
      created_at INTEGER NOT NULL,
      PRIMARY KEY (player_id, item_id)
    );

    -- Матчи
    CREATE TABLE IF NOT EXISTS matches (
      id         INTEGER PRIMARY KEY,
      arena      TEXT,
      started_at INTEGER,
      ended_at   INTEGER,
      winner     TEXT,                        -- faction_id или NULL (ничья)
      reason     TEXT,                        -- score|time|time_tie|abandoned
      ticks      INTEGER NOT NULL DEFAULT 0
    );

    -- Очки по сторонам (вместо score_a/score_b — работает и на 2, и на 3 стороны)
    CREATE TABLE IF NOT EXISTS match_scores (
      match_id INTEGER NOT NULL REFERENCES matches(id),
      faction  TEXT NOT NULL,                 -- arasaka|militech|kangtao
      score    INTEGER NOT NULL DEFAULT 0,
      PRIMARY KEY (match_id, faction)
    );

    -- Участники матча: и люди, и боты
    CREATE TABLE IF NOT EXISTS match_participants (
      id            INTEGER PRIMARY KEY,
      match_id      INTEGER NOT NULL REFERENCES matches(id),
      player_id     INTEGER REFERENCES players(id),   -- NULL для ботов
      faction       TEXT NOT NULL,
      class_id      TEXT,
      is_bot        INTEGER NOT NULL DEFAULT 0,       -- отступление от Прил. B
      kills         INTEGER NOT NULL DEFAULT 0,
      deaths        INTEGER NOT NULL DEFAULT 0,
      score_contrib INTEGER NOT NULL DEFAULT 0,
      xp_earned     INTEGER NOT NULL DEFAULT 0,
      money_delta   INTEGER NOT NULL DEFAULT 0
    );
    CREATE INDEX IF NOT EXISTS idx_participants_match ON match_participants(match_id);
    CREATE UNIQUE INDEX IF NOT EXISTS idx_participants_player
      ON match_participants(match_id, player_id) WHERE player_id IS NOT NULL;

    -- Журнал экономики
    CREATE TABLE IF NOT EXISTS ledger (
      id         INTEGER PRIMARY KEY,
      player_id  INTEGER REFERENCES players(id),
      delta      INTEGER NOT NULL,
      reason     TEXT NOT NULL,
      match_id   INTEGER REFERENCES matches(id),
      created_at INTEGER NOT NULL
    );
    CREATE INDEX IF NOT EXISTS idx_ledger_player ON ledger(player_id);
  ]],
}

-- Ленивая инициализация игрока: создаёт запись со стартовым кошельком,
-- если её ещё нет. Возвращает строку players. (Мост к TODO из main.lua.)
function DB.getOrCreatePlayer(userId, name)
  local row = DB.handle.single.await("SELECT * FROM players WHERE user_id = ?", { userId })
  if row then return row end

  local start = (CW_CONFIG and CW_CONFIG.economy and CW_CONFIG.economy.startingCash) or 10000
  local id = DB.handle.insert.await(
    "INSERT INTO players (user_id, name, created_at, money, legendary_xp) VALUES (?, ?, ?, ?, 0)",
    { userId, name, math.floor(Open77.time.unix()), start })
  return DB.handle.single.await("SELECT * FROM players WHERE id = ?", { id })
end

-- Запись в журнал экономики (заготовка под Ф2.4.3).
function DB.ledger(playerId, delta, reason, matchId)
  return DB.handle.insert.await(
    "INSERT INTO ledger (player_id, delta, reason, match_id, created_at) VALUES (?, ?, ?, ?, ?)",
    { playerId, delta, reason, matchId, math.floor(Open77.time.unix()) })
end

-- Диагностика для cw.where.
function DB.stats()
  return {
    players = DB.handle.scalar.await("SELECT COUNT(*) FROM players"),
    matches = DB.handle.scalar.await("SELECT COUNT(*) FROM matches"),
    ledger  = DB.handle.scalar.await("SELECT COUNT(*) FROM ledger"),
  }
end

CreateThread(function()
  local db = SQLite.open.await("corpwars.db")
  DB.handle = db

  local version = db.scalar.await("PRAGMA user_version")
  for target = version + 1, #MIGRATIONS do
    local ok, reason = db.transaction.await({
      MIGRATIONS[target],
      "PRAGMA user_version = " .. target,
    })
    if not ok then
      error(("миграция %d не применена: %s"):format(target, reason))
    end
    print(("[corp_wars] схема БД обновлена до v%d"):format(target))
  end
  print(("[corp_wars] БД готова, схема v%d"):format(db.scalar.await("PRAGMA user_version")))
end)