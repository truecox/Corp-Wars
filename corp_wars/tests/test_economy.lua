local Economy = dofile("shared/economy.lua")

local config = {
    match = { tickSeconds = 30, maxTicks = 300, ticksToWin = 100, minParticipationSeconds = 900 },
    zone  = { hotZoneMoneyMult = 2, combatWindowSeconds = 60 },
    economy = {
        startingCash = 10000, zoneEntry = 250, zonePresence = 160, combatPresence = 200,
        assistReward = 150, transportFighter = 200, transportPallet = 1000,
        revive = {
            hand   = { reward = 800,  seconds = 20 },
            maxdoc = { reward = 800,  seconds = 5 },
            medkit = { reward = 1000, seconds = 10 },
            defib  = { reward = 1200, seconds = 0, chargeSeconds = 10 },
        },
        bribe = { step = 50, max = 500 },
        endBonus = { winner = 0.20, other = 0.05 },
        surviveRefund = 1.0,
        afk = { warnTicks = 2, blockTicks = 10 },
    },
}

local passed, failed = 0, 0
local function eq(a, b, msg)
    if a == b then passed = passed + 1
    else failed = failed + 1
        print(("FAIL: %s (ожидали %s, получили %s)"):format(msg, tostring(b), tostring(a))) end
end

print("=== Присутствие: ставки и очаг ===")
local w = Economy.newWallet(config)
Economy.tickPresence(w, config, { alive = true, inZone = true, tick = 1 })
eq(w.money, 10160, "обычное присутствие 160")
Economy.tickPresence(w, config, { alive = true, inZone = true, combat = true, tick = 2 })
eq(w.money, 10360, "замес 200")
Economy.tickPresence(w, config, { alive = true, inZone = true, combat = true, hotZone = true, tick = 3 })
eq(w.money, 10760, "замес в очаге 400")
Economy.tickPresence(w, config, { alive = true, inZone = true, hotZone = true, tick = 4 })
eq(w.money, 11080, "обычное в очаге 320")

local _, err = Economy.tickPresence(w, config, { alive = false, inZone = true, tick = 5 })
eq(err, "not_present", "мёртвый не получает")
_, err = Economy.tickPresence(w, config, { alive = true, inZone = false, tick = 6 })
eq(err, "not_present", "вне зоны не получает")
_, err = Economy.tickPresence(w, config, { alive = true, inZone = true, tick = 3 })
eq(err, "duplicate", "тик не оплачивается дважды")

print("=== Вход в зону: раз за жизнь ===")
local w2 = Economy.newWallet(config)
Economy.zoneEntry(w2, config, {})
eq(w2.money, 10250, "вход 250")
_, err = Economy.zoneEntry(w2, config, {})
eq(err, "already_paid_this_life", "повтор в той же жизни не платит")
Economy.newLife(w2)
Economy.zoneEntry(w2, config, {})
eq(w2.money, 10500, "после респавна вход платит снова")

print("=== Замес: окно 60 секунд ===")
local w3 = Economy.newWallet(config)
Economy.noteCombat(w3, config, 100)
eq(Economy.inCombat(w3, 130), true, "через 30 с замес ещё идёт")
eq(Economy.inCombat(w3, 160), true, "ровно 60 с — ещё замес")
eq(Economy.inCombat(w3, 161), false, "после 60 с замес кончился")
Economy.noteCombat(w3, config, 150)
eq(Economy.inCombat(w3, 200), true, "новый урон продлил окно")

print("=== AFK: 2 тика предупреждение, 10 блок ===")
local w4 = Economy.newWallet(config)
Economy.noteInput(w4, 0)
eq(Economy.afkState(w4, config, 30).warn, false, "1 тик — ещё не警告")
eq(Economy.afkState(w4, config, 60).warn, true, "2 тика — предупреждение")
eq(Economy.afkState(w4, config, 60).blocked, false, "2 тика — заработок ещё идёт")
eq(Economy.afkState(w4, config, 300).blocked, true, "10 тиков — заработок отключён")
Economy.noteInput(w4, 300)   -- кемпер выстрелил
eq(Economy.afkState(w4, config, 300).blocked, false, "выстрел сбросил AFK")
_, err = Economy.tickPresence(w4, config, { alive = true, inZone = true, active = false, tick = 1 })
eq(err, "afk", "заблокированный не получает")

