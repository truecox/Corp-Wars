-- CORP WARS · ядро правил матча. Чистый Lua, без платформы.
-- Используется сервером (через CW_RULES) и тестами (через return).
-- Все функции принимают config как параметр — никаких глобалов внутри.

local Rules = {}

-- ------------------------------------------------------------------
-- Баланс живых людей (Ф1.2.2)
-- Правило: после входа разница между макс и мин живых ≤ maxHumanDiff.
-- Пример: 3/1/1 → заход в команду с 3 → 4/1/1 → разница 3 → нельзя.
--         3/1/1 → заход в команду с 1 → 3/2/1 → разница 2 → можно.
-- ------------------------------------------------------------------
function Rules.canJoinTeam(factionId, counts, config)
  -- Симулируем вход
  local simulated = {}
  for k, v in pairs(counts) do simulated[k] = v end
  simulated[factionId] = (simulated[factionId] or 0) + 1

  -- Считаем разницу
  local maxHumans, minHumans = -math.huge, math.huge
  for _, f in ipairs(config.factions) do
    local h = simulated[f.id] or 0
    if h > maxHumans then maxHumans = h end
    if h < minHumans then minHumans = h end
  end

  return (maxHumans - minHumans) <= config.match.maxHumanDiff
end

-- ------------------------------------------------------------------
-- Боты на команду (Ф1.2.3)
-- Формула: ботов = max(0, perTeam − живых).
-- 0 живых → 20 ботов; 20 живых → 0 ботов; 25 живых → 0 ботов.
-- ------------------------------------------------------------------
function Rules.botsTarget(humansInTeam, config)
  local target = config.bots.perTeam - humansInTeam
  if target < 0 then target = 0 end
  if target > config.bots.perTeam then target = config.bots.perTeam end
  return target
end

-- ------------------------------------------------------------------
-- Очки за тик (Ф1.1.3)
-- Лидер по взвешенному присутствию получает очко; равенство лидеров — спор,
-- никто не получает (при contestedNoScore).
-- Пуль пустой зоны возвращает nil независимо от contestedNoScore.
-- Возвращает factionId или nil.
-- ------------------------------------------------------------------
function Rules.tickScore(countsByFaction, config)
  local leader = nil
  local leaderCount = 0
  local contested = false

  for _, f in ipairs(config.factions) do
    local count = countsByFaction[f.id] or 0
    if count > 0 then
      if leader == nil then
        leader = f.id
        leaderCount = count
      elseif count == leaderCount then
        contested = true
      elseif count > leaderCount then
        leader = f.id
        leaderCount = count
        contested = false
      end
    end
  end

  -- Пустая зона: спора нет, но и начислять некому.
  if not leader then return nil end

  if contested and config.match.contestedNoScore then
    return nil
  end

  return leader
end

-- ------------------------------------------------------------------
-- Исход матча (Ф1.1.4)
-- Досрочная победа: score ≥ scoreTarget.
-- Лимит времени: победа по лидерству или ничья.
-- Возвращает { winner = factionId|nil, reason = "score"|"time"|"time_tie"|"continue" }.
-- ------------------------------------------------------------------
function Rules.resolveMatch(scores, config, elapsed)
  -- Досрочная победа
  for _, f in ipairs(config.factions) do
    if (scores[f.id] or 0) >= config.match.scoreTarget then
      return { winner = f.id, reason = "score" }
    end
  end

  -- Лимит времени
  if elapsed >= config.match.timeLimit then
    local leader = nil
    local leaderScore = -1
    local tie = false

    for _, f in ipairs(config.factions) do
      local s = scores[f.id] or 0
      if s > leaderScore then
        leader = f.id
        leaderScore = s
        tie = false
      elseif s == leaderScore then
        tie = true
      end
    end

    if tie then
      return { winner = nil, reason = "time_tie" }
    else
      return { winner = leader, reason = "time" }
    end
  end

  return { winner = nil, reason = "continue" }
end

-- ------------------------------------------------------------------
-- Производные значения
-- ------------------------------------------------------------------
function Rules.matchDuration(config)
  return config.match.tickSeconds * config.match.maxTicks
end

-- ------------------------------------------------------------------
-- Состав матча: люди и боты (Ф1.2.2, Ф1.2.3)
-- comp = { humans = { arasaka = N, ... }, bots = { arasaka = N, ... } }
-- ------------------------------------------------------------------

-- Новое состояние состава: людей нет, боты по целевому числу на каждую сторону.
function Rules.newComposition(config)
    local comp = { humans = {}, bots = {} }
    for _, f in ipairs(config.factions) do
        comp.humans[f.id] = 0
        comp.bots[f.id] = Rules.botsTarget(0, config)
    end
    return comp
end

-- Живой игрок заходит в команду.
-- Проверяет баланс живых; при входе вытесняет одного бота (Ф1.2.3).
-- Возвращает: успех, причина отказа (или nil), список действий для сервера.
-- Действия сервер исполнит, когда подключим реальных ботов.
function Rules.playerJoin(factionId, comp, config)
    if not Rules.canJoinTeam(factionId, comp.humans, config) then
        return false, "balance", {}
    end
    local actions = {}
    comp.humans[factionId] = comp.humans[factionId] + 1
    -- Вытесняем ботов до целевого числа (обычно одного).
    local target = Rules.botsTarget(comp.humans[factionId], config)
    while comp.bots[factionId] > target do
        comp.bots[factionId] = comp.bots[factionId] - 1
        actions[#actions + 1] = { type = "despawnBot", faction = factionId }
    end
    return true, nil, actions
end

-- Живой игрок выходит из команды: его замещает бот (Ф1.2.3).
-- Возвращает список действий для сервера. Неизвестная сторона — пустой список.
function Rules.playerLeave(factionId, comp, config)
    local actions = {}
    if not comp.humans[factionId] then return actions end
    if comp.humans[factionId] > 0 then
        comp.humans[factionId] = comp.humans[factionId] - 1
    end
    local target = Rules.botsTarget(comp.humans[factionId], config)
    while comp.bots[factionId] < target do
        comp.bots[factionId] = comp.bots[factionId] + 1
        actions[#actions + 1] = { type = "spawnBot", faction = factionId }
    end
    return actions
end

-- Общие числа для метрик матча (Ф1.6.3: число игроков, доля ботов).
function Rules.compositionTotals(comp)
    local humans, bots = 0, 0
    for _, h in pairs(comp.humans) do humans = humans + h end
    for _, b in pairs(comp.bots) do bots = bots + b end
    return humans, bots
end

-- Глобал для ресурса (shared_script) и возврат для тестов (dofile)
CW_RULES = Rules
return Rules