-- CORP WARS · серверная точка входа: ростер, стейт-машина, диагностика.
--
-- ВАЖНО: платформа в альфе, поверхность API меняется. Имена функций ниже даны
-- по образцам документации (https://open2077.net/docs/resource-runtime.md,
-- https://open2077.net/docs/writing-a-gamemode.md) — сверяй каждую с актуальной
-- Lua API reference перед использованием. Референс живого кода: open77_deathmatch
-- (поставляется вместе с сервером).
--
-- Железные правила (глава 7 плана):
--   * сервер — авторитет: клиент шлёт только «интент», сервер перепроверяет;
--   * игроки двигаются только через kill/respawn/teleport, не прямой записью;
--   * каждый player id проходит tonumber;
--   * ростер восстанавливается лениво после hot-reload.

local Config = assert(CW_CONFIG, "CW_CONFIG не загружен: проверь порядок shared_script в open77.lua")
-- ------------------------------------------------------------------ state
-- Жизненный цикл ИГРОКА — конечный автомат (матч живёт независимо,
-- до 300 очков или 2,5 часа):
--   BAR (спавн в баре) -> INVITE (заявка + выбор корпы)
--   -> TRAVEL (дорога на респ, окно ~10 мин) -> ROUND (бой, late join)
--   -> EXIT (выход в бар: слот занимает бот)
CW = {
  players   = {},   -- [playerId] = { license, name, bar, faction, class, wallet, ... }
  instances = {},   -- [instanceId] = { state, bucket, players, score, zone, ... }
}

-- ------------------------------------------------------------------ utils
function CW.pid(playerId)
  return tonumber(playerId)
end

function CW.factionById(id)
  for _, f in ipairs(Config.factions) do
    if f.id == id then return f end
  end
  return nil
end

print(("[corp_wars] конфиг ок: сторон=%d, тик=%dс, потолок=%dс, ботов/команду=%d")
  :format(#Config.factions, Config.match.tickSeconds, Config.match.timeLimit, Config.bots.perTeam))
-- ------------------------------------------------------------------ join/leave
-- TODO (Фаза 1): подписаться на события подключения/отключения игроков
-- (имена событий — по документации платформы) и вести CW.players:
--   * идентичность — по durable player id платформы (лицензия), не по имени;
--   * при подключении — спавн в одном из баров (Config.bars, случайный или
--     выбор игрока) и ленивая инициализация кошелька в SQLite (10 000 эдди);
--   * при отключении — корректно вынимать из матча: слот замещается ботом.

-- ------------------------------------------------------------------ diagnostics
-- .where-паттерн: команда диагностики, отвечающая на 90% «странных» вопросов.
-- TODO (Фаза 1): зарегистрировать команду cw.where (RegisterCommand-аналог
-- платформы) и вывести: playerId, бар, фазу, faction, instance, bucket, счёт.
-- Пример ожидаемого вывода:
--   cw.where -> player=7 phase=ROUND faction=arasaka instance=2 bucket=5
--               score={arasaka=190,militech=185,kangtao=170} wallet=19450

-- ---------------------------------------------------------------
-- Ф0.3.3: cw.where — команда → ответ → запись в БД → строка в HUD
-- ---------------------------------------------------------------

RegisterCommand("cw.where", function(source, args, rawCommand)
    local playerId = source
    if playerId == 0 then
        print("[cw.where] команда работает только от игрока")
        return
    end
    CreateThread(function()
        if not CW.db or not CW.db.handle then
            print("[cw.where] БД ещё не готова")
            return
        end

        -- Прочный идентификатор платформы (для персистентности).
        local userId
        local ok, ident = pcall(function() return Open77.players.identity(playerId) end)
        if ok and ident and ident.userId then
            userId = ident.userId
        else
            userId = ("session_%d"):format(playerId)   -- заглушка до Ф1
            print(("[cw.where] identity недоступен, использую %s"):format(userId))
        end

        local player = CW.db.getOrCreatePlayer(userId, ("player_%d"):format(playerId))
        if not player then
            print("[cw.where] не удалось получить/создать игрока")
            return
        end

        -- Заглушки состояния матча (наполнятся в Ф1).
        local phase, faction = "BAR", "arasaka"

        print(("[cw.where] player=%d id=%d money=%d legendary_xp=%d faction=%s phase=%s")
            :format(playerId, player.id, player.money, player.legendary_xp, faction, phase))

        -- Диагностическая запись в журнал: доказывает, что ledger живой.
        CW.db.ledger(player.id, 0, "cw.where", nil)

        local s = CW.db.stats()
        print(("[cw.where] БД: игроков=%d матчей=%d записей_журнала=%d")
            :format(s.players, s.matches, s.ledger))

        Open77.notifications.send(playerId, {
            type = "info",
            title = "CORP WARS",
            message = ("Эдди: %d · Легендарность: %d"):format(player.money, player.legendary_xp),
            durationMs = 5000,
            position = "top_right",
        })
    end)
end, false)

print("[corp_wars] команда /cw.where зарегистрирована")