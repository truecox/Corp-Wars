-- CORP WARS · логистика: штаб-квартира, грузы, F.O.B.
-- Чистый Lua, без платформы. Решения 2026-11-12 (Q32–Q33).
-- Сервер вызывает эти функции; прогресс-бары распаковки/взлома — через uikit.

local Logistics = {}

local RESOURCES = { "materials", "fuel", "parts", "ammo" }
Logistics.RESOURCES = RESOURCES

-- ------------------------------------------------------------------ F.O.B.

function Logistics.newFob(id, faction, position, config)
    local fob = {
        id = id, faction = faction, position = position,
        size = config.logistics.fob.size,
        storage = {}, supplies = {}, pending = {},
        destroyed = false, hack = nil, structures = {},
    }
    for _, r in ipairs(RESOURCES) do fob.storage[r] = 0 end
    return fob
end

-- Квадрат size×size с центром в position (по осям мира).
function Logistics.inFob(fob, pos)
    if fob.destroyed then return false end
    local half = fob.size / 2
    return math.abs(pos.x - fob.position.x) <= half
       and math.abs(pos.y - fob.position.y) <= half
end

-- Двери вражеским эджранерам не открываются.
function Logistics.canOpenDoor(fob, faction)
    if fob.destroyed then return false, "destroyed" end
    if faction ~= fob.faction then return false, "enemy_fob" end
    return true
end

function Logistics.countFaction(fobs, faction)
    local n = 0
    for _, f in pairs(fobs) do
        if f.faction == faction and not f.destroyed then n = n + 1 end
    end
    return n
end

function Logistics.canPlace(fobs, faction, config)
    local max = config.logistics.fob.maxPerFaction
    if max and Logistics.countFaction(fobs, faction) >= max then
        return false, "fob_limit"
    end
    return true
end

-- ------------------------------------------------------------------ грузы

function Logistics.capacity(config, vehicleClass)
    local c = config.logistics.cargo.capacity[vehicleClass]
    if not c then return nil, "unknown_vehicle" end
    return c.pallets, c.boxes
end

function Logistics.canLoad(config, vehicleClass, loaded, cargoItem)
    local pallets, boxes = Logistics.capacity(config, vehicleClass)
    if not pallets then return false, "unknown_vehicle" end
    if cargoItem.kind == "pallet" then
        if (loaded.pallets or 0) >= pallets then return false, "no_pallet_room" end
    elseif cargoItem.kind == "box" then
        if (loaded.boxes or 0) >= boxes then return false, "no_box_room" end
    else
        return false, "unknown_cargo_kind"
    end
    return true
end

-- Выгрузка внутрь квадрата. Груз ЖДЁТ распаковки, на склад сразу не попадает.
function Logistics.unload(fob, faction, pos, cargoItem, config)
    if fob.destroyed then return nil, "destroyed" end
    if faction ~= fob.faction then return nil, "enemy_fob" end
    if not Logistics.inFob(fob, pos) then return nil, "outside_fob" end

    local entry
    if cargoItem.kind == "pallet" then
        local units = config.logistics.cargo.palletUnits[cargoItem.resource]
        if not units then return nil, "unknown_resource" end
        entry = { target = "storage", key = cargoItem.resource, units = units }
    elseif cargoItem.kind == "box" then
        local count = config.logistics.cargo.boxContents[cargoItem.item]
        if not count then return nil, "unknown_item" end
        entry = { target = "supplies", key = cargoItem.item, units = count }
    else
        return nil, "unknown_cargo_kind"
    end

    entry.unpacked = false
    fob.pending[#fob.pending + 1] = entry
    return entry
end

function Logistics.unpackSeconds(config)
    return config.logistics.fob.unpackSeconds
end

-- Распаковка после успешного 15-секундного прогресса.
-- Возвращает: сколько зашло на склад, сколько осталось в грузе.
-- Переполнение НЕ теряет ресы: остаток ждёт следующей распаковки.
function Logistics.unpack(fob, entry, config)
    if fob.destroyed then return nil, "destroyed" end
    if not entry or entry.unpacked then return nil, "already_unpacked" end

    local store = (entry.target == "storage") and fob.storage or fob.supplies
    local current = store[entry.key] or 0
    local room = math.huge
    if entry.target == "storage" then
        room = config.logistics.fob.storageCap - current
    end
    if room <= 0 then return nil, "storage_full" end

    local moved = math.min(entry.units, room)
    store[entry.key] = current + moved
    entry.units = entry.units - moved
    if entry.units == 0 then entry.unpacked = true end
    return moved, entry.units
end

-- Трата ресов: сооружения / ремонт / башни / установка.
function Logistics.spend(fob, resource, amount)
    if fob.destroyed then return nil, "destroyed" end
    local have = fob.storage[resource]
    if not have then return nil, "unknown_resource" end
    if type(amount) ~= "number" or amount <= 0 then return nil, "invalid_amount" end
    if have < amount then return nil, "not_enough" end
    fob.storage[resource] = have - amount
    return fob.storage[resource]
end

-- ------------------------------------------------------------------ взлом и уничтожение

function Logistics.startHack(fob, faction, now, config)
    if fob.destroyed then return nil, "destroyed" end
    if faction == fob.faction then return nil, "own_fob" end
    if fob.hack then return nil, "hack_in_progress" end
    fob.hack = {
        faction = faction, startedAt = now,
        endsAt = now + config.logistics.fob.hackSeconds,
    }
    return fob.hack
end

function Logistics.completeHack(fob, now)
    if not fob.hack then return nil, "no_hack" end
    if now < fob.hack.endsAt then return nil, "too_early" end
    local newFaction = fob.hack.faction
    fob.faction = newFaction
    fob.hack = nil
    return newFaction
end

function Logistics.cancelHack(fob)
    if not fob.hack then return false end
    fob.hack = nil
    return true
end

-- Любая взрывчатка. Склад и грузы теряются.
function Logistics.destroy(fob)
    if fob.destroyed then return false end
    fob.destroyed = true
    fob.hack = nil
    for _, r in ipairs(RESOURCES) do fob.storage[r] = 0 end
    fob.supplies, fob.pending = {}, {}
    return true
end

-- ------------------------------------------------------------------ штаб-квартира

function Logistics.atHQ(pos, hq, config)
    local r = config.logistics.hqRadius
    local dx, dy = pos.x - hq.position.x, pos.y - hq.position.y
    return (dx * dx + dy * dy) <= r * r
end

CW_LOGISTICS = Logistics
return Logistics