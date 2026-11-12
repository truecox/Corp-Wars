-- CORP WARS · цикл фронта: зона, счёт, изоляция, поздний вход.
-- Фрагмент по Приложению B плана работ v2.0; имена API сверять с актуальной
-- справкой (https://open2077.net/docs/resource-runtime.md).

local Config = assert(CW_CONFIG, "CW_CONFIG не загружен")

-- Изоляция фронта в собственном routing bucket: игроки разных матчей
-- не видят друг друга; популяция NPC в bucket выключена. Матч живёт
-- до 300 очков или 2,5 часа — независимо от того, кто из игроков вошёл/вышел.
local function startRound(instance)
  for _, playerId in ipairs(instance.players) do
    Open77.routingBuckets.setPlayer(CW.pid(playerId), instance.bucket)
    Open77.routingBuckets.setPopulationEnabled(instance.bucket, false)
    Open77.routingBuckets.setLockdownMode(instance.bucket, "relaxed")
  end
  instance.state = "ROUND"
  instance.score = { arasaka = 0, militech = 0, kangtao = 0 }
  instance.zone = pickZone(Config.zone)      -- точка ротации полигона (конфиг зоны)
  instance.hotZone = shrink(instance.zone,Config.zone.hotZoneRadius)
end

-- Поздний вход: игрок принял заявку в баре, выбрал корпорацию и сам
-- доехал до респ полигона. По прибытии занимает слот бота; вышедшего
-- игрока замещает бот — фронт не пустеет.
local function onArrivedAtRespawn(playerId, faction)
  if not matchRunning() then return end
  releaseBotSlot(faction)            -- бот уступает слот опоздавшему
  enqueueSpawn(CW.pid(playerId), faction, {
    protection = Config.match.spawnProtection,
  })
end

local function activeInstances() return {} end

-- Тик контроля (30 секунд): доминирующая корпорация получает очки;
-- в очаге игрок весит x2; позиция выводится из реплицированного
-- состояния сервера (не спрашивается у клиента), с grace-окном.
CreateThread(function()
  while true do
    Wait(Config.match.tickSeconds * 1000)
    for _, instance in pairs(activeInstances()) do
      if instance.state == "ROUND" then
        local counts = countPlayersInZone(instance)  -- очаг: вес x2
        local leader = leadingFaction(counts)
        if leader then
          instance.score[leader] = instance.score[leader] + 1
          pushHudUpdate(instance)                    -- WebUI: счёт и таймер
          if instance.score[leader] >= Config.match.scoreTarget then
            finishMatch(instance, leader)            -- 300 очков: выплаты, XP, ELO
          end
        end
        maybeRotateZone(instance)   -- ротация зоны каждые zoneShiftSeconds
        if instance.elapsed >= Config.match.timeLimit then
          finishMatch(instance, leadingFactionTotal(instance)) -- 2,5 часа
        end
      end
    end
  end
end)

-- TODO (Фаза 1):
--   * события подключения/отключения: спавн в одном из баров (Config.bars),
--     слот вышедшего замещается ботом;
--   * заявка в баре: интент «хочу матч за корпорацию X» → окно дороги
--     (Config.travel.window) → onArrivedAtRespawn;
--   * телепорт-страховка при застревании в пути.
--
-- TODO (Фаза 2):
--   * pickZone/shrink/maybeRotateZone — по rotationPoints полигона;
--   * countPlayersInZone — world queries по позиции + вес очага;
--   * релейные вышки: удержание копит фрагменты кода, собранный код
--     смещает очаг к вышке на 60 секунд;
--   * боты играют ту же формулу (лестница масштабов 12 → 30 → 60).
--
-- TODO (Фаза 3 — экономика): finishMatch считает
--   * вход в зону 250 / присутствие 160 за тик 30 с (в очаге x2);
--   * реанимация 300 / доставка 200 / подавление 150;
--   * бонус места 1000/700/400; возврат 0.9x стоимости кита при гибели;
--   * легендарность + классы (двухъярусная прогрессия, см. config);
--   * всё через единый транзакционный модуль с логом в SQLite.
--
-- TODO (Фаза 4 — полигон и техника):
--   * NCWE-структуры полигона и вариативные модули раскладки;
--   * аренда машин/БТР у корпорации (паритет статов);
--   * нагрузочный тест «100 слотов + 60 ботов + техника + зрители».
