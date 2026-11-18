local L = dofile("shared/logistics.lua")

local config = {
    logistics = {
        hqRadius = 100,
        fob = { size = 25, storageCap = 15000, unpackSeconds = 15,
                hackSeconds = 40, maxPerFaction = 1 },
        cargo = {
            palletUnits = { materials = 1500, fuel = 1500, parts = 1500, ammo = 1500 },
            boxContents = { ammo = 200, medkit = 5 },
            capacity = { car = { pallets = 1, boxes = 2 }, truck = { pallets = 4, boxes = 8 } },
        },
    },
}

local passed, failed = 0, 0
local function eq(a, b, msg)
    if a == b then passed = passed + 1
    else failed = failed + 1
        print(("FAIL: %s (ожидали %s, получили %s)"):format(msg, tostring(b), tostring(a))) end
end

local origin = { x = 0, y = 0, z = 0 }
local fob = L.newFob(1, "arasaka", origin, config)

print("=== Квадрат 25 м ===")
eq(L.inFob(fob, { x = 12, y = 12 }), true, "внутри квадрата")
eq(L.inFob(fob, { x = 13, y = 0 }), false, "за границей половины стороны")
eq(L.inFob(fob, { x = 12.5, y = 12.5 }), true, "ровно на границе — внутри")

print("=== Двери ===")
eq(L.canOpenDoor(fob, "arasaka"), true, "своим открывается")
local ok, err = L.canOpenDoor(fob, "militech")
eq(ok, false, "врагам не открывается")
eq(err, "enemy_fob", "причина: вражеская база")

print("=== Выгрузка и распаковка ===")
local pallet = { kind = "pallet", resource = "materials" }
local entry = L.unload(fob, "arasaka", { x = 5, y = 5 }, pallet, config)
eq(fob.storage.materials, 0, "выгруженный груз ещё НЕ на складе")
eq(#fob.pending, 1, "груз ждёт распаковки")
eq(L.unpackSeconds(config), 15, "распаковка 15 секунд")

local moved, left = L.unpack(fob, entry, config)
eq(moved, 1500, "на склад зашло 1500")
eq(left, 0, "груз распакован полностью")
eq(fob.storage.materials, 1500, "склад накопил ресы")
_, err = L.unpack(fob, entry, config)
eq(err, "already_unpacked", "повторно не распаковывается")

_, err = L.unload(fob, "militech", { x = 5, y = 5 }, pallet, config)
eq(err, "enemy_fob", "враг не выгружает на чужую базу")
_, err = L.unload(fob, "arasaka", { x = 50, y = 50 }, pallet, config)
eq(err, "outside_fob", "вне квадрата выгрузка невозможна")

print("=== Ящики — второй тип груза ===")
local box = L.unload(fob, "arasaka", { x = 1, y = 1 }, { kind = "box", item = "medkit" }, config)
eq(box.target, "supplies", "ящик идёт в припасы, не в склад ресов")
L.unpack(fob, box, config)
eq(fob.supplies.medkit, 5, "в ящике 5 аптечек")

print("=== Потолок склада 15000 ===")
local f2 = L.newFob(2, "arasaka", origin, config)
for i = 1, 10 do
    local e = L.unload(f2, "arasaka", origin, pallet, config)
    L.unpack(f2, e, config)
end
eq(f2.storage.materials, 15000, "10 поддонов заполнили склад ровно")
local e11 = L.unload(f2, "arasaka", origin, pallet, config)
_, err = L.unpack(f2, e11, config)
eq(err, "storage_full", "одиннадцатый не влезает")
f2.storage.materials = 14000
local moved2, left2 = L.unpack(f2, e11, config)
eq(moved2, 1000, "влезло столько, сколько было места")
eq(left2, 500, "остаток не потерян, ждёт следующей распаковки")

print("=== Трата ресов ===")
eq(L.spend(fob, "materials", 500), 1000, "потрачено на сооружение")
_, err = L.spend(fob, "materials", 99999)
eq(err, "not_enough", "больше остатка потратить нельзя")

print("=== Взлом 40 секунд ===")
local hack = L.startHack(fob, "militech", 100, config)
eq(hack.endsAt, 140, "взлом длится 40 с")
_, err = L.completeHack(fob, 139)
eq(err, "too_early", "раньше срока не захватывается")
_, err = L.startHack(fob, "kangtao", 110, config)
eq(err, "hack_in_progress", "второй взлом параллельно невозможен")
eq(L.completeHack(fob, 140), "militech", "база перешла к взломщику")
eq(L.canOpenDoor(fob, "militech"), true, "двери теперь открываются новым хозяевам")
eq(L.canOpenDoor(fob, "arasaka"), false, "прежним хозяевам — уже нет")
_, err = L.startHack(fob, "militech", 200, config)
eq(err, "own_fob", "свою базу взломать нельзя")

print("=== Уничтожение ===")
eq(L.destroy(fob), true, "база уничтожена взрывчаткой")
eq(fob.storage.materials, 0, "склад потерян")
eq(L.inFob(fob, origin), false, "квадрат больше не работает")
_, err = L.canOpenDoor(fob, "militech")
eq(err, "destroyed", "двери разрушенной базы не открываются")

print("=== Вместимость транспорта ===")
local p, b = L.capacity(config, "car")
eq(p, 1, "легковушка: 1 поддон")
eq(b, 2, "легковушка: 2 ящика")
eq(L.canLoad(config, "car", { pallets = 1 }, pallet), false, "второй поддон не влезает")
eq(L.canLoad(config, "truck", { pallets = 3 }, pallet), true, "грузовик берёт четвёртый")

print("=== Лимит баз на сторону ===")
local fobs = { [1] = L.newFob(1, "arasaka", origin, config) }
eq(L.canPlace(fobs, "arasaka", config), false, "вторая база своей стороны запрещена")
eq(L.canPlace(fobs, "militech", config), true, "другая сторона может поставить")

print("=== Штаб-квартира ===")
local hq = { position = { x = 1500, y = 0 } }
eq(L.atHQ({ x = 1550, y = 0 }, hq, config), true, "в штабе")
eq(L.atHQ({ x = 1700, y = 0 }, hq, config), false, "вне штаба")

print("")
print(("Пройдено: %d, Провалено: %d"):format(passed, failed))
if failed > 0 then os.exit(1) end
print("Все тесты зелёные")
os.exit(0)