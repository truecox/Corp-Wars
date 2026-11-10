-- Corp Wars — серверная логика

local Config = require('@corp_wars/shared/config')

-- Поддержка команд из консоли / терминала
RegisterCommand('cw.test', function(source, args, rawCommand)
    print('[corp_wars] Команда cw.test вызвана игроком: ' .. tostring(source))
    if source > 0 then
        TriggerClientEvent('corp_wars:notify', source, 'Сервер Corp Wars отвечает!', 'success')
    end
end, false)

-- Событие при подключении игрока
AddEventHandler('onPlayerConnecting', function(playerId, setKickReason, deferrals)
    deferrals.defer()
    Citizen.Wait(0)
    deferrals.done()
end)

-- Экспорт для других ресурсов
function GetPlayerMoney(playerId)
    -- Заглушка: здесь будет запрос к БД
    return Config.StartMoney
end

function SetPlayerJob(playerId, job)
    print(string.format('[corp_wars] Игроку %s установлена работа: %s', tostring(playerId), tostring(job)))
end

function GetCorporationRank(playerId)
    return 1
end

print('[corp_wars] Серверный ресурс загружен. Версия: 1.0.0')