-- CORP WARS · тесты ядра правил. Запуск из корня проекта:
--   lua54 tests/test_rules.lua
-- Все тесты зелёные → ядро доказано, можно вклеивать в match.lua.

local Rules = dofile("shared/rules.lua")

-- Тестовый конфиг (минимальный, только нужные поля)
local config = {
  factions = {
    { id = "arasaka" },
    { id = "militech" },
    { id = "kangtao" },
  },
  match = {
    maxHumanDiff     = 2,
    tickSeconds      = 30,
    maxTicks         = 300,
    scoreTarget      = 300,
    pointsPerTick    = 1,
    contestedNoScore = true,
    timeLimit        = 9000,
  },
  bots = {
    perTeam = 20,
  },
}

local passed = 0
local failed = 0

local function assert_eq(actual, expected, msg)
  if actual == expected then
    passed = passed + 1
  else
    failed = failed + 1
    print("FAIL: " .. msg .. " (expected " .. tostring(expected) .. ", got " .. tostring(actual) .. ")")
  end
end

-- ------------------------------------------------------------------
print("=== Баланс живых людей (Ф1.2.2) ===")
-- ------------------------------------------------------------------

-- 2/1/1 → заход в команду с 2 → 3/1/1, разница 2 → можно
assert_eq(Rules.canJoinTeam("arasaka", { arasaka = 2, militech = 1, kangtao = 1 }, config), true,
  "2/1/1 → 3/1/1 допустимо")

-- 3/1/1 → заход в команду с 3 → 4/1/1, разница 3 → нельзя
assert_eq(Rules.canJoinTeam("arasaka", { arasaka = 3, militech = 1, kangtao = 1 }, config), false,
  "3/1/1 → 4/1/1 недопустимо")

-- 3/1/1 → заход в команду с 1 → 3/2/1, разница 2 → можно
assert_eq(Rules.canJoinTeam("militech", { arasaka = 3, militech = 1, kangtao = 1 }, config), true,
  "3/1/1 → 3/2/1 допустимо")

-- 0/0/0 → заход в любую → 1/0/0, разница 1 → можно
assert_eq(Rules.canJoinTeam("arasaka", { arasaka = 0, militech = 0, kangtao = 0 }, config), true,
  "0/0/0 → 1/0/0 допустимо")

-- ------------------------------------------------------------------
print("=== Боты (Ф1.2.3) ===")
-- ------------------------------------------------------------------

assert_eq(Rules.botsTarget(0, config), 20, "0 живых → 20 ботов")
assert_eq(Rules.botsTarget(5, config), 15, "5 живых → 15 ботов")
assert_eq(Rules.botsTarget(20, config), 0, "20 живых → 0 ботов")
assert_eq(Rules.botsTarget(25, config), 0, "25 живых → 0 ботов")

-- ------------------------------------------------------------------
print("=== Очки за тик (Ф1.1.3) ===")
-- ------------------------------------------------------------------

-- Одна сторона в зоне
assert_eq(Rules.tickScore({ arasaka = 3, militech = 0, kangtao = 0 }, config), "arasaka",
  "Одна сторона → она получает очко")

-- Две стороны в зоне (спор)
assert_eq(Rules.tickScore({ arasaka = 2, militech = 2, kangtao = 0 }, config), nil,
  "Спор → никто не получает")

-- Пустая зона
assert_eq(Rules.tickScore({ arasaka = 0, militech = 0, kangtao = 0 }, config), nil,
  "Пустая зона → никто не получает")

-- Три стороны, одна лидирует
assert_eq(Rules.tickScore({ arasaka = 5, militech = 2, kangtao = 1 }, config), "arasaka",
  "Лидер получает очко")

-- ------------------------------------------------------------------
print("=== Исход матча (Ф1.1.4) ===")
-- ------------------------------------------------------------------

-- Досрочная победа
local result = Rules.resolveMatch({ arasaka = 300, militech = 150, kangtao = 100 }, config, 5000)
assert_eq(result.winner, "arasaka", "Досрочная победа по очкам")
assert_eq(result.reason, "score", "Причина: очки")

-- Лимит времени, лидер
result = Rules.resolveMatch({ arasaka = 200, militech = 150, kangtao = 100 }, config, 9000)
assert_eq(result.winner, "arasaka", "Победа по времени")
assert_eq(result.reason, "time", "Причина: время")

-- Лимит времени, ничья
result = Rules.resolveMatch({ arasaka = 200, militech = 200, kangtao = 100 }, config, 9000)
assert_eq(result.winner, nil, "Ничья по времени")
assert_eq(result.reason, "time_tie", "Причина: ничья")

-- Матч продолжается
result = Rules.resolveMatch({ arasaka = 100, militech = 80, kangtao = 60 }, config, 3000)
assert_eq(result.winner, nil, "Матч продолжается")
assert_eq(result.reason, "continue", "Причина: продолжение")

-- ------------------------------------------------------------------
print("=== Производные значения ===")
-- ------------------------------------------------------------------

assert_eq(Rules.matchDuration(config), 9000, "30 * 300 = 9000 секунд")

-- ------------------------------------------------------------------
print("")
print(string.format("Пройдено: %d, Провалено: %d", passed, failed))
if failed > 0 then
  os.exit(1)
else
  print("Все тесты зелёные ✓")
  os.exit(0)
end