-- CORP WARS · контроллер матча (стейт-машина + тики).
-- МИНИМАЛЬНЫЙ проверяемый срез Ф1 в режиме СИМУЛЯЦИИ: без реальных игроков,
-- ботов и зоны. Правила — из shared/rules.lua (CW_RULES), покрыты тестами.

local Config = assert(CW_CONFIG, "CW_CONFIG не загружен")
local Rules  = assert(CW_RULES, "CW_RULES не загружен: добавь shared/rules.lua в манифест")

local Match = {}
CW.match = Match

Match.current = nil   -- текущий матч или nil (состояние IDLE)

-- ------------------------------------------------------------------ helpers

local function scoreToString(m)
    local parts = {}
    for faction, score in pairs(m.score) do
        parts[#parts + 1] = ("%s=%d"):format(faction, score)
    end
    table.sort(parts)
    return table.concat(parts, " ")
end

-- Конфиг с переопределениями текущего матча (для ускоренного теста).
-- Возвращает копию, чтобы не менять глобальный CW_CONFIG.
local function effectiveConfig()
    local m = Match.current
    if not m then return Config end
    local eff = { factions = Config.factions, bots = Config.bots }
    eff.match = {}
    for k, v in pairs(Config.match) do eff.match[k] = v end
    for k, v in pairs(m.params or {}) do eff.match[k] = v end
    eff.match.timeLimit = eff.match.tickSeconds * eff.match.maxTicks
    return eff
end

-- Собираем ростер: faction/alive из CW.players, позиция — с сервера.
-- Open77.players.position проверен по примеру в ui-kit.md.
local function buildRoster()
    local roster = {}
    for pid, p in pairs(CW.players) do
        if p.faction then
            local at = Open77.players.position(pid)
            if at then
                roster[#roster + 1] = { id = pid, faction = p.faction,
                                        pos = at, alive = p.alive }
            end
        end
    end
    return roster
end

-- ------------------------------------------------------------------ lifecycle

function Match.create(params)
    if Match.current then return nil, "match_already_running" end
    params = params or {}

    local tickSeconds = params.tickSeconds or Config.match.tickSeconds
    local scoreTarget = params.scoreTarget or Config.match.scoreTarget
    local maxTicks    = params.maxTicks or Config.match.maxTicks
    local simLeader   = params.simLeader or Config.factions[1].id

    if not (CW.db and CW.db.handle) then
        print("[cw.match] ВНИМАНИЕ: БД не готова, матч создаётся без записи")
    end

    -- Матч создан (Ф2.5.1).
    local matchId
    if CW.db and CW.db.handle then
        matchId = CW.db.handle.insert.await(
            "INSERT INTO matches (arena, started_at, ticks) VALUES (?, ?, 0)",
            { params.arena or "test_sim", math.floor(Open77.time.unix()) })
    end

    Match.current = {
        id        = matchId,
        state     = "ACTIVE",   -- TODO Ф1.1.1: добавить COUNTDOWN перед стартом
        ticks     = 0,
        elapsed   = 0,
        score     = {},
        simLeader = simLeader,
        params    = { tickSeconds = tickSeconds, scoreTarget = scoreTarget, maxTicks = maxTicks },
        startedAt = math.floor(Open77.time.unix()),
    }
    for _, entry in ipairs(inside) do
        local p = entry.player
        local w = CW.players[p.id].wallet
        local afk = CW_ECONOMY.afkState(w, cfg, now)
        local opts = CW_ZONE.presence(m.zone, p, now, cfg, afk.blocked)
        opts.tick = m.ticks
        CW_ECONOMY.tickPresence(w, cfg, opts)
    end

    print(("[cw.match] создан id=%s tick=%ds target=%d maxTicks=%d simLeader=%s")
        :format(tostring(matchId), tickSeconds, scoreTarget, maxTicks, simLeader))
    return Match.current
end

function Match.finish(result)
    local m = Match.current
    if not m or m.state ~= "ACTIVE" then return end
    m.state = "ENDED"

    print(("[cw.match] завершён id=%s winner=%s reason=%s ticks=%d score={%s}")
        :format(tostring(m.id), tostring(result.winner), result.reason, m.ticks, scoreToString(m)))

    -- Исход в БД (Ф1.6.3, Ф2.5.1).
    if CW.db and CW.db.handle and m.id then
        CW.db.handle.update.await(
            "UPDATE matches SET ended_at=?, winner=?, reason=?, ticks=? WHERE id=?",
            { math.floor(Open77.time.unix()), result.winner, result.reason, m.ticks, m.id })
        for faction, score in pairs(m.score) do
            CW.db.handle.insert.await(
                "INSERT INTO match_scores (match_id, faction, score) VALUES (?, ?, ?)",
                { m.id, faction, score })
        end
    end

    -- TODO (Фаза 2/3): выплаты, XP, ELO, уведомления игроков.
    Match.reset()
end

function Match.reset()
    Match.current = nil
end

-- Один тик активного матча.
local function doTick()
    local m = Match.current
    if not m or m.state ~= "ACTIVE" then return end
    local cfg = effectiveConfig()

    m.ticks   = m.ticks + 1
    m.elapsed = m.elapsed + cfg.match.tickSeconds

        local weighted = CW_ZONE.counts(m.zone, buildRoster(), cfg)
        local leader = Rules.tickScore(weighted, cfg)
        if leader then
            m.score[leader] = m.score[leader] + 1
            m.lastHoldTick[leader] = m.ticks
        end

    print(("[cw.match] тик=%d/%d elapsed=%ds leader=%s score={%s}")
        :format(m.ticks, cfg.match.maxTicks, m.elapsed, tostring(leader), scoreToString(m)))

    -- Исход: досрочная победа или лимит времени.
    local result = Rules.resolveMatch(m.score, cfg, m.elapsed)
    if result.reason ~= "continue" then
        Match.finish(result)
    end
end

-- ------------------------------------------------------------------ tick loop
-- Один постоянный поток: полный тик, когда матч активен; иначе проверка раз в секунду.
CreateThread(function()
    while true do
        local m = Match.current
        if m and m.state == "ACTIVE" then
            local cfg = effectiveConfig()
            Wait(cfg.match.tickSeconds * 1000)
            doTick()
        else
            Wait(1000)
        end
    end
end)

-- ------------------------------------------------------------------ commands
-- Админ-команды (Ф1.6.1). Пока без ACL — добавим, когда подключим игроков.
RegisterCommand("cw.match", function(source, args)
    CreateThread(function()
        local sub = args[1]
        if sub == "start" then
            local tickSeconds = tonumber(args[2]) or 2
            local scoreTarget = tonumber(args[3]) or 10
            local simLeader   = args[4] or nil
            local m, err = Match.create({
                tickSeconds = tickSeconds,
                scoreTarget = scoreTarget,
                simLeader   = simLeader,
                arena       = "test_sim",
            })
            if not m then
                print(("[cw.match] не создан: %s"):format(tostring(err)))
            end
        elseif sub == "status" then
            local m = Match.current
            if not m then
                print("[cw.match] матча нет (IDLE)")
            else
                print(("[cw.match] state=%s ticks=%d elapsed=%ds score={%s}")
                    :format(m.state, m.ticks, m.elapsed, scoreToString(m)))
            end
        elseif sub == "stop" then
            if Match.current then
                Match.finish({ winner = nil, reason = "abandoned" })
                print("[cw.match] матч остановлен вручную")
            else
                print("[cw.match] матча нет")
            end
        else
            print("[cw.match] использование: cw.match start [tick] [target] [leader] | status | stop")
        end
    end)
end, false)   -- TODO Ф1.6.1: сделать restricted + ACL (command.cw.match)

print("[corp_wars] контроллер матча готов: cw.match start [tick] [target] [leader]")