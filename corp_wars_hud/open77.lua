-- CORP WARS HUD · отдельный WebUI-ресурс (магазин китов, таблицы, контракты).
-- Запускается вместе с corp_wars; тяжёлые экраны держим здесь, матч-HUD — в corp_wars.

resource "corp_wars_hud"
version "0.1.0"
auto_start true

web_ui_page "web/index.html"
web_files    { "web/**" }

permissions { "network.events" }
