local NotifyUtils = nil

-- Fallback logging utilities to prevent nil errors
local safeNotify = {
    DebugLog = function(module, message) if Config and Config.Debug then print("[" .. module .. "] " .. message) end end,
    ErrorLog = function(module, message) print("ERROR: [" .. module .. "] " .. message) end,
    WarnLog = function(module, message) print("WARNING: [" .. module .. "] " .. message) end,
    Notify = function(...) end
}

-- Try to load NotifyUtils directly from file
local function loadNotifyUtilsFromFile()
    local filePath = GetResourcePath(GetCurrentResourceName()) .. '/utils/utils_notify.lua'
    local fileContent = LoadResourceFile(GetCurrentResourceName(), 'utils/utils_notify.lua')
    
    if fileContent then
        local func, err = load(fileContent)
        if func then
            local success, result = pcall(func)
            if success and result then
                print("Successfully loaded NotifyUtils from file")
                return result
            else
                print("ERROR: Failed to execute NotifyUtils code: " .. tostring(result))
            end
        else
            print("ERROR: Failed to load NotifyUtils code: " .. tostring(err))
        end
    else
        print("ERROR: Could not load utils_notify.lua file")
    end
    
    return nil
end

-- Initialize notification utilities
Citizen.CreateThread(function()
    Citizen.Wait(1000) -- Wait for resource to fully initialize
    
    -- First, try to get NotifyUtils via export
    local success, result = pcall(function()
        return exports["wh-cops"]:GetNotifyUtils()
    end)
    
    if success and result then
        NotifyUtils = result
        print("Successfully loaded NotifyUtils from export")
    else
        -- If export fails, try to load directly from file
        NotifyUtils = loadNotifyUtilsFromFile()
        
        -- If both methods fail, create a simple fallback
        if not NotifyUtils then
            print("ERROR: NotifyUtils not available in sv_main.lua - using fallback")
            NotifyUtils = safeNotify
        end
    end
    
    -- Initialize the export function immediately
    exports('GetNotifyUtils', function()
        return NotifyUtils or safeNotify
    end)
    
    NotifyUtils.DebugLog("Server", "NotifyUtils loaded successfully")
end)

-- Local function to log crime
local function logCrime(player, crime, newWanted)
    if NotifyUtils then
        NotifyUtils.DebugLog("Server", ("Reported %s for %s - Wanted: %d"):format(
            player.PlayerData.charinfo.firstname .. " " .. player.PlayerData.charinfo.lastname,
            crime.description,
            newWanted
        ))
    elseif Config.Debug then
        print(("Reported %s for %s - Wanted: %d"):format(
            player.PlayerData.charinfo.firstname .. " " .. player.PlayerData.charinfo.lastname,
            crime.description,
            newWanted
        ))
    end
end

-- Simplified server event for crime reporting
RegisterNetEvent('wh-cops:reportCrimeSimple', function(source, crimeType)
    local source = source
    if not source or source <= 0 then
        if NotifyUtils then
            NotifyUtils.ErrorLog("Server", "Invalid source ID - " .. tostring(source))
        else
            safeNotify.ErrorLog("Server", "Invalid source ID - " .. tostring(source))
        end
        return
    end
    
    local crime = Config.crimeTypes[crimeType]
    if not crime then
        if NotifyUtils then
            NotifyUtils.ErrorLog("Server", "Invalid crime type - " .. tostring(crimeType))
        else
            safeNotify.ErrorLog("Server", "Invalid crime type - " .. tostring(crimeType))
        end
        return
    end
    
    if NotifyUtils then
        NotifyUtils.DebugLog("Server", "Processing crime report for source: " .. tostring(source))
    elseif Config.Debug then
        print("Processing crime report for source: " .. tostring(source))
    end
    
    local player = exports.qbx_core:GetPlayer(source)
    if not player then
        if NotifyUtils then
            NotifyUtils.ErrorLog("Server", "Player not found for source - " .. tostring(source))
        else
            safeNotify.ErrorLog("Server", "Player not found for source - " .. tostring(source))
        end
        return
    end
    
    local currentWanted = nil
    local timeout = 2000
    local startTime = GetGameTimer()
    TriggerClientEvent('wh-cops:client:getWantedLevelForServer', source)
    
    while not currentWanted and (GetGameTimer() - startTime) < timeout do
        currentWanted = player.Functions.GetMetaData('wantedLevel')
        if not currentWanted then Citizen.Wait(100) end
    end
    
    currentWanted = currentWanted or 0
    if NotifyUtils then
        if not currentWanted then
            NotifyUtils.WarnLog("Server", "No wanted level received from client for source " .. source .. ", defaulting to 0")
        end
    elseif Config.Debug and not currentWanted then
        print("Warning: No wanted level received from client for source " .. source .. ", defaulting to 0")
    end
    
    local newWanted = crime.baseWantedLevel
    if NotifyUtils then
        NotifyUtils.DebugLog("Server", "Current wanted level: " .. tostring(currentWanted) .. " | New crime wanted level: " .. tostring(newWanted))
    elseif Config.Debug then
        print("Current wanted level: " .. tostring(currentWanted) .. " | New crime wanted level: " .. tostring(newWanted))
    end
    
    if newWanted >= currentWanted then
        TriggerClientEvent('wh-cops:client:setWantedLevel', source, newWanted)
        player.Functions.SetMetaData('wantedLevel', newWanted)
        if NotifyUtils then
            NotifyUtils.DebugLog("Server", "Server set wanted level to: " .. newWanted .. " for source: " .. source)
        elseif Config.Debug then
            print("Server set wanted level to: " .. newWanted .. " for source: " .. source)
        end
    else
        newWanted = currentWanted
        if NotifyUtils then
            NotifyUtils.DebugLog("Server", "Existing wanted level (" .. currentWanted .. ") is higher, no change made")
        elseif Config.Debug then
            print("Existing wanted level (" .. currentWanted .. ") is higher, no change made")
        end
    end
    
    lib.notify(source, { 
        title = "WH-Cops", 
        description = "Crime reported: " .. crime.description, 
        type = "inform" 
    })
    
    logCrime(player, crime, newWanted)
end)

