local Items = dofile("shared/items.lua")

local config = { items = {
    maxdoc = { name = "MaxDoc", kind = "medical", charges = 1, price = 500,
               firstFreePerLife = true, reviveMethod = "maxdoc", lootable = true },
    medkit = { name = "Аптечка", kind = "medical", charges = 5, price = 700,
               reviveMethod = "medkit", lootable = true },
    defib  = { name = "Деф", kind = "medical", charges = 10, price = 2000,
               reviveMethod = "defib", lootable = true },
    rifle  = { name = "Винтовка", kind = "weapon", charges = nil, price = 3000,
               lootable = true },
} }

local passed, failed = 0, 0
local function eq(a, b, msg)
    if a == b then passed = passed + 1
    else failed = failed + 1
        print(("FAIL: %s (ожидали %s, получили %s)"):format(msg, tostring(b), tostring(a))) end
end

local reg = Items.newRegistry()
local me = { kind = "player", id = 7 }

print("=== Создание экземпляров ===")
local mk = Items.spawn(reg, "medkit", config, me, { paid = 700 })
eq(mk.charges, 5, "аптечка создана с 5 зарядами")
eq(mk.holder.id, 7, "владелец — игрок 7")
eq(mk.uid, "item:1", "uid выдан реестром")
local _, err = Items.spawn(reg, "nosuch", config, me)
eq(err, "unknown_item", "неизвестный предмет отклонён")
_, err = Items.spawn(reg, "medkit", config, { kind = "nowhere", id = 1 })
eq(err, "invalid_holder", "недопустимый владелец отклонён")
_, err = Items.spawn(reg, "medkit", config, me, { charges = 0 })
eq(err, "empty_item", "пустой предмет не создаётся")

print("=== Заряды и исчезновение ===")
local _, left = Items.use(reg, mk.uid)
eq(left, 4, "после поднятия осталось 4")
for i = 1, 4 do Items.use(reg, mk.uid) end
eq(mk.destroyed, true, "пятый заряд уничтожил аптечку")
_, err = Items.use(reg, mk.uid)
eq(err, "destroyed", "использовать исчезнувший предмет нельзя")
eq(#Items.heldBy(reg, "player", 7), 0, "у игрока аптечки больше нет")

print("=== Нерасходуемый предмет ===")
local rifle = Items.spawn(reg, "rifle", config, me)
local _, rem = Items.use(reg, rifle.uid)
eq(rem, nil, "у оружия зарядов нет")
eq(rifle.destroyed, false, "оружие не исчезает от использования")

print("=== Анти-дюп: ровно один владелец ===")
local mk2 = Items.spawn(reg, "medkit", config, me, { paid = 700 })
local corpse = { kind = "corpse", id = "c1" }
Items.transfer(reg, mk2.uid, corpse)
eq(mk2.holder.kind, "corpse", "предмет у трупа")
eq(#Items.heldBy(reg, "player", 7), 1, "у игрока осталась только винтовка")

local looter = 9
local got = Items.lootFromCorpse(reg, mk2.uid, looter, config)
eq(got.holder.id, 9, "лутер стал владельцем")
eq(got.uid, mk2.uid, "это тот же экземпляр, не копия")
eq(#Items.heldBy(reg, "corpse", "c1"), 0, "на трупе предмета больше нет")
_, err = Items.lootFromCorpse(reg, mk2.uid, 10, config)
eq(err, "not_a_corpse", "второй раз с трупа не снять")

print("=== Смерть выкладывает лут ===")
local victim = 11
Items.spawn(reg, "medkit", config, { kind = "player", id = victim })
Items.spawn(reg, "defib", config, { kind = "player", id = victim })
local moved = Items.onPlayerDeath(reg, victim, "c2", config)
eq(#moved, 2, "оба предмета ушли на труп")
eq(#Items.heldBy(reg, "player", victim), 0, "у мертвеца инвентарь пуст")
eq(#Items.heldBy(reg, "corpse", "c2"), 2, "на трупе два предмета")

print("=== Поднятие предметом отдаёт метод ===")
local medic = 12
local d = Items.spawn(reg, "defib", config, { kind = "player", id = medic }, { paid = 2000 })
local method, used = Items.consumeForRevive(reg, d.uid, config)
eq(method, "defib", "метод для экономики — defib")
eq(used, 9, "осталось 9 зарядов")
local md = Items.spawn(reg, "maxdoc", config, { kind = "player", id = medic })
method, used = Items.consumeForRevive(reg, md.uid, config)
eq(method, "maxdoc", "MaxDoc отдаёт свой метод")
eq(used, 0, "MaxDoc одноразовый — кончился")
eq(md.destroyed, true, "MaxDoc исчез после использования")
eq(Items.paidValue(d), 2000, "запомнено, сколько заплачено")

print("=== Использовать можно только из инвентаря ===")
local ground = Items.spawn(reg, "medkit", config, { kind = "ground", id = "g1" })
_, err = Items.use(reg, ground.uid)
eq(err, "not_in_inventory", "с земли использовать нельзя")
eq(Items.findUsable(reg, 7, "medkit"), nil, "у игрока 7 аптечек нет")
Items.transfer(reg, ground.uid, { kind = "player", id = 7 })
eq(Items.findUsable(reg, 7, "medkit").uid, ground.uid, "подобрал — нашлась")

print("=== Персистентность ===")
local rows = Items.serialize(reg)
local reg2 = Items.newRegistry()
local n = Items.restore(reg2, rows, config)
eq(n, #rows, "все живые предметы восстановлены")
local restored = Items.get(reg2, mk2.uid)
eq(restored.charges, mk2.charges, "заряды пережили рестарт")
eq(restored.holder.id, 9, "владелец пережил рестарт")
_, err = Items.spawn(reg2, "medkit", config, me, { uid = mk2.uid })
eq(err, "duplicate_uid", "повторный uid отклонён — дюп при восстановлении невозможен")
local fresh = Items.spawn(reg2, "medkit", config, me)
eq(fresh.uid ~= mk2.uid, true, "новый uid не столкнулся с восстановленным")

print("")
print(("Пройдено: %d, Провалено: %d"):format(passed, failed))
if failed > 0 then os.exit(1) end
print("Все тесты зелёные")
os.exit(0)