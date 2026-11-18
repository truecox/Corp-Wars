-- CORP WARS · предметы как сущности. Чистый Lua, без платформы.
--
-- ГЛАВНЫЙ ИНВАРИАНТ (анти-дюп, Ф1.4.3): у предмета ровно ОДИН владелец.
-- Владелец — одно поле item.holder, а не запись в двух списках, поэтому
-- состояние «предмет и у трупа, и у лутера» непредставимо в принципе.
-- Копии не создаются никогда: лут — это перенос владельца.

local Items = {}

local HOLDER_KINDS = { player = true, corpse = true, ground = true }
Items.HOLDER_KINDS = HOLDER_KINDS

local function validHolder(h)
    return type(h) == "table" and HOLDER_KINDS[h.kind] and h.id ~= nil
end

-- ------------------------------------------------------------------ реестр

function Items.newRegistry()
    return { nextUid = 1, items = {} }
end

-- Создать экземпляр. opts.uid — для восстановления из БД,
-- opts.charges — остаток заряда, opts.paid — сколько за него заплачено.
function Items.spawn(reg, defId, config, holder, opts)
    local def = config.items[defId]
    if not def then return nil, "unknown_item" end
    if not validHolder(holder) then return nil, "invalid_holder" end
    opts = opts or {}

    local charges = opts.charges
    if charges == nil then charges = def.charges end
    if charges ~= nil and charges <= 0 then return nil, "empty_item" end

    local uid = opts.uid
    if uid then
        if reg.items[uid] then return nil, "duplicate_uid" end
        local n = tonumber(tostring(uid):match("^item:(%d+)$"))
        if n and n >= reg.nextUid then reg.nextUid = n + 1 end
    else
        uid = ("item:%d"):format(reg.nextUid)
        reg.nextUid = reg.nextUid + 1
    end

    local item = {
        uid = uid, defId = defId,
        charges = charges,
        holder = holder,
        paid = opts.paid or 0,
        destroyed = false,
    }
    reg.items[uid] = item
    return item
end

function Items.get(reg, uid)
    local item = reg.items[uid]
    if not item then return nil, "not_found" end
    return item
end

-- Все живые предметы владельца.
function Items.heldBy(reg, kind, id)
    local out = {}
    for _, item in pairs(reg.items) do
        if not item.destroyed and item.holder.kind == kind and item.holder.id == id then
            out[#out + 1] = item
        end
    end
    return out
end

-- ------------------------------------------------------------------ перемещение

-- Атомарная смена владельца. Возвращает предмет и прежнего владельца.
function Items.transfer(reg, uid, newHolder)
    local item = reg.items[uid]
    if not item then return nil, "not_found" end
    if item.destroyed then return nil, "destroyed" end
    if not validHolder(newHolder) then return nil, "invalid_holder" end
    local from = item.holder
    item.holder = newHolder
    return item, from
end

-- Лут с трупа: перенос, не копия.
function Items.lootFromCorpse(reg, uid, playerId, config)
    local item = reg.items[uid]
    if not item then return nil, "not_found" end
    if item.destroyed then return nil, "destroyed" end
    if item.holder.kind ~= "corpse" then return nil, "not_a_corpse" end
    local def = config.items[item.defId]
    if def and def.lootable == false then return nil, "not_lootable" end
    return Items.transfer(reg, uid, { kind = "player", id = playerId })
end

-- Смерть: лутабельные предметы игрока уходят на его труп.
function Items.onPlayerDeath(reg, playerId, corpseId, config)
    local moved = {}
    for _, item in ipairs(Items.heldBy(reg, "player", playerId)) do
        local def = config.items[item.defId]
        if def and def.lootable ~= false then
            Items.transfer(reg, item.uid, { kind = "corpse", id = corpseId })
            moved[#moved + 1] = item.uid
        end
    end
    return moved
end

-- ------------------------------------------------------------------ использование

function Items.canUse(reg, uid)
    local item = reg.items[uid]
    if not item then return false, "not_found" end
    if item.destroyed then return false, "destroyed" end
    if item.holder.kind ~= "player" then return false, "not_in_inventory" end
    if item.charges ~= nil and item.charges <= 0 then return false, "empty" end
    return true
end

-- Трата одного заряда. Последний заряд уничтожает предмет («просто исчезает»).
-- Возвращает предмет и остаток (nil = нерасходуемый).
function Items.use(reg, uid)
    local ok, err = Items.canUse(reg, uid)
    if not ok then return nil, err end
    local item = reg.items[uid]
    if item.charges == nil then return item, nil end

    item.charges = item.charges - 1
    if item.charges <= 0 then
        item.destroyed = true
        item.holder = { kind = "consumed", id = item.uid }
        return item, 0
    end
    return item, item.charges
end

-- Найти пригодный предмет этого типа у игрока.
function Items.findUsable(reg, playerId, defId)
    for _, item in pairs(reg.items) do
        if not item.destroyed and item.defId == defId
           and item.holder.kind == "player" and item.holder.id == playerId
           and (item.charges == nil or item.charges > 0) then
            return item
        end
    end
    return nil
end

-- Поднятие предметом: тратит заряд и отдаёт метод для экономики.
-- Экономика после этого только платит — про предметы она не знает.
function Items.consumeForRevive(reg, uid, config)
    local item = reg.items[uid]
    if not item then return nil, "not_found" end
    local def = config.items[item.defId]
    if not def or def.kind ~= "medical" then return nil, "not_medical" end
    if not def.reviveMethod then return nil, "no_revive_method" end
    local used, err = Items.use(reg, uid)
    if not used then return nil, err end
    return def.reviveMethod, used
end

-- Сколько денег «сгорело» вместе с предметом — для снятия с возвратного пула.
function Items.paidValue(item) return item.paid or 0 end

-- ------------------------------------------------------------------ персистентность

function Items.serialize(reg)
    local rows = {}
    for _, item in pairs(reg.items) do
        if not item.destroyed then
            rows[#rows + 1] = {
                uid = item.uid, defId = item.defId, charges = item.charges,
                holderKind = item.holder.kind, holderId = item.holder.id,
                paid = item.paid,
            }
        end
    end
    return rows
end

function Items.restore(reg, rows, config)
    local n = 0
    for _, r in ipairs(rows or {}) do
        local item, err = Items.spawn(reg, r.defId, config,
            { kind = r.holderKind, id = r.holderId },
            { uid = r.uid, charges = r.charges, paid = r.paid })
        if item then n = n + 1 else
            print(("[items] не восстановлен %s: %s"):format(tostring(r.uid), tostring(err)))
        end
    end
    return n
end

CW_ITEMS = Items
return Items