-- Handle client-reported crimes
RegisterNetEvent('wh-cops:client:crimeReported', function(crimeType)
    local source = source
    if NotifyUtils then
        NotifyUtils.DebugLog("Server", "Crime reported from client: " .. tostring(crimeType) .. " by source: " .. tostring(source))
    elseif Config.Debug then
        print("Crime reported from client: " .. tostring(crimeType) .. " by source: " .. tostring(source))
    end
    
    TriggerEvent('wh-cops:reportCrimeSimple', source, crimeType)
end)

RegisterNetEvent('wh-cops:server:updateWantedLevel', function(wantedLevel)
    local source = source
    local player = exports.qbx_core:GetPlayer(source)
    if player then
        player.Functions.SetMetaData('wantedLevel', wantedLevel)
        if NotifyUtils then
            NotifyUtils.DebugLog("Server", "Updated player metadata with wanted level: " .. wantedLevel)
        elseif Config.Debug then
            print("Updated player metadata with wanted level: " .. wantedLevel)
        end
    end
end)

-- Handle player arrest on death
RegisterNetEvent('wh-cops:client:playerArrested', function()
    local source = source
    local player = exports.qbx_core:GetPlayer(source)
    if not player then return end
    
    if NotifyUtils then
        NotifyUtils.DebugLog("Server", ("Player %s arrested after death"):format(player.PlayerData.charinfo.firstname .. " " .. player.PlayerData.charinfo.lastname))
    elseif Config.Debug then
        print(("Player %s arrested after death"):format(player.PlayerData.charinfo.firstname .. " " .. player.PlayerData.charinfo.lastname))
    end
end)

-- Handle cuffing completion
RegisterNetEvent('wh-cops:client:cuffingComplete', function()
    local source = source
    local player = exports.qbx_core:GetPlayer(source)
    if not player then return end
    
    if NotifyUtils then
        NotifyUtils.DebugLog("Server", ("Player %s cuffing completed"):format(player.PlayerData.charinfo.firstname .. " " .. player.PlayerData.charinfo.lastname))
    elseif Config.Debug then
        print(("Player %s cuffing completed"):format(player.PlayerData.charinfo.firstname .. " " .. player.PlayerData.charinfo.lastname))
    end
end)

-- Handle player revival
RegisterNetEvent('wh-cops:server:revivePlayer', function()
    local source = source
    TriggerClientEvent('qbx_medical:client:playerRevived', source)
    
    if NotifyUtils then
        NotifyUtils.DebugLog("Server", "Server revived player: " .. tostring(source))
    elseif Config.Debug then
        print("Server revived player: " .. tostring(source))
    end
end)