print("=== Реанимация: четыре инструмента ===")
for method, reward in pairs({ hand = 800, maxdoc = 800, medkit = 1000, defib = 1200 }) do
    local wr = Economy.newWallet(config)
    Economy.revive(wr, config, method, { key = "r1" })
    eq(wr.money, 10000 + reward, ("поднятие %s → %d"):format(method, reward))
end
local secs, charge = Economy.reviveTiming(config, "hand")
eq(secs, 20, "рукой 20 с")
secs = Economy.reviveTiming(config, "maxdoc")
eq(secs, 5, "MaxDoc 5 с")
secs = Economy.reviveTiming(config, "medkit")
eq(secs, 10, "аптечка 10 с")
secs, charge = Economy.reviveTiming(config, "defib")
eq(secs, 0, "деф поднимает мгновенно")
eq(charge, 10, "деф требует 10 с предзарядки")
local wh = Economy.newWallet(config)
Economy.revive(wh, config, "defib", { key = "r1", hotZone = true })
eq(wh.money, 12400, "деф в очаге ×2 = 2400")

print("=== Выкуп ===")
local downed = Economy.newWallet(config, 1000)
local medic  = Economy.newWallet(config, 1000)
eq(Economy.bribePledge(downed, config, 500), 500, "выкуп 500 принят")
_, err = Economy.bribePledge(downed, config, 550)
eq(err, "over_max", "выше максимума нельзя")
_, err = Economy.bribePledge(downed, config, 75)
eq(err, "invalid_step", "не кратно шагу 50")
local poor = Economy.newWallet(config, 100)
_, err = Economy.bribePledge(poor, config, 300)
eq(err, "insufficient_funds", "нельзя обещать больше кошелька")

Economy.bribePledge(downed, config, 500)
local paid = Economy.bribeSettle(downed, medic, config, { key = "rev9" })
eq(paid, 500, "перевод 500 при успешном поднятии")
eq(downed.money, 500, "у нокнутого списано")
eq(medic.money, 1500, "поднявший получил")
_, err = Economy.bribeSettle(downed, medic, config, { key = "rev10" })
eq(err, "no_bribe", "повторно выкуп не платится")

print("=== Закуп, возврат последнего забега ===")
local w5 = Economy.newWallet(config)
Economy.charge(w5, "kit", 6000, { refundable = true })
eq(w5.money, 4000, "кит куплен")
eq(Economy.lifeNet(w5), -6000, "плашка жизни −6000")
Economy.tickPresence(w5, config, { alive = true, inZone = true, tick = 1 })
eq(Economy.lifeNet(w5), -5840, "заработок уменьшил минус")

-- Живой на финише → полный возврат последнего забега + премия.
Economy.addParticipation(w5, 1800)
local res = Economy.endMatch(w5, config, { place = 1, downed = false, matchId = 1 })
eq(res.refund, 6000, "полный возврат 6000")
eq(res.bonus, 32, "премия 20% от заработанного 160")

-- Нокнутый на финише → возврата нет.
local w6 = Economy.newWallet(config)
Economy.charge(w6, "kit", 6000, { refundable = true })
Economy.addParticipation(w6, 1800)
res = Economy.endMatch(w6, config, { place = 1, downed = true, matchId = 2 })
eq(res.refund, 0, "нокнутый не получает возврат")
eq(res.refundSkipped, "downed", "причина: нокнут")

-- Возвращается только ПОСЛЕДНЯЯ жизнь.
local w7 = Economy.newWallet(config)
Economy.charge(w7, "kit", 3000, { refundable = true })
Economy.newLife(w7)
Economy.charge(w7, "kit", 2000, { refundable = true })
Economy.addParticipation(w7, 1800)
res = Economy.endMatch(w7, config, { place = 2, downed = false, matchId = 3 })
eq(res.refund, 2000, "возврат только последней жизни")

