if not lib then
    print("ox_lib not loaded - WH-Cops will not function correctly")
    return
end

-- Load NotifyUtils immediately
local NotifyUtils = LoadResourceFile(GetCurrentResourceName(), 'utils/utils_notify.lua')
if NotifyUtils then
    NotifyUtils = load(NotifyUtils)()
    if NotifyUtils then
        NotifyUtils.DebugLog("Main", "NotifyUtils loaded successfully")
    end
end

-- Make NotifyUtils available as export immediately
exports('GetNotifyUtils', function()
    return NotifyUtils
end)

Citizen.CreateThread(function()
    while true do
        -- Hide police blips on minimap
        SetPoliceRadarBlips(false)

        SetMinimapHasBeatenPathInArea(-10000.0, -10000.0, 10000.0, 10000.0, false)
        
        Citizen.Wait(1000) -- Only needs to be checked periodically
    end
end)

-- Initialize game settings
Citizen.CreateThread(function()
    SetMaxWantedLevel(5)
    SetDispatchCopsForPlayer(PlayerId(), true)
    SetCreateRandomCops(true)
    SetCreateRandomCopsNotOnScenarios(true)
    SetCreateRandomCopsOnScenarios(true)
    SetGarbageTrucks(true)
    SetRandomBoats(true)
    SetRandomTrains(true)
    for i = 1, 15 do
        EnableDispatchService(i, true)
    end
    NotifyUtils.DebugLog("Main", "WH-Cops: Enabled")
    local reportingFile = LoadResourceFile(GetCurrentResourceName(), 'client/reporting.lua')
    if reportingFile then
        ReportingSystem = load(reportingFile)()
        NotifyUtils.DebugLog("Main", "ReportingSystem loaded successfully")
    else
        NotifyUtils.ErrorLog("Main", "ReportingSystem failed to load - crime detection will not work!")
    end
end)

local function markNearbyPoliceAsMissionEntities()
    local playerCoords = GetEntityCoords(PlayerPedId())
    local markedEntities = {}
    local markedCount = 0
    
    -- Process peds
    for _, ped in ipairs(GetGamePool('CPed')) do
        if DoesEntityExist(ped) and not IsPedAPlayer(ped) and 
          (GetPedType(ped) == 6 or IsModelInPolicePedList(ped)) and
          #(GetEntityCoords(ped) - playerCoords) < 150.0 then
            -- Mark ped
            SetEntityAsMissionEntity(ped, true, true)
            table.insert(markedEntities, ped)
            markedCount = markedCount + 1
            
            -- Mark vehicle if ped is in one
            if IsPedInAnyVehicle(ped, false) then
                local vehicle = GetVehiclePedIsIn(ped, false)
                if DoesEntityExist(vehicle) then
                    SetEntityAsMissionEntity(vehicle, true, true)
                    table.insert(markedEntities, vehicle)
                    markedCount = markedCount + 1
                end
            end
        end
    end
    
    -- Process vehicles
    for _, vehicle in ipairs(GetGamePool('CVehicle')) do
        if DoesEntityExist(vehicle) and IsVehicleInPoliceList(vehicle) and
          #(GetEntityCoords(vehicle) - playerCoords) < 150.0 then
            SetEntityAsMissionEntity(vehicle, true, true)
            table.insert(markedEntities, vehicle)
            markedCount = markedCount + 1
        end
    end
    
    NotifyUtils.DebugLog("Main", "Marked " .. markedCount .. " police entities as mission entities")
    return markedEntities
end

-- Helper functions
function IsModelInPolicePedList(ped)
    local pedModel = GetEntityModel(ped)
    for _, model in ipairs(Config.policePedModels) do
        if pedModel == GetHashKey(model) then
            return true
        end
    end
    return false
end

function IsVehicleInPoliceList(vehicle)
    for _, model in ipairs(Config.policeVehicles) do
        if IsVehicleModel(vehicle, GetHashKey(model)) then
            return true
        end
    end
    return false
end

