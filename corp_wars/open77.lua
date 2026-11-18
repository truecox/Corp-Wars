-- CORP WARS · гейммод-ресурс для OPEN//77
-- Манифест в формате платформы (см. https://open2077.net/docs/server-resources.md)
-- После правок манифеста ресурс нужно перезагрузить (hot-reload или рестарт).

resource "corp_wars"
version "0.1.0"
auto_start true

dependency "open77_uikit >=1.0.0"
dependency "open77_notifications >=1.0.0"

-- числа геймплея (шарится между сервером и клиентом)
shared_script  "shared/config.lua"
shared_script  "shared/rules.lua"
shared_script  "shared/economy.lua"
shared_script  "shared/logistics.lua"
shared_script  "shared/items.lua"

-- серверная логика: авторитет матча, экономика, прогрессия
server_script  "server/main.lua"
server_script  "server/db.lua"
server_script  "server/match.lua"

-- клиентская логика: презентация, эффекты, локальный HUD-бридж
client_script  "client/main.lua"

-- WebUI (Chromium, HTML/CSS/JS вне процесса игры)
web_ui_page "web/index.html"
web_files    { "web/**" }

-- Права запрашиваются у сервера при старте ресурса.
-- Сверяй актуальный список permissions с документацией платформы (альфа меняет API)!
permissions { "network.events", "world.loot", "sqlite.access" }

-- Экспорты включим, когда появятся потребители (HUD-ресурс, админ-панель):
-- server_exports { "GetMatchState", "GetFactionOf" }
