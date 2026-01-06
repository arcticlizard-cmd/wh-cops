local ReportingSystem = {}
local officersInProximity = false
local lastProximityCheck = 0
local proximityCheckCooldown = 3000
local reportCooldowns = {}
local NotifyUtils = nil

-- Fallback logging utilities to prevent nil errors
local safeNotify = {
    DebugLog = function(module, message) if Config and Config.Debug then print("[" .. module .. "] " .. message) end end,
    ErrorLog = function(module, message) print("ERROR: [" .. module .. "] " .. message) end,
    WarnLog = function(module, message) print("WARNING: [" .. module .. "] " .. message) end,
    Notify = function(...) end
}

-- Initialize notification utilities
Citizen.CreateThread(function()
    Citizen.Wait(1000) -- Wait for resource to fully initialize
    NotifyUtils = exports["wh-cops"]:GetNotifyUtils()
    
    if not NotifyUtils then
        print("ERROR: NotifyUtils not available in reporting.lua")
    else
        NotifyUtils.DebugLog("ReportingSystem", "NotifyUtils loaded successfully")
    end
end)

-- Check if any officers are within larger proximity (performance optimization)
function ReportingSystem.AreOfficersInProximity(playerCoords, largeProximityRange)
    local range = largeProximityRange or 100.0
    local nearbyPeds = GetGamePool('CPed')
    for i = 1, #nearbyPeds do
        local ped = nearbyPeds[i]
        if DoesEntityExist(ped) and GetPedType(ped) == 6 then
            local distance = #(GetEntityCoords(ped) - playerCoords)
            if distance < range then
                return true
            end
        end
    end
    return false
end

-- Check if player is wanted
function ReportingSystem.IsPlayerWanted()
    local playerId = PlayerId()
    local currentWanted = GetPlayerWantedLevel(playerId)
    return currentWanted > 0
end

-- Check if a police officer can see the player
function ReportingSystem.CanOfficerSeePlayer(officerPed, playerPed, maxDistance)
    local detectDist = maxDistance or 20.0
    local playerCoords = GetEntityCoords(playerPed)
    local officerCoords = GetEntityCoords(officerPed)
    local distance = #(playerCoords - officerCoords)
    if distance > detectDist then
        return false
    end
    local hasLineOfSight = HasEntityClearLosToEntity(officerPed, playerPed, 17)
    
    if hasLineOfSight then
        if NotifyUtils then
            NotifyUtils.DebugLog("ReportingSystem", "Officer CAN see player at distance: " .. distance .. " meters")
        elseif Config.Debug then
            print("Officer CAN see player at distance: " .. distance .. " meters")
        end
    end
    
    return hasLineOfSight
end

-- Update proximity status
function ReportingSystem.UpdateProximityStatus(forceUpdate)
    local currentTime = GetGameTimer()
    if forceUpdate or (currentTime - lastProximityCheck > proximityCheckCooldown) then
        lastProximityCheck = currentTime
        local playerCoords = GetEntityCoords(PlayerPedId())
        officersInProximity = ReportingSystem.AreOfficersInProximity(playerCoords)
        
        if NotifyUtils then
            NotifyUtils.DebugLog("ReportingSystem", "Officers in large proximity check: " .. tostring(officersInProximity))
        elseif Config.Debug then
            print("Officers in large proximity check: " .. tostring(officersInProximity))
        end
    end
    return officersInProximity
end

-- Check if sufficient time has passed since last report of this crime type
function ReportingSystem.CanReportCrime(crimeType, cooldownTime)
    local cooldown = cooldownTime or 5000
    local currentTime = GetGameTimer()
    local lastTime = reportCooldowns[crimeType] or 0
    if (currentTime - lastTime) > cooldown then
        reportCooldowns[crimeType] = currentTime
        return true
    end
    return false
end

-- Get nearby officers within detection range
function ReportingSystem.GetNearbyOfficers(maxDistance, maxOfficers)
    local playerPed = PlayerPedId()
    local playerCoords = GetEntityCoords(playerPed)
    local range = maxDistance or 25.0
    local officers = {}
    if not officersInProximity then
        return officers
    end
    local nearbyPeds = GetGamePool('CPed')
    for i = 1, #nearbyPeds do
        local ped = nearbyPeds[i]
        if DoesEntityExist(ped) and GetPedType(ped) == 6 then
            local distance = #(GetEntityCoords(ped) - playerCoords)
            if distance < range then
                table.insert(officers, {ped = ped, distance = distance})
            end
        end
    end
    table.sort(officers, function(a, b) return a.distance < b.distance end)
    if maxOfficers and #officers > maxOfficers then
        while #officers > maxOfficers do
            table.remove(officers)
        end
    end
    return officers
end

-- Report a crime if it can be seen by officers
function ReportingSystem.ReportVisibleCrime(crimeType, detectionRange, cooldownTime)
    if ReportingSystem.IsPlayerWanted() then 
        return false 
    end
    if not ReportingSystem.UpdateProximityStatus() then
        return false
    end
    if not ReportingSystem.CanReportCrime(crimeType, cooldownTime) then
        return false
    end
    local range = detectionRange or 20.0
    local playerPed = PlayerPedId()
    local officers = ReportingSystem.GetNearbyOfficers(range)
    for _, officer in ipairs(officers) do
        if ReportingSystem.CanOfficerSeePlayer(officer.ped, playerPed, range) then
            TriggerServerEvent('wh-cops:client:crimeReported', crimeType)
            
            if NotifyUtils then
                NotifyUtils.DebugLog("ReportingSystem", "Crime '" .. crimeType .. "' visually detected by police")
            elseif Config.Debug then
                print("Crime '" .. crimeType .. "' visually detected by police")
            end
            
            return true
        end
    end
    return false
end

-- Clear all tracking data
function ReportingSystem.Reset()
    officersInProximity = false
    lastProximityCheck = 0
    reportCooldowns = {}
    
    if NotifyUtils then
        NotifyUtils.DebugLog("ReportingSystem", "Reset all tracking data")
    else
        safeNotify.DebugLog("ReportingSystem", "Reset all tracking data")
    end
end

-- Handle resource stop
AddEventHandler('onResourceStop', function(resourceName)
    if (GetCurrentResourceName() ~= resourceName) then return end
    ReportingSystem.Reset()
end)

-- Handle player load
RegisterNetEvent('QBCore:Client:OnPlayerLoaded', function()
    ReportingSystem.Reset()
end)

return ReportingSystem