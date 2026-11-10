#!/usr/bin/env bash
set -euo pipefail

# ============================================================================
# Corp Wars — запуск OPEN//77 dedicated сервера (Linux)
# ============================================================================

SERVER_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SERVER_DIR"

# Подгружаем переменные окружения, если есть .env
if [[ -f .env ]]; then
  set -a
  . ./.env
  set +a
fi

# Проверяем наличие лицензионного ключа
if [[ -z "${OP77_LICENSE_KEY:-}" ]]; then
  echo "[!] OP77_LICENSE_KEY не установлен. Создайте .env на основе .env.example"
  exit 1
fi

# Проверяем, что бинарник сервера присутствует
if [[ ! -x ./Open77.Server && ! -f ./Open77.Server ]]; then
  echo "[!] Open77.Server не найден в $SERVER_DIR"
  echo "    Скачайте официальный билд с https://open2077.net/host и распакуйте сюда."
  exit 1
fi

# Валидация конфига перед запуском (опционально, можно закомментировать)
./Open77.Server --no-setup --config server.jsonc --check-config || true

# Запуск сервера
echo "[+] Запуск Corp Wars сервера..."
exec ./Open77.Server --no-setup --config server.jsonc --log-level info