-- Уничтоженная техника выпадает из возврата.
local w8 = Economy.newWallet(config)
Economy.charge(w8, "kit", 1000, { refundable = true })
Economy.charge(w8, "vehicle", 800, { refundable = true })
Economy.markLost(w8, 800)
Economy.addParticipation(w8, 1800)
res = Economy.endMatch(w8, config, { place = 3, downed = false, matchId = 4 })
eq(res.refund, 1000, "техника уничтожена — не возвращена")

print("=== Премия: процент и гейт участия ===")
local w9 = Economy.newWallet(config)
for t = 1, 10 do Economy.tickPresence(w9, config, { alive = true, inZone = true, tick = t }) end
eq(w9.bonusBase, 1600, "заработано 1600")
Economy.addParticipation(w9, 1800)
res = Economy.endMatch(w9, config, { place = 1, downed = true, matchId = 5 })
eq(res.bonus, 320, "победитель +20% = 320")

local w10 = Economy.newWallet(config)
for t = 1, 10 do Economy.tickPresence(w10, config, { alive = true, inZone = true, tick = t }) end
Economy.addParticipation(w10, 1800)
res = Economy.endMatch(w10, config, { place = 2, downed = true, matchId = 6 })
eq(res.bonus, 80, "проигравший +5% = 80")

local w11 = Economy.newWallet(config)
for t = 1, 10 do Economy.tickPresence(w11, config, { alive = true, inZone = true, tick = t }) end
Economy.addParticipation(w11, 600)
res = Economy.endMatch(w11, config, { place = 1, downed = true, matchId = 7 })
eq(res.bonus, 0, "меньше 15 минут — премии нет")
eq(res.bonusSkipped, "participation_gate", "причина: гейт участия")
Economy.resetParticipation(w11)
eq(w11.participation, 0, "вышел-зашёл обнулил участие")

print("=== Логистика и ассисты ===")
local w12 = Economy.newWallet(config)
Economy.transportFighter(w12, config, { key = "f1" })
Economy.transportFighter(w12, config, { key = "f2" })
eq(w12.money, 10400, "двое доставленных → 400")
Economy.transportPallet(w12, config, { key = "p1" })
eq(w12.money, 11400, "поддон → 1000")
Economy.assist(w12, config, { key = "a1" })
eq(w12.money, 11550, "ассист → 150")

print("=== Расчёт ===")
local s = Economy.settle(w5)
eq(s.money, w5.seed + s.earned - s.spent, "баланс = seed + заработок − траты")
eq(s.delta, s.earned - s.spent, "delta сходится")

print("=== Покупка предметов ===")
local config2 = {
    match = config.match, zone = config.zone,
    economy = config.economy,
    items = {
        maxdoc = { charges = 1, price = 500, firstFreePerLife = true },
        medkit = { charges = 5, price = 700 },
    },
}
local wb = Economy.newWallet(config2)
eq(Economy.itemPrice(config2, "maxdoc", wb), 0, "первый MaxDoc за жизнь бесплатный")
Economy.buyItem(wb, config2, "maxdoc", {})
eq(wb.money, 10000, "бесплатный не списал денег")
eq(Economy.itemPrice(config2, "maxdoc", wb), 500, "второй уже по 500")
Economy.buyItem(wb, config2, "maxdoc", {})
eq(wb.money, 9500, "списано 500")
Economy.buyItem(wb, config2, "medkit", {})
eq(wb.money, 8800, "аптечка 700")
eq(wb.life.refundable, 1200, "покупки попали в возвратный пул")
Economy.newLife(wb)
eq(Economy.itemPrice(config2, "maxdoc", wb), 0, "после респавна снова бесплатный")

print("")
print(("Пройдено: %d, Провалено: %d"):format(passed, failed))
if failed > 0 then os.exit(1) end
print("Все тесты зелёные")
os.exit(0)

