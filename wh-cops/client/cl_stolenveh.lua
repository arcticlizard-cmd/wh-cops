-- Vehicle stolen status tracking based on hotwiring
local hotwiredVehicles = {}
local checkCooldown = 1500
local ReportingSystem = nil
local NotifyUtils = nil

-- Fallback logging utilities to prevent nil errors
local safeNotify = {
    DebugLog = function(module, message) if Config and Config.Debug then print("[" .. module .. "] " .. message) end end,
    ErrorLog = function(module, message) print("ERROR: [" .. module .. "] " .. message) end,
    WarnLog = function(module, message) print("WARNING: [" .. module .. "] " .. message) end,
    Notify = function(...) end
}

-- Initialize utilities and systems
Citizen.CreateThread(function()
    Citizen.Wait(2000)
    
    -- Get NotifyUtils
    NotifyUtils = exports["wh-cops"]:GetNotifyUtils()
    if not NotifyUtils then
        print("ERROR: NotifyUtils not available in cl_stolenveh.lua")
    end
    
    -- Get ReportingSystem
    ReportingSystem = exports["wh-cops"]:GetReportingSystem()
    if not ReportingSystem then
        if NotifyUtils then
            NotifyUtils.ErrorLog("StolenVehicle", "ReportingSystem not available")
        else
            safeNotify.ErrorLog("StolenVehicle", "ReportingSystem not available")
        end
        return
    end
    
    if NotifyUtils then
        NotifyUtils.DebugLog("StolenVehicle", "Detection system initialized with ReportingSystem")
    elseif Config.Debug then
        print("Stolen vehicle detection system initialized with ReportingSystem")
    end
end)

-- Function to check if a vehicle is stolen (has been hotwired)
local function isVehicleStolen(vehicle)
    if not DoesEntityExist(vehicle) then return false end
    local plate = GetVehicleNumberPlateText(vehicle)
    if not plate then return false end
    plate = string.gsub(plate, " ", "")
    return hotwiredVehicles[plate] == true
end

-- Export function to mark a vehicle as hotwired/stolen with percentage chance
exports('MarkVehicleStolen', function(vehicle)
    if not DoesEntityExist(vehicle) then return false end
    local plate = GetVehicleNumberPlateText(vehicle)
    if not plate then return false end
    plate = string.gsub(plate, " ", "")
    local stolenChance = Config.stolenVehicle.chance or 60
    local randNum = math.random(1, 100)
    local isStolen = (randNum <= stolenChance)
    
    if NotifyUtils then
        NotifyUtils.DebugLog("StolenVehicle", "Stolen chance check - Random number: " .. randNum .. 
            ", Threshold: " .. stolenChance .. ", Result: " .. tostring(isStolen))
    elseif Config.Debug then
        print("Stolen chance check - Random number: " .. randNum .. ", Threshold: " .. 
            stolenChance .. ", Result: " .. tostring(isStolen))
    end
    
    if isStolen then
        hotwiredVehicles[plate] = true 
        if NotifyUtils then
            NotifyUtils.DebugLog("StolenVehicle", "Vehicle marked as stolen: " .. plate .. 
                " (Chance: " .. stolenChance .. "%)")
        elseif Config.Debug then
            print("Vehicle marked as stolen: " .. plate .. " (Chance: " .. stolenChance .. "%)")
        end
        return true
    else
        if NotifyUtils then
            NotifyUtils.DebugLog("StolenVehicle", "Vehicle NOT marked as stolen due to chance: " .. 
                plate .. " (Chance: " .. stolenChance .. "%)")
        elseif Config.Debug then
            print("Vehicle NOT marked as stolen due to chance: " .. plate .. " (Chance: " .. stolenChance .. "%)")
        end
        return false
    end
end)

Citizen.CreateThread(function()
    Citizen.Wait(3000)
    if not ReportingSystem then
        if NotifyUtils then
            NotifyUtils.ErrorLog("StolenVehicle", "Reporting system not available for detection")
        else
            safeNotify.ErrorLog("StolenVehicle", "Reporting system not available for detection")
        end
        return
    end
    
    while true do
        local sleep = 1000
        local playerPed = PlayerPedId()
        if ReportingSystem and ReportingSystem.IsPlayerWanted() then
            Citizen.Wait(3000)
        else
            if IsPedInAnyVehicle(playerPed, false) then
                local vehicle = GetVehiclePedIsIn(playerPed, false)
                if DoesEntityExist(vehicle) and GetPedInVehicleSeat(vehicle, -1) == playerPed and isVehicleStolen(vehicle) then
                    sleep = checkCooldown
                    local vehicleSpeed = GetEntitySpeed(vehicle) * 3.6
                    local detectionRange = 35.0         
                    if vehicleSpeed > 80 then
                        detectionRange = 30.0
                    elseif vehicleSpeed < 15 then
                        detectionRange = 35.0
                    end
                    local playerCoords = GetEntityCoords(playerPed)
                    local officersNearby = ReportingSystem.AreOfficersInProximity(playerCoords, 50.0)
                    
                    if officersNearby then
                        if NotifyUtils then
                            NotifyUtils.DebugLog("StolenVehicle", "Officers in proximity")
                        elseif Config.Debug and officersNearby then
                            print("Stolen vehicle - Officers in proximity")
                        end
                        
                        local wasReported = ReportingSystem.ReportVisibleCrime('stolenVehicle', detectionRange, 15000)
                        if wasReported then
                            if NotifyUtils then
                                NotifyUtils.DebugLog("StolenVehicle", "Visually detected by police")
                            elseif Config.Debug then
                                print("Stolen vehicle visually detected by police")
                            end
                            sleep = 15000
                        end
                    end
                end
            end
            Citizen.Wait(sleep)
        end
    end
end)

AddEventHandler('QBCore:Client:OnPlayerLoaded', function()
    hotwiredVehicles = {}
    if NotifyUtils then
        NotifyUtils.DebugLog("StolenVehicle", "Reset hotwired vehicles on player load")
    else
        safeNotify.DebugLog("StolenVehicle", "Reset hotwired vehicles on player load")
    end
end)

AddEventHandler('onResourceStop', function(resourceName)
    if (GetCurrentResourceName() ~= resourceName) then return end
    hotwiredVehicles = {}
    if NotifyUtils then
        NotifyUtils.DebugLog("StolenVehicle", "Reset hotwired vehicles on resource stop")
    else
        safeNotify.DebugLog("StolenVehicle", "Reset hotwired vehicles on resource stop")
    end
end)