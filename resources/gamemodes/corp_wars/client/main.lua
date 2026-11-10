-- Corp Wars — клиентская логика (скачивается игрокам)

local Config = require('@corp_wars/shared/config')

-- Уведомления от сервера
RegisterNetEvent('corp_wars:notify', function(message, type)
    type = type or 'info'
    print(string.format('[corp_wars] %s: %s', type, message))
    -- Здесь можно вызвать UI-уведомление (NUI / WebUI)
end)

-- При загрузке ресурса на клиенте
AddEventHandler('onClientResourceStart', function(resourceName)
    if resourceName == GetCurrentResourceName() then
        print('[corp_wars] Клиентский ресурс загружен. Версия: 1.0.0')
        TriggerServerEvent('corp_wars:playerReady')
    end
end)

-- Пример экспорта (доступно другим клиентским ресурсам)
function GetLocalPlayerMoney()
    return Config.StartMoney
end

exports { 'GetLocalPlayerMoney' }