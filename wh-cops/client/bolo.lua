-- BOLO (Be On Look Out) system for persistent criminal tracking
local BOLO = {}
local boloLevels = {}           -- Store active BOLOs by server ID
local boloTimes = {}            -- When BOLOs were issued
local boloReasons = {}          -- Why BOLOs were issued
local boloDecayRate = 60 * 1000 -- How fast BOLO levels decay (1 level per minute)
local lastWantedLevel = 0       -- Track player's last wanted level before it was cleared
local NotifyUtils = nil
local justArrested = false
local arrestCooldown = 20000

-- QBX Medical integration
local DEATH_STATE_STATE_BAG = 'qbx_medical:deathState'
local ALIVE_STATE = 1  -- Default value for alive state

-- Initialize notification utilities
Citizen.CreateThread(function()
    Citizen.Wait(1000)
    NotifyUtils = exports["wh-cops"]:GetNotifyUtils()
    if NotifyUtils then
        NotifyUtils.DebugLog("BOLO", "System initialized")
    else
        print("ERROR: NotifyUtils not available in bolo.lua")
    end
end)

-- Check if player is in the ALIVE state
function BOLO.IsPlayerAlive()
    local state = LocalPlayer.state[DEATH_STATE_STATE_BAG]
    -- If state bag doesn't exist, fall back to basic check
    if state == nil then
        return not IsEntityDead(PlayerPedId())
    end
    return state == ALIVE_STATE
end

-- Check if player is wanted and store level if so
local function checkAndStoreWantedLevel()
    if justArrested then
        return
    end
    
    local playerId = PlayerId()
    local currentWanted = GetPlayerWantedLevel(playerId)
    
    if currentWanted > 0 and currentWanted ~= lastWantedLevel then
        lastWantedLevel = currentWanted
        if NotifyUtils then NotifyUtils.DebugLog("BOLO", "Stored wanted level " .. currentWanted) end
    elseif currentWanted == 0 and lastWantedLevel > 0 then
        -- Player evaded police, create BOLO
        local serverID = GetPlayerServerId(playerId)
        BOLO.SetBoloLevel(serverID, lastWantedLevel, "Wanted level " .. lastWantedLevel .. " before evasion")
        lastWantedLevel = 0
    end
end

-- Set a player's BOLO level
function BOLO.SetBoloLevel(serverId, level, reason)
    if justArrested and level > 0 then
        if NotifyUtils then
            NotifyUtils.DebugLog("BOLO", "Prevented BOLO from being set due to recent arrest")
        else
            print("Prevented BOLO from being set due to recent arrest")
        end
        return false
    end
    
    if level < 0 or level > 5 then level = 0 end
    
    boloLevels[serverId] = level
    boloTimes[serverId] = GetGameTimer()
    boloReasons[serverId] = reason or "Unknown"

    TriggerServerEvent('wh-cops:server:updateBoloLevel', serverId, level, reason)
    return true
end

-- Get a player's current BOLO level
function BOLO.GetBoloLevel(serverId)
    return boloLevels[serverId] or 0
end

-- Get the reason for a player's BOLO
function BOLO.GetBoloReason(serverId)
    return boloReasons[serverId] or "Unknown"
end

-- Get time remaining on BOLO (in seconds)
function BOLO.GetBoloTimeRemaining(serverId)
    if not boloTimes[serverId] or not boloLevels[serverId] or boloLevels[serverId] == 0 then
        return 0
    end
    
    local elapsed = (GetGameTimer() - boloTimes[serverId]) / 1000
    local totalDuration = (boloLevels[serverId] * 60) -- Time in seconds
    return math.max(0, totalDuration - elapsed)
end

-- Check if a player should be recognized by police based on BOLO
function BOLO.ShouldRecognizePlayer(serverId)
    -- First check if player is alive
    if not BOLO.IsPlayerAlive() then
        if NotifyUtils then
            NotifyUtils.DebugLog("BOLO", "Player not in ALIVE state, skipping BOLO recognition")
        end
        return false
    end
    
    local boloLevel = BOLO.GetBoloLevel(serverId)
    if boloLevel <= 0 then return false end
    
    -- Higher BOLO levels = better chance of recognition (20% per level)
    return math.random() < (boloLevel * 0.2)
end

-- Clear a BOLO completely
function BOLO.ClearBolo(serverId)
    if NotifyUtils then
        NotifyUtils.DebugLog("BOLO", "Clearing BOLO for server ID: " .. serverId)
    else
        print("Clearing BOLO for server ID: " .. serverId)
    end
    
    -- Ensure all BOLO data is properly cleared
    boloLevels[serverId] = 0
    boloTimes[serverId] = nil
    boloReasons[serverId] = nil
    
    -- Set the just arrested flag
    justArrested = true
    
    -- Create a timer to reset the flag
    Citizen.SetTimeout(arrestCooldown, function()
        justArrested = false
        if NotifyUtils then
            NotifyUtils.DebugLog("BOLO", "Post-arrest cooldown ended")
        end
    end)
    
    -- Ensure server is notified
    TriggerServerEvent('wh-cops:server:updateBoloLevel', serverId, 0, nil)
    
    if NotifyUtils then
        NotifyUtils.DebugLog("BOLO", "BOLO cleared for server ID: " .. serverId)
    else
        print("BOLO cleared for server ID: " .. serverId)
    end
    
    return true
end

-- Check if an arrest is in progress
function BOLO.IsArrestInProgress()
    local success, result = pcall(function()
        return exports["wh-cops"]:IsArrestInProgress()
    end)
    
    if success then return result end
    return false
end