-- Handle illegal item removal
RegisterNetEvent('wh-cops:server:removeIllegalItems', function()
    local source = source
    local player = exports.qbx_core:GetPlayer(source)
    if not player then return end
    
    for _, item in ipairs(Config.illegalItems) do
        local count = exports.ox_inventory:GetItemCount(source, item)
        if count and count > 0 then
            exports.ox_inventory:RemoveItem(source, item, count)
            if NotifyUtils then
                NotifyUtils.DebugLog("Server", "Removed " .. count .. " of " .. item .. " from player " .. source)
            elseif Config.Debug then
                print("Removed " .. count .. " of " .. item .. " from player " .. source)
            end
        end
    end
    
    if NotifyUtils then
        NotifyUtils.DebugLog("Server", "Illegal items check completed for player: " .. tostring(source))
    elseif Config.Debug then
        print("Illegal items check completed for player: " .. tostring(source))
    end
end)

-- Export NotifyUtils for other resources
exports('GetNotifyUtils', function()
    return NotifyUtils or safeNotify
end)

-- Register event to log dispatch data
RegisterNetEvent('wh-cops:logDispatchData')
AddEventHandler('wh-cops:logDispatchData', function(coords, data)
    local source = source
    local playerName = GetPlayerName(source) or "Unknown"
    
    -- Log to server console
    print('--------- LUNAR DISPATCH LOG ---------')
    print('Player: ' .. playerName .. ' (' .. source .. ')')
    print('Time: ' .. os.date('%Y-%m-%d %H:%M:%S'))
    print('Coordinates: ' .. json.encode(coords))
    
    -- Log all data fields
    for k, v in pairs(data) do
        if type(v) == 'table' then
            print('  ' .. k .. ' (table): ' .. json.encode(v))
        else
            print('  ' .. k .. ': ' .. tostring(v))
        end
    end
    
    print('--------- END LUNAR DISPATCH LOG ---------')
    
    -- Optional: Write to a log file for permanent record
    local logString = os.date('%Y-%m-%d %H:%M:%S') .. 
                     ' | Player: ' .. playerName .. 
                     ' | Coords: ' .. json.encode(coords) .. 
                     ' | Data: ' .. json.encode(data)
                     
    -- Use file writing if available
    local logFile = io.open(GetResourcePath(GetCurrentResourceName()) .. '/dispatch_logs.txt', 'a')
    if logFile then
        logFile:write(logString .. '\n')
        logFile:close()
    end
    
    -- Log to NotifyUtils if available
    if NotifyUtils then
        NotifyUtils.DebugLog("DispatchMonitor", "Received dispatch data: " .. json.encode(data))
    end
end)

RegisterCommand('dispatchtypes', function(source, args, rawCommand)
    local player = exports.qbx_core:GetPlayer(source)
    if player.PlayerData.admin then
        -- Read the log file
        local logFile = io.open(GetResourcePath(GetCurrentResourceName()) .. '/dispatch_logs.txt', 'r')
        if not logFile then
            TriggerClientEvent('chat:addMessage', source, {
                color = {255, 0, 0},
                multiline = true,
                args = {"Dispatch Monitor", "No logs found"}
            })
            return
        end
        
        -- Process the logs to extract unique dispatch types
        local dispatchTypes = {}
        for line in logFile:lines() do
            -- Parse the line to extract the Code and Title
            local dataStart = line:find('| Data:')
            if dataStart then
                local dataJson = line:sub(dataStart + 8)
                local success, data = pcall(json.decode, dataJson)
                if success and data then
                    local key = (data.Code or 'unknown') .. ' - ' .. (data.Title or 'unknown')
                    if not dispatchTypes[key] then
                        dispatchTypes[key] = {
                            count = 1,
                            message = data.Message or 'No message',
                            code = data.Code or 'No code',
                            title = data.Title or 'No title'
                        }
                    else
                        dispatchTypes[key].count = dispatchTypes[key].count + 1
                    end
                end
            end
        end
        logFile:close()
        
        -- Display the results
        TriggerClientEvent('chat:addMessage', source, {
            color = {0, 255, 0},
            multiline = true,
            args = {"Dispatch Monitor", "Unique dispatch types found:"}
        })
        
        for key, data in pairs(dispatchTypes) do
            TriggerClientEvent('chat:addMessage', source, {
                color = {255, 255, 0},
                multiline = true,
                args = {"Dispatch Monitor", string.format(
                    "Type: %s | Count: %d | Example: %s",
                    key, data.count, data.message
                )}
            })
        end
    else
        TriggerClientEvent('chat:addMessage', source, {
            color = {255, 0, 0},
            multiline = true,
            args = {"Dispatch Monitor", "You don't have permission to use this command"}
        })
    end
end, false)