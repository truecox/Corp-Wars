# Corp Wars — запуск OPEN//77 dedicated сервера (Windows PowerShell)

$ErrorActionPreference = 'Stop'
$SERVER_DIR = Split-Path -Parent $MyInvocation.MyCommand.Path
Set-Location $SERVER_DIR

# Подгружаем .env, если есть
if (Test-Path .env) {
    Get-Content .env | ForEach-Object {
        if ($_ -match '^([^=]+)=(.*)$') {
            $env:$matches[1] = $matches[2]
        }
    }
}

# Проверяем лицензию
if (-not $env:OP77_LICENSE_KEY) {
    Write-Warning '[!] OP77_LICENSE_KEY не установлен. Создайте .env на основе .env.example'
    exit 1
}

# Проверяем бинарник
if (-not (Test-Path './Open77.Server.exe')) {
    Write-Error '[!] Open77.Server.exe не найден. Скачайте билд с https://open2077.net/host'
    exit 1
}

# Валидация конфига
Write-Host '[*] Проверка конфигурации...'
& ./Open77.Server.exe --no-setup --config server.jsonc --check-config

# Запуск
Write-Host '[+] Запуск Corp Wars сервера...'
& ./Open77.Server.exe --no-setup --config server.jsonc --log-level info