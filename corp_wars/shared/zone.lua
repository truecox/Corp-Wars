-- CORP WARS · зона и очаг: геометрия, взвешенный контроль, детект замеса.
-- Чистый Lua, без платформы. MVP: нахождение в зоне → присутствие → экономика.
-- Контроль считает Rules.tickScore по ВЗВЕШЕННЫМ counts — здесь только геометрия.

local Zone = {}

function Zone.new(config, center)
    return {
        center    = center,
        radius    = config.zone.zoneRadius,
        hotRadius = config.zone.hotZoneRadius,
        combat    = {},   -- события урона между противниками: { x, y, at }
    }
end

-- Горизонтальная дистанция: высота не влияет на контроль зоны.
local function dist2D(a, b)
    local dx, dy = a.x - b.x, a.y - b.y
    return math.sqrt(dx * dx + dy * dy)
end
Zone.dist2D = dist2D

-- Возвращает: в зоне, в очаге, дистанция до центра.
function Zone.where(zone, pos)
    local d = dist2D(pos, zone.center)
    return d <= zone.radius, d <= zone.hotRadius, d
end

-- Вес бойца для контроля: в очаге ×hotZoneWeight.
function Zone.weight(config, inHotZone)
    if inHotZone then return config.zone.hotZoneWeight or 1 end
    return 1
end

-- players: массив { faction, pos, alive }.
-- Возвращает взвешенные counts, «сырые» counts и список находящихся в зоне.
-- Мёртвые и вне зоны не считаются; неизвестная сторона игнорируется.
function Zone.counts(zone, players, config)
    local weighted, raw, inside = {}, {}, {}
    for _, f in ipairs(config.factions) do
        weighted[f.id], raw[f.id] = 0, 0
    end
    for _, p in ipairs(players) do
        if p.alive and p.faction and weighted[p.faction] ~= nil and p.pos then
            local inZone, inHot = Zone.where(zone, p.pos)
            if inZone then
                weighted[p.faction] = weighted[p.faction] + Zone.weight(config, inHot)
                raw[p.faction] = raw[p.faction] + 1
                inside[#inside + 1] = { player = p, inHotZone = inHot }
            end
        end
    end
    return weighted, raw, inside
end

-- ------------------------------------------------------------------ замес

-- Урон между противниками запускает и продлевает замес вокруг точки попадания.
-- Союзный огонь замес не создаёт.
function Zone.noteDamage(zone, attackerFaction, victimFaction, pos, now, config)
    if not attackerFaction or not victimFaction then return false end
    if attackerFaction == victimFaction then return false end
    zone.combat[#zone.combat + 1] = { x = pos.x, y = pos.y, at = now }
    Zone.prune(zone, now, config)
    return true
end

-- Выбрасывает события старше окна (60 с). Вызывать раз в тик.
function Zone.prune(zone, now, config)
    local window = config.zone.combatWindowSeconds or 60
    local kept = {}
    for _, e in ipairs(zone.combat) do
        if now - e.at <= window then kept[#kept + 1] = e end
    end
    zone.combat = kept
    return #kept
end

-- Идёт ли замес в радиусе combatRadius от точки игрока.
function Zone.combatNear(zone, pos, now, config)
    local window = config.zone.combatWindowSeconds or 60
    local r = config.zone.combatRadius or 50
    for _, e in ipairs(zone.combat) do
        if now - e.at <= window then
            local dx, dy = pos.x - e.x, pos.y - e.y
            if dx * dx + dy * dy <= r * r then return true end
        end
    end
    return false
end

-- ------------------------------------------------------------------ мост к экономике

-- Собирает opts для Economy.tickPresence. afkBlocked — из Economy.afkState.
function Zone.presence(zone, player, now, config, afkBlocked)
    local inZone, inHot = Zone.where(zone, player.pos)
    return {
        alive   = player.alive and true or false,
        inZone  = inZone,
        hotZone = inHot,
        combat  = Zone.combatNear(zone, player.pos, now, config),
        active  = not afkBlocked,
    }
end

-- ------------------------------------------------------------------ ротация

function Zone.rotate(zone, points, index)
    local p = points and points[index]
    if not p then return nil, "no_point" end
    zone.center = { x = p.x, y = p.y, z = p.z }
    return zone.center   -- события урона не чистим: они привязаны к миру и истечут сами
end

CW_ZONE = Zone
return Zone