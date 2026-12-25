local originalWheelType
local originalMod
local originalRearWheel
local originalCustomTires, originalCustomRearTires
local lastIndex = 1
local WheelType = require('client.enums.WheelType')
local VehicleClass = require('client.enums.VehicleClass')
local config = require 'config.client'
local sharedConfig = require 'config.shared'

---@param wheelType WheelType
local function isWheelTypeAllowed(wheelType)
    local class = GetVehicleClass(vehicle)
    if class == VehicleClass.Cycles then return false end

    if class == VehicleClass.Motorcycles then
        if wheelType == WheelType.Bike then
            return true
        end
        return false
    end

    if class == VehicleClass.OpenWheels then
        if wheelType == WheelType.OpenWheel then
            return true
        end
        return false
    end
    return true
end

local function restoreWheels()
    SetVehicleWheelType(vehicle, originalWheelType)
    SetVehicleMod(vehicle, 23, originalMod, originalCustomTires)
    SetVehicleMod(vehicle, 24, originalRearWheel, originalCustomRearTires)
end

local function wheels()
    local options = {}
    local class = GetVehicleClass(vehicle)
    -- The only type of these classes stays even if the game refuses it, an empty menu can't be opened
    local hasOneType = class == VehicleClass.Motorcycles or class == VehicleClass.OpenWheels

    originalWheelType = GetVehicleWheelType(vehicle)
    originalMod = GetVehicleMod(vehicle, 23)
    originalRearWheel = GetVehicleMod(vehicle, 24)
    originalCustomTires = GetVehicleModVariation(vehicle, 23)
    originalCustomRearTires = GetVehicleModVariation(vehicle, 24)

    for _, category in ipairs(config.wheels) do
        if not isWheelTypeAllowed(category.id) then goto continue end
        SetVehicleWheelType(vehicle, category.id)
        local fittedType = GetVehicleWheelType(vehicle)
        -- The game refuses types the vehicle can't have, such as motorcycle wheels on a car
        if not hasOneType and fittedType ~= category.id then goto continue end

        local modCount = GetNumVehicleMods(vehicle, 23)
        local labels = {}
        for j = 1, modCount do
            labels[j] = GetLabelText(GetModTextLabel(vehicle, 23, j - 1))
        end

        options[#options + 1] = {
            id = fittedType,
            label = category.label,
            description = ('%s%s'):format(config.currency, sharedConfig.prices['cosmetic']),
            values = labels,
            close = true,
            set = function(wheelType, index)
                SetVehicleWheelType(vehicle, wheelType)
                SetVehicleMod(vehicle, 23, index - 1, false)
            end,
            defaultIndex = originalWheelType == fittedType and originalMod + 1 or 1
        }

        -- Three-wheelers such as the Chimera are in this class too, but have no rear wheel of their own
        if class == VehicleClass.Motorcycles and IsThisModelABike(GetEntityModel(vehicle)) then
            options[#options + 1] = {
                id = 'rear',
                label = locale('menus.wheels.bikeRear'),
                values = labels,
                close = true,
                set = function(_, index)
                    SetVehicleWheelType(vehicle, 6)
                    SetVehicleMod(vehicle, 24, index - 1, false)
                end,
                defaultIndex = originalWheelType == 6 and originalRearWheel + 1 or 1,
            }
        end

        ::continue::
    end

    -- Switching to a type with fewer wheels resets the wheel number
    restoreWheels()

    table.sort(options, function(a, b)
        if a.id == 'rear' then return false end
        return a.label < b.label
    end)

    return options
end

local menu = {
    id = 'customs-wheels',
    canClose = true,
    disableInput = false,
    title = locale('menus.wheels.title'),
    position = 'top-left',
    options = {}
}

local function onSubmit(selected, scrollIndex)
    local option = menu.options[selected]
    local label = option.values[scrollIndex]
    option.set(option.id, scrollIndex)
    local duplicate
    if option.id == 'rear' then
        duplicate = scrollIndex - 1 == originalRearWheel
    else
        duplicate = option.id == originalWheelType and scrollIndex - 1 == originalMod
    end

    if option.id == 6 then
        SetVehicleMod(vehicle, 24, originalRearWheel, originalCustomRearTires)
    elseif option.id == 'rear' then
        SetVehicleMod(vehicle, 23, originalMod, originalCustomTires)
    end

    local success = InstallMod(duplicate, 'cosmetic', {
        description = locale('menus.wheels.installed', option.label, label),
    })

    if not success then restoreWheels() end

    lib.setMenuOptions(menu.id, wheels())
    lib.showMenu(menu.id, lastIndex)
end

menu.onSideScroll = function(selected, scrollIndex)
    PlaySoundFrontend(-1, 'NAV_UP_DOWN', 'HUD_FRONTEND_DEFAULT_SOUNDSET', true)
    local option = menu.options[selected]
    option.set(option.id, scrollIndex)
end

menu.onSelected = function(selected)
    PlaySoundFrontend(-1, 'NAV_UP_DOWN', 'HUD_FRONTEND_DEFAULT_SOUNDSET', true)
    lastIndex = selected
end

menu.onClose = function()
    restoreWheels()
    lib.showMenu('customs-parts', partsLastIndex)
end

return function()
    menu.options = wheels()
    lib.registerMenu(menu, onSubmit)
    return menu.id
end