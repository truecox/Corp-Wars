local Zone  = dofile("shared/zone.lua")
local Rules = dofile("shared/rules.lua")

local config = {
    factions = { { id = "arasaka" }, { id = "militech" }, { id = "kangtao" } },
    match = { tickSeconds = 30, ticksToWin = 100, maxTicks = 300, contestedNoScore = true },
    zone = { zoneRadius = 600, hotZoneRadius = 120, hotZoneWeight = 2,
             combatRadius = 50, combatWindowSeconds = 60 },
}

local passed, failed = 0, 0
local function eq(a, b, msg)
    if a == b then passed = passed + 1
    else failed = failed + 1
        print(("FAIL: %s (ожидали %s, получили %s)"):format(msg, tostring(b), tostring(a))) end
end

local z = Zone.new(config, { x = 0, y = 0, z = 0 })

print("=== Геометрия зоны и очага ===")
local inZone, inHot = Zone.where(z, { x = 0, y = 0 })
eq(inZone, true, "центр — в зоне")
eq(inHot, true, "центр — в очаге")
inZone, inHot = Zone.where(z, { x = 150, y = 0 })
eq(inZone, true, "150 м — в зоне")
eq(inHot, false, "150 м — вне очага")
inZone = Zone.where(z, { x = 700, y = 0 })
eq(inZone, false, "700 м — вне зоны")
eq(Zone.weight(config, true), 2, "в очаге вес ×2")
eq(Zone.weight(config, false), 1, "вне очага вес 1")

print("=== Взвешенный контроль ===")
local players = {
    { faction = "arasaka",  pos = { x = 10,  y = 0 }, alive = true },   -- очаг, вес 2
    { faction = "arasaka",  pos = { x = 20,  y = 0 }, alive = true },   -- очаг, вес 2
    { faction = "militech", pos = { x = 300, y = 0 }, alive = true },   -- зона, вес 1
    { faction = "kangtao",  pos = { x = 900, y = 0 }, alive = true },   -- вне зоны
    { faction = "militech", pos = { x = 50,  y = 0 }, alive = false },  -- мёртв
}
local weighted, raw, inside = Zone.counts(z, players, config)
eq(weighted.arasaka, 4, "двое в очаге → вес 4")
eq(weighted.militech, 1, "один в зоне → вес 1")
eq(weighted.kangtao, 0, "вне зоны не считается")
eq(raw.arasaka, 2, "сырой счёт: 2 живых arasaka")
eq(#inside, 3, "в зоне трое живых")
eq(Rules.tickScore(weighted, config), "arasaka", "лидер по весу — arasaka")

print("=== Вес очага решает спор ===")
-- 1 в очаге (вес 2) против 2 в зоне (вес 2) → спор, хотя людей меньше.
local tie = {
    { faction = "arasaka",  pos = { x = 10,  y = 0 }, alive = true },
    { faction = "militech", pos = { x = 300, y = 0 }, alive = true },
    { faction = "militech", pos = { x = 350, y = 0 }, alive = true },
}
local w2, r2 = Zone.counts(z, tie, config)
eq(w2.arasaka, 2, "один в очаге = 2")
eq(w2.militech, 2, "двое в зоне = 2")
eq(r2.militech, 2, "людей у militech больше")
eq(Rules.tickScore(w2, config), nil, "равный вес → спор, тик не достаётся никому")

print("=== Замес: радиус 50 м, окно 60 с ===")
eq(Zone.noteDamage(z, "arasaka", "arasaka", { x = 0, y = 0 }, 100, config), false,
   "союзный огонь замес не создаёт")
eq(Zone.noteDamage(z, "arasaka", "militech", { x = 0, y = 0 }, 100, config), true,
   "урон между противниками создаёт замес")
eq(Zone.combatNear(z, { x = 40, y = 0 }, 110, config), true, "в 40 м замес слышен")
eq(Zone.combatNear(z, { x = 60, y = 0 }, 110, config), false, "в 60 м — уже нет")
eq(Zone.combatNear(z, { x = 0, y = 0 }, 160, config), true, "ровно 60 с — ещё замес")
eq(Zone.combatNear(z, { x = 0, y = 0 }, 161, config), false, "после 60 с замес кончился")
Zone.noteDamage(z, "militech", "kangtao", { x = 0, y = 0 }, 150, config)
eq(Zone.combatNear(z, { x = 0, y = 0 }, 200, config), true, "новый урон продлил окно")
eq(Zone.prune(z, 300, config), 0, "старые события выброшены")

print("=== Мост к присутствию ===")
local p = { faction = "arasaka", pos = { x = 10, y = 0 }, alive = true }
Zone.noteDamage(z, "arasaka", "militech", { x = 0, y = 0 }, 400, config)
local opts = Zone.presence(z, p, 410, config, false)
eq(opts.alive, true, "жив")
eq(opts.inZone, true, "в зоне")
eq(opts.hotZone, true, "в очаге")
eq(opts.combat, true, "замес рядом")
eq(opts.active, true, "не AFK")
eq(Zone.presence(z, p, 410, config, true).active, false, "AFK-блок выключает заработок")
local dead = { faction = "arasaka", pos = { x = 10, y = 0 }, alive = false }
eq(Zone.presence(z, dead, 410, config, false).alive, false, "мёртвый не зарабатывает")

print("=== Ротация зоны ===")
local pts = { { x = 1000, y = 0, z = 0 }, { x = -1000, y = 0, z = 0 } }
Zone.rotate(z, pts, 1)
eq(z.center.x, 1000, "зона сместилась на первую точку")
eq(Zone.where(z, { x = 0, y = 0 }), false, "старый центр больше не в зоне")
local _, err = Zone.rotate(z, pts, 9)
eq(err, "no_point", "несуществующая точка отклонена")

print("")
print(("Пройдено: %d, Провалено: %d"):format(passed, failed))
if failed > 0 then os.exit(1) end
print("Все тесты зелёные")
os.exit(0)