-- Update BOLO level from server (for syncing)
RegisterNetEvent('wh-cops:client:updateBoloLevel')
AddEventHandler('wh-cops:client:updateBoloLevel', function(serverId, level, reason)
    if justArrested and level > 0 and serverId == GetPlayerServerId(PlayerId()) then
        if NotifyUtils then
            NotifyUtils.DebugLog("BOLO", "Ignored BOLO update from server due to recent arrest")
        end
        return
    end
    
    boloLevels[serverId] = level
    boloTimes[serverId] = GetGameTimer()
    boloReasons[serverId] = reason
    
    if NotifyUtils then
        NotifyUtils.DebugLog("BOLO", "Received update from server - Player " .. serverId .. " now level " .. level)
    end
    
    -- Show notification if it's for local player
    if serverId == GetPlayerServerId(PlayerId()) and level > 0 and NotifyUtils then
        NotifyUtils.Notify(nil, "boloIssued", "Police Alert", "You are now on a BOLO list (Level " .. level .. ")", "error")
    end
end)

-- Handle BOLO when player is killed by police
RegisterNetEvent('wh-cops:client:playerKilledByPolice')
AddEventHandler('wh-cops:client:playerKilledByPolice', function()
    if lastWantedLevel <= 0 then return end
    
    local serverId = GetPlayerServerId(PlayerId())
    BOLO.SetBoloLevel(serverId, lastWantedLevel, "Wanted level " .. lastWantedLevel .. " before death")
    
    if NotifyUtils then
        NotifyUtils.DebugLog("BOLO", "Player killed with wanted level " .. lastWantedLevel .. ", BOLO issued")
    end
    
    lastWantedLevel = 0
end)

-- Thread to decay BOLO levels over time
Citizen.CreateThread(function()
    while true do
        Citizen.Wait(60000) -- Check every minute
        
        local localServerId = GetPlayerServerId(PlayerId())
        local currentBoloLevel = boloLevels[localServerId]
        
        -- Check local player's BOLO decay
        if currentBoloLevel and currentBoloLevel > 0 then
            if (GetGameTimer() - boloTimes[localServerId]) > boloDecayRate then
                -- Decay BOLO by 1 level
                local newLevel = currentBoloLevel - 1
                boloLevels[localServerId] = newLevel
                boloTimes[localServerId] = GetGameTimer()
                
                -- Sync with server
                TriggerServerEvent('wh-cops:server:updateBoloLevel', localServerId, newLevel, boloReasons[localServerId])
                
                -- Notify player about decay
                if NotifyUtils then
                    if newLevel > 0 then
                        NotifyUtils.Notify(nil, "boloDecayed", "Police Alert", "Your BOLO level reduced to " .. newLevel, "inform")
                    else
                        NotifyUtils.Notify(nil, "boloCleared", "Police Alert", "You are no longer on the BOLO list", "success")
                    end
                end
            end
        end
    end
end)

-- Thread to monitor wanted level changes
Citizen.CreateThread(function()
    while true do
        Citizen.Wait(1000)
        if BOLO.IsPlayerAlive() then
            checkAndStoreWantedLevel()
        end
    end
end)

-- Simulate police recognizing player based on BOLO
Citizen.CreateThread(function()
    while true do
        Citizen.Wait(10000) -- Check every 10 seconds
        
        -- Skip if player is not alive or has no BOLO
        if not BOLO.IsPlayerAlive() then
            Citizen.Wait(5000) -- Wait longer if player is dead/downed
            goto continue
        end
        
        local serverId = GetPlayerServerId(PlayerId())
        local boloLevel = BOLO.GetBoloLevel(serverId)
        
        if boloLevel <= 0 or BOLO.IsArrestInProgress() then
            goto continue
        end
        
        -- Check for nearby police that can recognize player
        local playerPed = PlayerPedId()
        local playerCoords = GetEntityCoords(playerPed)
        local nearbyPeds = GetGamePool('CPed')
        
        for i = 1, #nearbyPeds do
            local ped = nearbyPeds[i]
            -- Added check for IsPedDeadOrDying to ensure only living officers can detect
            if DoesEntityExist(ped) and GetPedType(ped) == 6 and not IsPedDeadOrDying(ped, true) then -- Police type
                local distance = #(GetEntityCoords(ped) - playerCoords)
                
                -- Police within visual range with line of sight
                if distance < 20.0 and HasEntityClearLosToEntity(ped, playerPed, 17) then
                    if BOLO.ShouldRecognizePlayer(serverId) then
                        -- Police recognized player, set wanted level
                        SetPlayerWantedLevel(PlayerId(), boloLevel, false)
                        SetPlayerWantedLevelNow(PlayerId(), false)
                        
                        if NotifyUtils then
                            NotifyUtils.Notify(nil, "boloRecognized", "Police Alert", 
                                "An officer has recognized you from the BOLO list!", "error")
                        end
                        
                        -- Don't check again for a while
                        Citizen.Wait(60000)
                        break
                    end
                end
            end
        end
        
        ::continue::
    end
end)

-- Reset on resource stop
AddEventHandler('onResourceStop', function(resourceName)
    if (GetCurrentResourceName() ~= resourceName) then return end
    boloLevels, boloTimes, boloReasons = {}, {}, {}
    lastWantedLevel = 0
end)

-- Export the BOLO functions
exports('GetBoloLevel', BOLO.GetBoloLevel)
exports('SetBoloLevel', BOLO.SetBoloLevel)
exports('GetBoloReason', BOLO.GetBoloReason)
exports('GetBoloTimeRemaining', BOLO.GetBoloTimeRemaining)
exports('ClearBolo', BOLO.ClearBolo)
exports('ShouldRecognizePlayer', BOLO.ShouldRecognizePlayer)
exports('GetBoloSystem', function() return BOLO end)

return BOLO