-- Function to release mission entity flags
local function releaseEntityFlags(entities)
    local releasedCount = 0
    local arrestedOfficers = {}
    local success, arrestInProgress = pcall(function() return exports["wh-cops"]:IsArrestInProgress() end)
    if success and arrestInProgress then
        local success2, officers = pcall(function() return exports["wh-cops"]:GetArrestingOfficers() end)
        if success2 and officers then
            arrestedOfficers = officers
            if NotifyUtils then
                NotifyUtils.DebugLog("Main", "Found " .. #arrestedOfficers .. " officers involved in arrest")
            elseif Config.Debug then
                print("Found " .. #arrestedOfficers .. " officers involved in arrest")
            end
        end
    end
    local function isOfficerInvolvedInArrest(ped)
        if not arrestInProgress or not DoesEntityExist(ped) then return false end
        for _, officerId in ipairs(arrestedOfficers) do
            if ped == officerId then return true end
        end
        return false
    end
    for _, entity in ipairs(entities) do
        if DoesEntityExist(entity) then
            if IsEntityAPed(entity) and isOfficerInvolvedInArrest(entity) then
                if NotifyUtils then
                    NotifyUtils.DebugLog("Main", "Skipping release of officer " .. entity .. " - involved in arrest")
                elseif Config.Debug then
                    print("Skipping release of officer " .. entity .. " - involved in arrest")
                end
            else
                if IsEntityAPed(entity) then
                    ClearPedTasks(entity)
                    SetEntityAsNoLongerNeeded(entity)
                elseif IsEntityAVehicle(entity) then
                    local maxSeats = GetVehicleMaxNumberOfPassengers(entity)
                    for seat = -1, maxSeats do
                        local ped = GetPedInVehicleSeat(entity, seat)
                        if DoesEntityExist(ped) and not IsPedAPlayer(ped) and not isOfficerInvolvedInArrest(ped) then
                            ClearPedTasks(ped)
                            SetEntityAsNoLongerNeeded(ped)
                        end
                    end
                    SetEntityAsNoLongerNeeded(entity)
                end
                SetEntityAsMissionEntity(entity, false, true)
                releasedCount = releasedCount + 1
            end
        end
    end
    if NotifyUtils then
        NotifyUtils.DebugLog("Main", "Released " .. releasedCount .. " entities from mission entity status")
    elseif Config.Debug then
        print("Released " .. releasedCount .. " entities from mission entity status")
    end
    return releasedCount
end

-- Thread to ensure dispatch stays active during player death
Citizen.CreateThread(function()
    local wasPlayerDead = false
    local markedEntities = {}
    
    while true do
        local playerId = PlayerId()
        local isPlayerDead = IsPlayerDead(playerId)
        if isPlayerDead and not wasPlayerDead then
            markedEntities = markNearbyPoliceAsMissionEntities()
            if GetPlayerWantedLevel(playerId) > 0 then
                TriggerEvent('wh-cops:client:playerKilledByPolice')
                NotifyUtils.DebugLog("Main", "Triggered BOLO update on player death with wanted level")
            end
        end
        if not isPlayerDead and wasPlayerDead then
            Citizen.SetTimeout(1000, function()
                releaseEntityFlags(markedEntities)
                markedEntities = {}
            end)
            
            NotifyUtils.DebugLog("Main", "Player revived - will release entities in 1 second")
        end
        
        wasPlayerDead = isPlayerDead
        Citizen.Wait(1000)
    end
end)

-- Keep these exports
exports('GetReportingSystem', function()
    return ReportingSystem
end)

function GetReportingSystem()
    return ReportingSystem
end

function GetNotifyUtils()
    return NotifyUtils
end

RegisterNetEvent('wh-cops:client:setWantedLevel', function(newWanted)
    SetPlayerWantedLevel(PlayerId(), newWanted, false)
    SetPlayerWantedLevelNow(PlayerId(), false)
    NotifyUtils.DebugLog("Main", "Wanted level set to: " .. newWanted .. " (via server)")
end)

exports('ReportCrime', function(crimeType)
    local crime = Config.crimeTypes[crimeType]
    if crime then
        local player = PlayerId()
        local currentWanted = GetPlayerWantedLevel(player)
        local newWanted = crime.baseWantedLevel
        
        if newWanted > currentWanted then
            SetPlayerWantedLevel(player, newWanted, false)
            SetPlayerWantedLevelNow(player, false)
            Citizen.Wait(100)
        end
    end
    TriggerServerEvent('wh-cops:client:crimeReported', crimeType)
end)

RegisterNetEvent('wh-cops:client:getWantedLevelForServer')
AddEventHandler('wh-cops:client:getWantedLevelForServer', function()
    local player = PlayerId()
    local currentWanted = GetPlayerWantedLevel(player)
    TriggerServerEvent('wh-cops:server:updateWantedLevel', currentWanted)
end)