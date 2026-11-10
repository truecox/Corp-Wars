resource "corp_wars"
version "1.0.0"
auto_start true

shared_script "shared/config.lua"
server_script "server/main.lua"
client_script "client/main.lua"

web_ui_page "web/index.html"
web_files { "web/**" }
files { "assets/blips/*.png", "assets/audio/*.wav" }

permissions { "database.access", "network.events", "runtime.commands" }

exports { "GetPlayerMoney", "SetPlayerJob", "GetCorporationRank" }
server_exports { "AddSocietyMoney", "GetSocietyAccount" }
