# Corp Wars — заготовка OPEN//77 сервера (Cyberpunk 2077)

Минимальная, готовая к развёртыванию заготовка dedicated-сервера по документации https://open2077.net/create.

## Что внутри

| Файл / папка | Назначение |
|--------------|------------|
| `server.jsonc` | Основная конфигурация сервера (имя, порт, лицензия, ресурсы, БД) |
| `.env.example` | Пример переменных окружения (SECRETS) |
| `start.sh` | Скрипт запуска под Linux (systemd / ручной запуск) |
| `start.ps1` | Скрипт запуска под Windows (PowerShell) |
| `resources/gamemodes/corp_wars/` | Пример собственного игрового режима (Lua) |
| `docker-compose.yml` | Опциональный запуск через Docker (сервер + MariaDB) |
| `sql/init.sql` | Инициализация базы данных |

## Быстрый старт (Linux)

```bash
# 1. Распакуйте официальный сервер OPEN//77 в эту папку
#    (скачать: https://open2077.net/host, проверить SHA-256)

# 2. Скопируйте пример переменных
cp .env.example .env
# отредактируйте .env — впишите OP77_LICENSE_KEY и пароль БД

# 3. Запустите сервер
chmod +x start.sh
./start.sh
```

После первого запуска в браузере откроется мастер первичной настройки (если `server.jsonc` отсутствует или запущен с `--setup`).

## Конфигурация

Отредактируйте `server.jsonc`:

- `identity.name` — имя сервера в листинге
- `network.publicEndpoint` — внешний адрес:порт (например `play.example.com:11778`)
- `masterServer.licenseKey` — лучше оставьте `null` и укажите ключ в `.env` (`OP77_LICENSE_KEY`)
- `resources.load` — список загружаемых ресурсов (`corp_wars` уже добавлен)

## Ресурс `corp_wars`

Пример минимального игрового режима с:
- серверным скриптом (`server/main.lua`)
- клиентским скриптом (`client/main.lua`)
- общим конфигом (`shared/config.lua`)
- регистрацией команды `/cw.test`

Чтобы активировать, убедитесь, что `"corp_wars"` присутствует в `resources.load` в `server.jsonc`, затем в консоли сервера или Warden выполните:

```
refresh
ensure corp_wars
```

## Деплой

### systemd (Linux)
Создайте `/etc/systemd/system/corpwars.service`:

```ini
[Unit]
Description=Corp Wars OPEN//77 Server
After=network.target mariadb.service

[Service]
Type=simple
WorkingDirectory=/opt/corpwars
ExecStart=/opt/corpwars/start.sh
Restart=on-failure
EnvironmentFile=/opt/corpwars/.env

[Install]
WantedBy=multi-user.target
```

### Docker
```bash
docker compose up -d
```

## Порты

| Сервис | Порт | Протокол | Назначение |
|--------|------|----------|------------|
| Игра | 11778 | UDP | Клиенты подключаются |
| Ресурсы (скачивание) | 11779 | TCP | Отдача контента игрокам |
| Warden (админка) | 11780 | TCP | Локально, через туннель/прокси |

## Безопасность

- Никогда не коммитьте `.env` с реальными ключами в Git.
- Порт MariaDB (3306) не открывайте во внешнюю сеть.
- Warden (11780) открывайте только через SSH-туннель, VPN или авторизованный reverse-proxy.
- Регулярно делайте бэкап базы данных и папки `resources/`.

## Ссылки

- Документация сервера: https://open2077.net/docs/host-a-server
- Ресурсы (Lua API): https://open2077.net/docs/server-resources
- Лицензирование: https://open2077.net/docs/server-licensing
- Загрузка сервера: https://open2077.net/host