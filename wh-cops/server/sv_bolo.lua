-- Server-side component of the BOLO system
local boloData = {} -- Format: {[playerId] = {level = x, reason = "text", timestamp = 0}}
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
    NotifyUtils = NotifyUtils or exports["wh-cops"]:GetNotifyUtils()
    
    if not NotifyUtils then
        print("ERROR: NotifyUtils not available in sv_bolo.lua")
    else
        NotifyUtils.DebugLog("BOLO Server", "System initialized")
    end
end)

-- Handle BOLO updates from clients
RegisterNetEvent('wh-cops:server:updateBoloLevel', function(targetId, level, reason)
    local source = source
    
    -- Validate input
    if not targetId or not level then return end
    level = tonumber(level)
    if not level or level < 0 or level > 5 then level = 0 end
    
    if NotifyUtils then
        NotifyUtils.DebugLog("BOLO Server", ("Processing BOLO update for player %s to level %d (%s)"):format(
            targetId, level, reason or "Unknown"
        ))
    else
        safeNotify.DebugLog("BOLO Server", ("Processing BOLO update for player %s to level %d (%s)"):format(
            targetId, level, reason or "Unknown"
        ))
    end
    
    -- Store BOLO data (or clear it if level is 0)
    if level > 0 then
        boloData[targetId] = {
            level = level,
            reason = reason or "Unknown",
            timestamp = os.time()
        }
    else
        -- If level is 0, completely remove the BOLO
        boloData[targetId] = nil
        
        if NotifyUtils then
            NotifyUtils.DebugLog("BOLO Server", ("BOLO cleared for player %s"):format(targetId))
        else
            safeNotify.DebugLog("BOLO Server", ("BOLO cleared for player %s"):format(targetId))
        end
    end
    
    -- Broadcast to all clients
    TriggerClientEvent('wh-cops:client:updateBoloLevel', -1, targetId, level, reason)
end)

-- Provide BOLO data when a player joins
RegisterNetEvent('QBCore:Server:PlayerLoaded', function()
    local source = source
    
    -- Send all current BOLOs to the joining player
    for playerId, data in pairs(boloData) do
        TriggerClientEvent('wh-cops:client:updateBoloLevel', source, playerId, data.level, data.reason)
        
        if NotifyUtils then
            NotifyUtils.DebugLog("BOLO Server", ("Sent BOLO data for player %s to new player %s"):format(playerId, source))
        else
            safeNotify.DebugLog("BOLO Server", ("Sent BOLO data for player %s to new player %s"):format(playerId, source))
        end
    end
end)

-- Clear BOLO when a player disconnects (optional, can be commented out to persist)
AddEventHandler('playerDropped', function()
    local source = source
    boloData[source] = nil
    
    -- Inform others that this player's BOLO is no longer relevant
    TriggerClientEvent('wh-cops:client:updateBoloLevel', -1, source, 0, nil)
    
    if NotifyUtils then
        NotifyUtils.DebugLog("BOLO Server", ("Cleared BOLO for disconnected player %s"):format(source))
    else
        safeNotify.DebugLog("BOLO Server", ("Cleared BOLO for disconnected player %s"):format(source))
    end
end)

-- Export for other server resources
function GetPlayerBoloLevel(playerId)
    if not boloData[playerId] then return 0 end
    return boloData[playerId].level
end

-- Command to check BOLO status (admin only)
RegisterCommand("checkbolo", function(source, args)
    local player = exports.qbx_core:GetPlayer(source)
    if not player.PlayerData.admin then return end
    
    -- List all active BOLOs
    local boloCount = 0
    for playerId, data in pairs(boloData) do
        if data.level > 0 then
            boloCount = boloCount + 1
            local targetPlayer = exports.qbx_core:GetPlayer(tonumber(playerId))
            local playerName = "Unknown"
            
            if targetPlayer then
                playerName = targetPlayer.PlayerData.charinfo.firstname .. " " .. targetPlayer.PlayerData.charinfo.lastname
            end
            
            TriggerClientEvent('chat:addMessage', source, {
                color = {255, 0, 0},
                multiline = true,
                args = {"BOLO System", ("[%s] %s - Level: %d, Reason: %s"):format(
                    playerId, playerName, data.level, data.reason
                )}
            })
        end
    end
    
    if boloCount == 0 then
        TriggerClientEvent('chat:addMessage', source, {
            color = {255, 255, 0},
            multiline = true,
            args = {"BOLO System", "No active BOLOs found."}
        })
    end
end, false)

-- Command to clear a BOLO (admin only)
RegisterCommand("clearbolo", function(source, args, rawCommand)
    local player = exports.qbx_core:GetPlayer(source)
    if not player.PlayerData.admin then return end
    
    if not args[1] then
        TriggerClientEvent('chat:addMessage', source, {
            color = {255, 0, 0},
            multiline = true,
            args = {"BOLO System", "Usage: /clearbolo [player ID]"}
        })
        return
    end
    
    local targetId = tonumber(args[1])
    boloData[targetId] = nil
    
    -- Broadcast change to all clients
    TriggerClientEvent('wh-cops:client:updateBoloLevel', -1, targetId, 0, nil)
    
    TriggerClientEvent('chat:addMessage', source, {
        color = {0, 255, 0},
        multiline = true,
        args = {"BOLO System", ("Cleared BOLO for player %s"):format(targetId)}
    })
end, false)

-- Handle player character switch or logout
RegisterNetEvent('QBCore:Server:OnPlayerUnload', function(source)
    local src = source
    boloData[src] = nil
    
    -- Broadcast to all clients
    TriggerClientEvent('wh-cops:client:updateBoloLevel', -1, src, 0, nil)
end)

-- Export the GetPlayerBoloLevel function for other resources
exports('GetPlayerBoloLevel', GetPlayerBoloLevel)