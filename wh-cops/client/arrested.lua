local NotifyUtils = {
    DebugLog = function(module, message) if Config and Config.Debug then print("[" .. module .. "] " .. message) end end,
    ErrorLog = function(module, message) print("ERROR: [" .. module .. "] " .. message) end,
    WarnLog = function(module, message) print("WARNING: [" .. module .. "] " .. message) end,
    Notify = function(...) end
}

-- Initialize notification utilities
Citizen.CreateThread(function()
    Citizen.Wait(2000) -- Wait longer for resource to fully initialize
    
    -- Try to get NotifyUtils multiple times with increasing delays
    local attempts = 0
    local maxAttempts = 5
    
    while attempts < maxAttempts do
        attempts = attempts + 1
        local utils = exports["wh-cops"]:GetNotifyUtils()
        
        if utils then
            NotifyUtils = utils
            NotifyUtils.DebugLog("ModuleName", "NotifyUtils loaded successfully after " .. attempts .. " attempts")
            break
        else
            print("Attempt " .. attempts .. " to load NotifyUtils failed, retrying...")
            Citizen.Wait(1000 * attempts) -- Increasing wait time between attempts
        end
    end
    
    if attempts >= maxAttempts then
        print("ERROR: Failed to load NotifyUtils after " .. maxAttempts .. " attempts")
    end
end)

-- Function to teleport to nearest police station and handle aftermath
function teleportToNearestStation()
    if NotifyUtils then
        NotifyUtils.DebugLog("Arrested", "Starting direct teleport function")
    elseif Config.Debug then
        print("Starting direct teleport function")
    end
    
    local closestStation = nil
    local playerCoords = GetEntityCoords(PlayerPedId())
    local closestDistance = 999999.0
    
    -- Find closest police station
    for _, station in pairs(Config.policeStations) do
        local distance = #(playerCoords - station.coords)
        if distance < closestDistance then
            closestDistance = distance
            closestStation = station
        end
    end
    
    if not closestStation then return end
    
    -- Notify the player
    if NotifyUtils then
        NotifyUtils.Notify(nil, "teleportingToStation", "Police Department", "Taking you to the station!", "error")
    else
        lib.notify({
            title = "Police Department",
            description = "Taking you to the station!", 
            type = "error",
            duration = 3000
        })
    end
    
    -- Teleport sequence
    Citizen.SetTimeout(3000, function()
        DoScreenFadeOut(1000)
        Citizen.Wait(1000)
        
        local ped = PlayerPedId()
        SetEntityCoords(ped, closestStation.coords.x, closestStation.coords.y, closestStation.coords.z)
        SetEntityHeading(ped, 0.0)
        
        Citizen.Wait(500)
        
        -- Request server to revive player
        TriggerServerEvent('wh-cops:server:revivePlayer')
        if NotifyUtils then
            NotifyUtils.DebugLog("Arrested", "Player teleported and revived")
        elseif Config.Debug then
            print("Player teleported and revived")
        end
        
        Citizen.Wait(500)
        
        -- Remove illegal items
        TriggerServerEvent('wh-cops:server:removeIllegalItems')
        if NotifyUtils then
            NotifyUtils.DebugLog("Arrested", "Requested illegal items removal from server")
        elseif Config.Debug then
            print("Requested illegal items removal from server")
        end

        DoScreenFadeIn(1000)
        
        if NotifyUtils then
            NotifyUtils.Notify(nil, "releasedOnBail", "Police Department", "You've been processed and released on bail", "inform")
        else
            lib.notify({
                title = "Police Department",
                description = "You've been processed and released on bail", 
                type = "inform",
                duration = 5000
            })
        end

        -- Clear BOLO status
        local serverId = GetPlayerServerId(PlayerId())
        if NotifyUtils then
            NotifyUtils.DebugLog("Arrested", "Attempting to clear BOLO for server ID: " .. serverId)
        end

        -- Use pcall to safely call the ClearBolo export
        local success, result = pcall(function()
            return exports["wh-cops"]:ClearBolo(serverId)
        end)

        if success then
            if NotifyUtils then
                NotifyUtils.DebugLog("Arrested", "Successfully called ClearBolo for server ID: " .. serverId)
            end
        else
            if NotifyUtils then
                NotifyUtils.ErrorLog("Arrested", "Failed to call ClearBolo: " .. tostring(result))
            end
        end

        -- Also send server event to ensure server-side BOLO clearing
        TriggerServerEvent('wh-cops:server:updateBoloLevel', serverId, 0, "Cleared after arrest")

        if NotifyUtils then
            NotifyUtils.DebugLog("Arrested", "Sent server event to clear BOLO for server ID: " .. serverId)
        end
             
        -- Reset arrest state
        exports["wh-cops"]:ResetArrestState()
    end)
end

-- Event handler for beginning the teleport sequence
RegisterNetEvent('wh-cops:beginStationTeleport', function()
    Citizen.SetTimeout(1000, function()
        teleportToNearestStation()
        if NotifyUtils then
            NotifyUtils.DebugLog("Arrested", "Starting teleport sequence")
        elseif Config.Debug then
            print("Starting teleport sequence")
        end
    end)
end)