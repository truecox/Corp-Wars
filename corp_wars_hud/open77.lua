-- corp_wars_hud/open77.lua
resource "corp_wars_hud"
version "0.1.0"
auto_start true

client_script "client/main.lua"   -- ← без этого ресурс не стартует

web_ui_page "web/index.html"
web_files   { "web/**" }

permissions { "network.events" }