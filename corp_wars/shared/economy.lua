-- CORP WARS · экономика матча v2. Чистый Lua, без платформы.
-- Решения 2026-11-12 (Q20–Q31). Все движения денег — через Economy.apply.

local Economy = {}
local floor = math.floor

-- Эти поступления не считаются «заработком» для процентной премии.
local NOT_EARNING = { surviveRefund = true, endBonus = true, bribeIn = true }

function Economy.newWallet(config, seed)
    local start = seed
    if start == nil then start = config.economy.startingCash end
    return {
        money = start, seed = start,
        earned = 0, spent = 0, bonusBase = 0,
        ledger = {}, flags = {}, counters = {},
        life = { id = 1, spent = 0, earned = 0, refundable = 0, zoneEntryPaid = false },
        participation = 0,
        lastInputAt = 0,
        combatUntil = 0,
        bribe = 0,
    }
end

-- ------------------------------------------------------------------ ядро

function Economy.apply(w, reason, delta, opts)
    if type(reason) ~= "string" or reason == "" then return nil, "invalid_reason" end
    if type(delta) ~= "number" or delta ~= floor(delta) or delta == 0 then
        return nil, "invalid_amount"
    end
    opts = opts or {}
    if opts.key and w.flags[opts.key] then return nil, "duplicate" end

    local after = w.money + delta
    if after < 0 then return nil, "insufficient_funds" end

    w.money = after
    if delta > 0 then
        w.earned = w.earned + delta
        w.life.earned = w.life.earned + delta
        if not NOT_EARNING[reason] then w.bonusBase = w.bonusBase + delta end
    else
        w.spent = w.spent - delta
        w.life.spent = w.life.spent - delta
    end
    w.counters[reason] = (w.counters[reason] or 0) + 1
    if opts.key then w.flags[opts.key] = true end

    local entry = {
        seq = #w.ledger + 1, reason = reason, delta = delta, after = after,
        life = w.life.id, tick = opts.tick, key = opts.key, note = opts.note,
    }
    w.ledger[#w.ledger + 1] = entry
    return entry
end

-- Списание. opts.refundable = true → попадает в возвратный пул жизни.
function Economy.charge(w, reason, amount, opts)
    opts = opts or {}
    if type(amount) ~= "number" or amount <= 0 or amount ~= floor(amount) then
        return nil, "invalid_amount"
    end
    local entry, err = Economy.apply(w, reason, -amount, opts)
    if not entry then return nil, err end
    if opts.refundable then w.life.refundable = w.life.refundable + amount end
    return entry
end

-- Цена с учётом «первый за жизнь бесплатно».
function Economy.itemPrice(config, defId, w)
    local def = config.items and config.items[defId]
    if not def then return nil, "unknown_item" end
    if def.firstFreePerLife and ((w.life.bought[defId] or 0) == 0) then return 0 end
    return def.price or 0
end

-- Списывает деньги за предмет. Экземпляр создаёт вызывающий через Items.spawn,
-- передав возвращённую цену в opts.paid — чтобы знать, сколько «сгорит».
function Economy.buyItem(w, config, defId, opts)
    opts = opts or {}
    local price, err = Economy.itemPrice(config, defId, w)
    if price == nil then return nil, err end
    if price > 0 then
        local e, cerr = Economy.charge(w, defId, price, { refundable = true, key = opts.key })
        if not e then return nil, cerr end
    end
    w.life.bought[defId] = (w.life.bought[defId] or 0) + 1
    return price
end

-- Техника уничтожена → выпадает из возвратного пула.
function Economy.markLost(w, amount)
    if type(amount) ~= "number" or amount < 0 then return nil, "invalid_amount" end
    w.life.refundable = math.max(0, w.life.refundable - amount)
    return true
end

-- Новая жизнь (респавн): возвратный пул и вход в зону обнуляются.
function Economy.newLife(w)
    w.life = {
        id = w.life.id + 1, spent = 0, earned = 0, refundable = 0,
        zoneEntryPaid = false, bought = {},
    }
    w.bribe = 0
    return w.life.id
end

-- Плашка «заработок за жизнь»: может быть отрицательной, это не долг.
function Economy.lifeNet(w) return w.life.earned - w.life.spent end

-- ------------------------------------------------------------------ начисления

function Economy.zoneEntry(w, config, opts)
    opts = opts or {}
    if w.life.zoneEntryPaid then return nil, "already_paid_this_life" end
    local amount = config.economy.zoneEntry
    if type(amount) ~= "number" or amount <= 0 then return nil, "disabled" end
    local entry = Economy.apply(w, "zoneEntry", floor(amount), {
        tick = opts.tick, key = ("zoneEntry:%d"):format(w.life.id),
    })
    if entry then w.life.zoneEntryPaid = true end
    return entry
end

-- Присутствие: только живой и в зоне. Замес → 200. Очаг → ×2.
function Economy.tickPresence(w, config, opts)
    opts = opts or {}
    if not opts.alive or not opts.inZone then return nil, "not_present" end
    if opts.active == false then return nil, "afk" end

    local base = opts.combat and config.economy.combatPresence or config.economy.zonePresence
    if type(base) ~= "number" or base <= 0 then return nil, "disabled" end

    local amount = base
    if opts.hotZone then amount = base * (config.zone.hotZoneMoneyMult or 1) end

    return Economy.apply(w, "zonePresence", floor(amount), {
        tick = opts.tick,
        key  = opts.tick and ("presence:" .. opts.tick) or nil,
        note = opts.combat and "combat" or nil,
    })
end

-- Общая выплата по полю конфига; очаг даёт ×2 к любому действию.
local function pay(w, config, field, opts)
    opts = opts or {}
    local amount = config.economy[field]
    if type(amount) ~= "number" or amount <= 0 then return nil, "disabled" end
    local mult = opts.hotZone and (config.zone.hotZoneMoneyMult or 1) or 1
    return Economy.apply(w, field, floor(amount * mult), { tick = opts.tick, key = opts.key })
end

function Economy.assist(w, config, opts)           return pay(w, config, "assistReward", opts) end
function Economy.transportFighter(w, config, opts) return pay(w, config, "transportFighter", opts) end
function Economy.transportPallet(w, config, opts)  return pay(w, config, "transportPallet", opts) end

-- Реанимация: hand | maxdoc | medkit | defib.
function Economy.revive(w, config, method, opts)
    opts = opts or {}
    local tier = config.economy.revive and config.economy.revive[method]
    if not tier then return nil, "unknown_method" end

    -- Расходники: нет заряда → нет поднятия и нет выплаты.
    if method == "medkit" then
        local left, err = Economy.useMedkitCharge(w)
        if not left then return nil, err end
    elseif method == "defib" then
        local left, err = Economy.useDefibCharge(w)
        if not left then return nil, err end
    elseif method == "maxdoc" then
        local n = w.life.maxdocCount or 0
        if n <= 0 then return nil, "no_maxdoc" end
        w.life.maxdocCount = n - 1
    end

    local mult = opts.hotZone and (config.zone.hotZoneMoneyMult or 1) or 1
    return Economy.apply(w, "revive", floor(tier.reward * mult), {
        tick = opts.tick, key = opts.key, note = method,
    })
end

-- Длительность поднятия и предзарядка (для progress-бара).
function Economy.reviveTiming(config, method)
    local tier = config.economy.revive[method]
    if not tier then return nil end
    return tier.seconds, tier.chargeSeconds or 0
end

-- ------------------------------------------------------------------ выкуп

-- Нокнутый обещает выкуп. Шаг 50, максимум 500, не больше своего кошелька.
function Economy.bribePledge(w, config, amount)
    local b = config.economy.bribe
    if type(amount) ~= "number" or amount < 0 then return nil, "invalid_amount" end
    if amount ~= floor(amount) or amount % b.step ~= 0 then return nil, "invalid_step" end
    if amount > b.max then return nil, "over_max" end
    if amount > w.money then return nil, "insufficient_funds" end
    w.bribe = amount
    return amount
end

-- Перевод только при УСПЕШНОМ поднятии.
function Economy.bribeSettle(downed, reviver, config, opts)
    opts = opts or {}
    local amount = downed.bribe or 0
    if amount <= 0 then return nil, "no_bribe" end
    if downed.money < amount then return nil, "insufficient_funds" end

    local key = opts.key
    if key and (downed.flags[key .. ":out"] or reviver.flags[key .. ":in"]) then
        return nil, "duplicate"
    end

    local out = Economy.apply(downed, "bribeOut", -amount, { key = key and (key .. ":out") })
    if not out then return nil, "transfer_failed" end
    Economy.apply(reviver, "bribeIn", amount, { key = key and (key .. ":in") })
    downed.bribe = 0
    return amount
end

-- ------------------------------------------------------------------ AFK и замес

function Economy.noteInput(w, now) w.lastInputAt = now; return true end

function Economy.afkState(w, config, now)
    local idle = math.max(0, now - (w.lastInputAt or 0))
    local ticks = floor(idle / config.match.tickSeconds)
    local a = config.economy.afk
    return { idleTicks = ticks, warn = ticks >= a.warnTicks, blocked = ticks >= a.blockTicks }
end

function Economy.noteCombat(w, config, now)
    w.combatUntil = now + (config.zone.combatWindowSeconds or 60)
    return w.combatUntil
end

function Economy.inCombat(w, now) return now <= (w.combatUntil or 0) end

-- ------------------------------------------------------------------ участие

function Economy.addParticipation(w, seconds)
    w.participation = w.participation + seconds
    return w.participation
end

function Economy.resetParticipation(w) w.participation = 0 end

-- ------------------------------------------------------------------ итог матча
-- Досрочный выход. Возврат закупа только если игрок физически в штаб-квартире:
-- «закупился и передумал» не должно стоить денег. Гейт участия здесь не applies —
-- это отмена покупки, а не награда.
function Economy.leaveMatch(w, config, opts)
    opts = opts or {}
    if not opts.atHQ then return { refund = 0, refundSkipped = "not_in_hq" } end
    if w.life.refundable <= 0 then return { refund = 0, refundSkipped = "nothing_to_refund" } end

    local amount = floor(w.life.refundable * (config.economy.surviveRefund or 1))
    local e = Economy.apply(w, "surviveRefund", amount, {
        key = opts.key or ("leaveRefund:" .. w.life.id),
    })
    return { refund = e and amount or 0 }
end-- в newLife, в таблицу life добавить: maxdocBought = 0, medkitCharges = 0

function Economy.buyMedkit(w, config, opts)
    opts = opts or {}
    local price = config.economy.medkitPrice or 0
    if price > 0 then
        local e, err = Economy.charge(w, "medkit", price, { refundable = true, key = opts.key })
        if not e then return nil, err end
    end
    w.life.medkitCharges = config.economy.medkitCharges or 5
    return w.life.medkitCharges
end

function Economy.useMedkitCharge(w)
    local c = w.life.medkitCharges or 0
    if c <= 0 then return nil, "empty" end
    w.life.medkitCharges = c - 1
    return w.life.medkitCharges
end-- в newLife, в таблицу life добавить: maxdocBought = 0, medkitCharges = 0

-- Выплата за поднятие. Предмет и заряд проверяет Items ДО вызова.
function Economy.revive(w, config, method, opts)
    opts = opts or {}
    local tier = config.economy.revive and config.economy.revive[method]
    if not tier then return nil, "unknown_method" end
    local mult = opts.hotZone and (config.zone.hotZoneMoneyMult or 1) or 1
    return Economy.apply(w, "revive", floor(tier.reward * mult), {
        tick = opts.tick, key = opts.key, note = method,
    })
end

-- Первый MaxDoc за жизнь бесплатный, дальше по 500.
function Economy.maxdocPrice(config, boughtThisLife)
    if (boughtThisLife or 0) == 0 then return 0 end
    return config.economy.maxdocPrice or 500
end

function Economy.buyMaxDoc(w, config, opts)
    opts = opts or {}
    local price = Economy.maxdocPrice(config, w.life.maxdocBought)
    if price > 0 then
        local e, err = Economy.charge(w, "maxdoc", price, { refundable = true, key = opts.key })
        if not e then return nil, err end
    end
    w.life.maxdocBought = (w.life.maxdocBought or 0) + 1
    return w.life.maxdocBought, price
end

-- Первый MaxDoc за жизнь бесплатный, дальше по 500.
function Economy.maxdocPrice(config, boughtThisLife)
    if (boughtThisLife or 0) == 0 then return 0 end
    return config.economy.maxdocPrice or 500
end

function Economy.buyMaxDoc(w, config, opts)
    opts = opts or {}
    local price = Economy.maxdocPrice(config, w.life.maxdocBought)
    if price > 0 then
        local e, err = Economy.charge(w, "maxdoc", price, { refundable = true, key = opts.key })
        if not e then return nil, err end
    end
    w.life.maxdocBought = (w.life.maxdocBought or 0) + 1
    return w.life.maxdocBought, price
end

function Economy.buyMedkit(w, config, opts)
    opts = opts or {}
    local price = config.economy.medkitPrice or 0
    if price > 0 then
        local e, err = Economy.charge(w, "medkit", price, { refundable = true, key = opts.key })
        if not e then return nil, err end
    end
    w.life.medkitCharges = config.economy.medkitCharges or 5
    return w.life.medkitCharges
end

function Economy.useMedkitCharge(w)
    local c = w.life.medkitCharges or 0
    if c <= 0 then return nil, "empty" end
    w.life.medkitCharges = c - 1
    return w.life.medkitCharges
end-- в newLife, в таблицу life добавить: maxdocBought = 0, medkitCharges = 0

-- Первый MaxDoc за жизнь бесплатный, дальше по 500.
function Economy.maxdocPrice(config, boughtThisLife)
    if (boughtThisLife or 0) == 0 then return 0 end
    return config.economy.maxdocPrice or 500
end

function Economy.buyMaxDoc(w, config, opts)
    opts = opts or {}
    local price = Economy.maxdocPrice(config, w.life.maxdocBought)
    if price > 0 then
        local e, err = Economy.charge(w, "maxdoc", price, { refundable = true, key = opts.key })
        if not e then return nil, err end
    end
    w.life.maxdocBought = (w.life.maxdocBought or 0) + 1
    return w.life.maxdocBought, price
end

function Economy.buyMedkit(w, config, opts)
    opts = opts or {}
    local price = config.economy.medkitPrice or 0
    if price > 0 then
        local e, err = Economy.charge(w, "medkit", price, { refundable = true, key = opts.key })
        if not e then return nil, err end
    end
    w.life.medkitCharges = config.economy.medkitCharges or 5
    return w.life.medkitCharges
end

function Economy.useMedkitCharge(w)
    local c = w.life.medkitCharges or 0
    if c <= 0 then return nil, "empty" end
    w.life.medkitCharges = c - 1
    return w.life.medkitCharges
end-- в newLife, в таблицу life добавить: maxdocBought = 0, medkitCharges = 0

-- Первый MaxDoc за жизнь бесплатный, дальше по 500.
function Economy.maxdocPrice(config, boughtThisLife)
    if (boughtThisLife or 0) == 0 then return 0 end
    return config.economy.maxdocPrice or 500
end

function Economy.buyMaxDoc(w, config, opts)
    opts = opts or {}
    local price = Economy.maxdocPrice(config, w.life.maxdocBought)
    if price > 0 then
        local e, err = Economy.charge(w, "maxdoc", price, { refundable = true, key = opts.key })
        if not e then return nil, err end
    end
    w.life.maxdocBought = (w.life.maxdocBought or 0) + 1
    return w.life.maxdocBought, price
end

function Economy.buyMedkit(w, config, opts)
    opts = opts or {}
    local price = config.economy.medkitPrice or 0
    if price > 0 then
        local e, err = Economy.charge(w, "medkit", price, { refundable = true, key = opts.key })
        if not e then return nil, err end
    end
    w.life.medkitCharges = config.economy.medkitCharges or 5
    return w.life.medkitCharges
end

function Economy.useMedkitCharge(w)
    local c = w.life.medkitCharges or 0
    if c <= 0 then return nil, "empty" end
    w.life.medkitCharges = c - 1
    return w.life.medkitCharges
end
-- opts: place (1..3), downed, participationSeconds, matchId
function Economy.endMatch(w, config, opts)
    opts = opts or {}
    local result = { refund = 0, bonus = 0 }

    -- Премия: процент от заработанного, гейт по НЕПРЕРЫВНОМУ участию.
    local rate = (opts.place == 1) and config.economy.endBonus.winner or config.economy.endBonus.other
    local played = opts.participationSeconds or w.participation
    if played >= config.match.minParticipationSeconds then
        local bonus = floor(w.bonusBase * rate)
        if bonus > 0 then
            local e = Economy.apply(w, "endBonus", bonus, {
                key = opts.matchId and ("endBonus:" .. opts.matchId) or nil,
            })
            if e then result.bonus = bonus end
        end
    else
        result.bonusSkipped = "participation_gate"
    end

    -- Возврат закупа последней жизни: не нокнут И гейт участия пройден.
    if opts.downed then
        result.refundSkipped = "downed"
    elseif not enough then
        result.refundSkipped = "participation_gate"
    elseif w.life.refundable > 0 then
        local amount = floor(w.life.refundable * (config.economy.surviveRefund or 1))
        if amount > 0 then
            local e = Economy.apply(w, "surviveRefund", amount, {
                key = opts.matchId and ("refund:" .. opts.matchId) or nil,
            })
            if e then result.refund = amount end
        end
    else
        result.refundSkipped = "nothing_to_refund"
    end

    return result
end

function Economy.settle(w)
    return {
        money = w.money, delta = w.money - w.seed,
        earned = w.earned, spent = w.spent, bonusBase = w.bonusBase,
        lifeId = w.life.id, lifeNet = Economy.lifeNet(w),
        ledger = w.ledger,
    }
end

CW_ECONOMY = Economy
return Economy