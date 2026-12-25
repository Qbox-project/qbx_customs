lib.versionCheck('Qbox-project/qbx_customs')
local sharedConfig = require 'config.shared'

---@return number
local function getModPrice(mod, level)
    if mod == 'cosmetic' or mod == 'colors' or mod == 18 then
        return sharedConfig.prices[mod] --[[@as number]]
    else
        return sharedConfig.prices[mod][level]
    end
end

---@param source number
---@param amount number
---@return boolean
local function removeMoney(source, amount)
    local player = exports.qbx_core:GetPlayer(source)
    local cashBalance = player.Functions.GetMoney('cash')
    local bankBalance = player.Functions.GetMoney('bank')

    if cashBalance >= amount then
        player.Functions.RemoveMoney('cash', amount, locale('general.payReason'))
        return true
    elseif bankBalance >= amount then
        player.Functions.RemoveMoney('bank', amount, locale('general.payReason'))
        exports.qbx_core:Notify(source, locale('notifications.success.paid', amount), 'success')
        return true
    end

    return false
end

-- Won't charge money for mods if the player's job is in the list
lib.callback.register('qbx_customs:server:pay', function(source, mod, level)
    local zone = lib.callback.await('qbx_customs:client:zone', source)

    for i, v in ipairs(sharedConfig.zones) do
        if i == zone and v.freeMods then
            local playerJob = exports.qbx_core:GetPlayer(source)?.PlayerData?.job?.name
            for _, job in ipairs(v.freeMods) do
                if playerJob == job then
                    return true
                end
            end
        end
    end

    return removeMoney(source, getModPrice(mod, level))
end)

-- Won't charge money for repairs if the player's job is in the list
lib.callback.register('qbx_customs:server:repair', function(source, bodyHealth)
    local zone = lib.callback.await('qbx_customs:client:zone', source)

    for i, v in ipairs(sharedConfig.zones) do
        if i == zone and v.freeRepair then
            local playerJob = exports.qbx_core:GetPlayer(source)?.PlayerData?.job?.name
            for _, job in ipairs(v.freeRepair) do
                if playerJob == job then
                    return true
                end
            end
        end
    end

    local price = math.ceil(1000 - bodyHealth)
    return removeMoney(source, price)
end)

---@param vehicle number
---@return string? plate as it is stored
local function getOwnedPlate(vehicle)
    local plate = GetVehicleNumberPlateText(vehicle)
    -- Older versions of qbx_vehicles stored short plates with the spaces the game adds
    return MySQL.scalar.await('SELECT plate FROM player_vehicles WHERE plate IN (?, ?) ORDER BY CHAR_LENGTH(plate)', {qbx.string.trim(plate), plate})
end

---@param source number
---@return number? vehicle the vehicle the player sits in or left last
local function getVehicle(source)
    local ped = GetPlayerPed(source)
    local vehicle = GetVehiclePedIsIn(ped, false)
    -- On the server, true never returns the vehicle the player is still in
    if vehicle == 0 then vehicle = GetVehiclePedIsIn(ped, true) end
    return vehicle ~= 0 and vehicle or nil
end

--Copied from qb-mechanicjob
RegisterNetEvent('qbx_customs:server:saveVehicleProps', function()
    local src = source --[[@as number]]
    local vehicleProps = lib.callback.await('qbx_customs:client:vehicleProps', src)
    local vehicle = getVehicle(src)
    local plate = vehicle and qbx.getVehiclePlate(vehicle)
    if type(vehicleProps) ~= 'table' or type(vehicleProps.plate) ~= 'string' or qbx.string.trim(vehicleProps.plate) ~= plate then return end

    local ownedPlate = getOwnedPlate(vehicle)
    if ownedPlate then
        vehicleProps.model = GetEntityModel(vehicle)
        -- Applied before the plate on spawn, so another type would make every spawn of the vehicle fail
        if type(vehicleProps.extras) ~= 'table' then vehicleProps.extras = nil end
        MySQL.update.await('UPDATE player_vehicles SET mods = ? WHERE plate = ?', {json.encode(vehicleProps), ownedPlate})
    end
end)
