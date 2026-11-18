std = "lua54"            -- если твоя версия luacheck ругается: std = "max"
max_line_length = false
exclude_files = { "**/data/**", "**/web/**", "open2077/**" }
ignore = { "212" }       -- неиспользуемые аргументы колбэков

-- наши глобалы ресурса
globals = { "CW", "CW_CONFIG", "CW_RULES", "CW_ECONOMY", CW_LOGISTICS }

-- API платформы: только читаем
read_globals = {
  "Open77", "SQLite",
  "CreateThread", "Wait", "print",
}

-- манифест — это DSL, там свои функции
files["**/open77.lua"] = {
  read_globals = {
    "resource", "version", "auto_start",
    "shared_script", "server_script", "client_script",
    "web_ui_page", "web_files", "files", "preload_mod",
    "permissions", "dependency", "exports", "server_exports",
  },
}