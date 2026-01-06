local arrestInProgress = false
local arrestAttempts = 0
local maxArrestAttempts = 3
local arrestCooldown = 10000 -- 10 seconds cooldown between attempts
local lastArrestAttempt = 0
local arrestMonitorActive = false
local copPedsInvolved = {}
local NotifyUtils = nil

-- Initialize notification utilities
Citizen.CreateThread(function()
    Citizen.Wait(1000) -- Wait for resource to fully initialize
    NotifyUtils = exports["wh-cops"]:GetNotifyUtils()
    
    if not NotifyUtils then
        print("ERROR: NotifyUtils not available in attemptcuff.lua")
    else
        NotifyUtils.DebugLog("ArrestSystem", "NotifyUtils loaded successfully")
    end
end)

local function isPlayerDead()
    local ped = PlayerPedId()
    local isDead = IsPedDeadOrDying(ped, true)
    if isDead then
        if NotifyUtils then
            NotifyUtils.DebugLog("ArrestSystem", "IsPlayerDead: true")
        elseif Config.Debug then
            print("IsPlayerDead: true")
        end
    end
    return isDead
end

local function getNearestCops(maxDistance, maxCops)
    local playerPed = PlayerPedId()
    local playerCoords = GetEntityCoords(playerPed)
    local nearbyPeds = GetGamePool('CPed')
    local cops = {}
    for i = 1, #nearbyPeds do
        local ped = nearbyPeds[i]
        local isCop = GetPedType(ped) == 6
        local isAlive = not IsPedDeadOrDying(ped, true)
        local distance = #(GetEntityCoords(ped) - playerCoords)  
        if isCop and isAlive and distance < maxDistance then
            table.insert(cops, {ped = ped, distance = distance})
            if NotifyUtils then
                NotifyUtils.DebugLog("ArrestSystem", ("Found cop %d at distance %.1f"):format(ped, distance))
            elseif Config.Debug then
                print(("Found cop %d at distance %.1f"):format(ped, distance))
            end
        end
    end
    table.sort(cops, function(a, b) return a.distance < b.distance end)
    local result = {}
    for i = 1, math.min(#cops, maxCops) do
        table.insert(result, cops[i].ped)
    end
    if NotifyUtils then
        NotifyUtils.DebugLog("ArrestSystem", ("Found %d living cops within range, using %d"):format(#cops, #result))
    elseif Config.Debug then
        print(("Found %d living cops within range, using %d"):format(#cops, #result))
    end
    return result
end

-- Function to check if cops are still alive and valid - optimized to return early
local function areCopsStillValid()
    for _, copPed in ipairs(copPedsInvolved) do
        if DoesEntityExist(copPed) and not IsPedDeadOrDying(copPed, true) then
            return true -- Return as soon as we find one valid cop
        end
    end
    return false -- No valid cops found
end

-- Monitor the arrest process and handle interruptions
local function monitorArrestProcess()
    if arrestMonitorActive then return end
    arrestMonitorActive = true
    Citizen.Wait(2000)
    Citizen.CreateThread(function()
        while arrestInProgress and arrestMonitorActive do
            if not areCopsStillValid() then
                if NotifyUtils then
                    NotifyUtils.DebugLog("ArrestSystem", "Cops have been killed or removed - arrest interrupted")
                elseif Config.Debug then
                    print("Cops have been killed or removed - arrest interrupted")
                end
                arrestInProgress = false
                break
            end
            Citizen.Wait(500)
        end
        if not arrestInProgress and arrestAttempts < maxArrestAttempts then
            Citizen.Wait(arrestCooldown)   
            if GetPlayerWantedLevel(PlayerId()) > 0 then
                if NotifyUtils then
                    NotifyUtils.DebugLog("ArrestSystem", "Restarting arrest process after interruption - Attempt " .. (arrestAttempts + 1))
                elseif Config.Debug then
                    print("Restarting arrest process after interruption - Attempt " .. (arrestAttempts + 1))
                end
                startArrestSequence()
            else
                arrestAttempts = 0
            end
        end 
        arrestMonitorActive = false
    end)
end

-- Direct all cops to approach the player simultaneously
local function directCopsToApproach(cops)
    local playerPed = PlayerPedId()
    local playerCoords = GetEntityCoords(playerPed)
    
    for _, copPed in ipairs(cops) do
        if DoesEntityExist(copPed) and not IsPedDeadOrDying(copPed, true) then
            local copCoords = GetEntityCoords(copPed)
            local distanceToCop = #(playerCoords - copCoords)
            
            ClearPedTasks(copPed)
            
            -- If officer is far away, have them jog first
            if distanceToCop > 18.0 then
                TaskGoToEntity(copPed, playerPed, -1, 3.0, 2.0, 0, 0) -- Jogging approach
                
                -- Create a thread to monitor distance and change behavior
                Citizen.CreateThread(function()
                    while arrestInProgress do
                        if not DoesEntityExist(copPed) or IsPedDeadOrDying(copPed, true) then
                            break
                        end
                        
                        local newDist = #(GetEntityCoords(copPed) - GetEntityCoords(playerPed))
                        
                        -- When close enough, switch to aimed approach
                        if newDist <= 18.0 then
                            ClearPedTasks(copPed)
                            TaskAimGunAtEntity(copPed, playerPed, -1, true)
                            TaskGoToEntityWhileAimingAtEntity(copPed, playerPed, playerPed, 1.0, true, 0.0, 2.0, true, false, 0)
                            SetPedKeepTask(copPed, true) -- Keep task persistence
                            break
                        end
                        
                        Citizen.Wait(500)
                    end
                end)
            else
                -- If already close enough, just use aimed approach immediately
                TaskAimGunAtEntity(copPed, playerPed, -1, true)
                TaskGoToEntityWhileAimingAtEntity(copPed, playerPed, playerPed, 1.0, true, 0.0, 2.0, true, false, 0)
                SetPedKeepTask(copPed, true) -- Keep task persistence
            end
        end
    end
    
    if NotifyUtils then
        NotifyUtils.DebugLog("ArrestSystem", ("Directed %d cops to approach player using two-phase approach"):format(#cops))
    elseif Config.Debug then
        print(("Directed %d cops to approach player using two-phase approach"):format(#cops))
    end
    return true
end

-- Find which officer gets to the player first and make them the primary officer
-- Find which officer gets to the player first and make them the primary officer
local function findFirstOfficerToReachPlayer(cops, maxWaitAttempts)
    local playerPed = PlayerPedId()
    local playerCoords = GetEntityCoords(playerPed)
    local primaryCop = nil
    local timeout = GetGameTimer() + 45000  -- 45 second total timeout to prevent infinite loops
    local MAX_CUFF_DISTANCE = 2.5
    
    -- Wait a moment to let officers start their approach
    Citizen.Wait(1500)
    
    if NotifyUtils then
        NotifyUtils.DebugLog("ArrestSystem", "Initial approach wait complete, selecting closest officer")
    elseif Config.Debug then
        print("Initial approach wait complete, selecting closest officer")
    end
    
    -- First, select the closest officer as primary (even if they're not in range yet)
    local closestCop = nil
    local closestDistance = 999.0
    
    for _, copPed in ipairs(cops) do
        if DoesEntityExist(copPed) and not IsPedDeadOrDying(copPed, true) then
            local distance = #(GetEntityCoords(copPed) - playerCoords)
            if distance < closestDistance then
                closestDistance = distance
                closestCop = copPed
            end
        end
    end
    
    if not closestCop then
        if NotifyUtils then
            NotifyUtils.DebugLog("ArrestSystem", "No valid officers found to select as primary")
        elseif Config.Debug then
            print("No valid officers found to select as primary")
        end
        return nil
    end
    
    primaryCop = closestCop
    
    if NotifyUtils then
        NotifyUtils.DebugLog("ArrestSystem", ("Selected officer %d at distance %.1f as primary"):format(primaryCop, closestDistance))
    elseif Config.Debug then
        print(("Selected officer %d at distance %.1f as primary"):format(primaryCop, closestDistance))
    end
    
    -- Now wait until primary cop is actually within cuffing range
    local startWaitTime = GetGameTimer()
    local maxRangeWaitTime = 30000  -- 30 second max wait for officer to get in range
    
    if NotifyUtils then
        NotifyUtils.DebugLog("ArrestSystem", "Waiting for primary officer to get within cuffing range")
    elseif Config.Debug then
        print("Waiting for primary officer to get within cuffing range")
    end
    
    while GetGameTimer() < timeout and arrestInProgress do
        if not DoesEntityExist(primaryCop) or IsPedDeadOrDying(primaryCop, true) then
            if NotifyUtils then
                NotifyUtils.DebugLog("ArrestSystem", "Primary officer died during approach")
            elseif Config.Debug then
                print("Primary officer died during approach")
            end
            return nil
        end
        
        local currentDistance = #(GetEntityCoords(primaryCop) - GetEntityCoords(playerPed))
        
        -- Check if we've reached cuffing range
        if currentDistance <= MAX_CUFF_DISTANCE then
            if NotifyUtils then
                NotifyUtils.DebugLog("ArrestSystem", ("Primary officer %d reached cuffing range at distance %.1f"):format(primaryCop, currentDistance))
            elseif Config.Debug then
                print(("Primary officer %d reached cuffing range at distance %.1f"):format(primaryCop, currentDistance))
            end
            return primaryCop
        end
        
        -- Check if we need to select a new primary officer
        if (GetGameTimer() - startWaitTime) > 5000 then  -- Re-evaluate closest cop every 5 seconds
            local newClosestCop = nil
            local newClosestDistance = 999.0
            
            for _, copPed in ipairs(cops) do
                if DoesEntityExist(copPed) and not IsPedDeadOrDying(copPed, true) then
                    local distance = #(GetEntityCoords(copPed) - GetEntityCoords(playerPed))
                    if distance < newClosestDistance then
                        newClosestDistance = distance
                        newClosestCop = copPed
                    end
                end
            end
            
            -- If we found a cop that's closer than our current primary, switch to them
            if newClosestCop and newClosestCop ~= primaryCop and newClosestDistance < currentDistance then
                primaryCop = newClosestCop
                if NotifyUtils then
                    NotifyUtils.DebugLog("ArrestSystem", ("Switching to closer officer %d at distance %.1f"):format(primaryCop, newClosestDistance))
                elseif Config.Debug then
                    print(("Switching to closer officer %d at distance %.1f"):format(primaryCop, newClosestDistance))
                end
            end
            
            startWaitTime = GetGameTimer()
        end
        
        -- Check if we've waited too long for officer to get in range
        if (GetGameTimer() - startWaitTime) > maxRangeWaitTime then
            if NotifyUtils then
                NotifyUtils.DebugLog("ArrestSystem", "Timed out waiting for officer to get in range, closest distance was: " .. currentDistance)
            elseif Config.Debug then
                print("Timed out waiting for officer to get in range, closest distance was: " .. currentDistance)
            end
            
            -- If they're relatively close, force proceed anyway
            if currentDistance < 4.0 then
                if NotifyUtils then
                    NotifyUtils.DebugLog("ArrestSystem", "Officer close enough (within 4m), proceeding with arrest")
                elseif Config.Debug then
                    print("Officer close enough (within 4m), proceeding with arrest")
                end
                return primaryCop
            else
                return nil
            end
        end
        
        Citizen.Wait(250)
    end
    
    if NotifyUtils then
        NotifyUtils.DebugLog("ArrestSystem", "Timed out waiting for approach")
    elseif Config.Debug then
        print("Timed out waiting for approach")
    end
    
    return nil
end

-- Perform the actual cuffing animation
local function performCuffingAnimation(primaryCop, playerCoords)
    if not DoesEntityExist(primaryCop) or IsPedDeadOrDying(primaryCop, true) then
        if NotifyUtils then
            NotifyUtils.DebugLog("ArrestSystem", "Primary cop died during arrest setup")
        elseif Config.Debug then
            print("Primary cop died during arrest setup")
        end
        return false
    end
    
    local copCoords = GetEntityCoords(primaryCop)
    local heading = GetHeadingFromVector_2d(playerCoords.x - copCoords.x, playerCoords.y - copCoords.y)
    SetEntityHeading(primaryCop, heading)
    
    RequestAnimDict("mp_arrest_paired")
    while not HasAnimDictLoaded("mp_arrest_paired") do
        Citizen.Wait(100)
    end
    
    ClearPedTasksImmediately(primaryCop)
    SetBlockingOfNonTemporaryEvents(primaryCop, true)
    TaskStandStill(primaryCop, 4000)
    
    -- Make sure cop faces player during animation prep
    local playerPed = PlayerPedId()
    Citizen.CreateThread(function()
        local endTime = GetGameTimer() + 3000
        while GetGameTimer() < endTime and arrestInProgress do
            if not DoesEntityExist(primaryCop) or IsPedDeadOrDying(primaryCop, true) then
                if NotifyUtils then
                    NotifyUtils.DebugLog("ArrestSystem", "Primary cop died during cuffing animation prep")
                elseif Config.Debug then
                    print("Primary cop died during cuffing animation prep")
                end
                return
            end
            
            local pCoords = GetEntityCoords(playerPed)
            local cCoords = GetEntityCoords(primaryCop)
            local newHeading = GetHeadingFromVector_2d(pCoords.x - cCoords.x, pCoords.y - cCoords.y)
            SetEntityHeading(primaryCop, newHeading)
            Citizen.Wait(50)
        end
    end)
    
    if not DoesEntityExist(primaryCop) or IsPedDeadOrDying(primaryCop, true) then
        if NotifyUtils then
            NotifyUtils.DebugLog("ArrestSystem", "Primary cop died before cuffing animation")
        elseif Config.Debug then
            print("Primary cop died before cuffing animation")
        end
        return false
    end
    
    TaskPlayAnim(primaryCop, "mp_arrest_paired", "cop_p2_back_right", 8.0, -8.0, 3000, 18, 0, false, false, false)
    
    if NotifyUtils then
        NotifyUtils.DebugLog("ArrestSystem", "Primary cop playing cuff animation while facing player")
    elseif Config.Debug then
        print("Primary cop playing cuff animation while facing player")
    end
    
    -- Wait for animation completion
    local animStartTime = GetGameTimer()
    local animTimeout = 3000
    
    while (GetGameTimer() - animStartTime) < animTimeout and arrestInProgress do
        if not DoesEntityExist(primaryCop) or IsPedDeadOrDying(primaryCop, true) then
            if NotifyUtils then
                NotifyUtils.DebugLog("ArrestSystem", "Primary cop died during cuffing animation")
            elseif Config.Debug then
                print("Primary cop died during cuffing animation")
            end
            return false
        end
        Citizen.Wait(100)
    end
    
    return true
end

-- Clean up after cuffing
local function finalizeCuffing(cops)
    -- Release all cops from blocking tasks
    for _, copPed in ipairs(cops) do
        if DoesEntityExist(copPed) then
            SetBlockingOfNonTemporaryEvents(copPed, false)
            ClearPedTasks(copPed)
            
            -- Mark as no longer needed so they can be cleaned up
            SetEntityAsNoLongerNeeded(copPed)
            
            -- If cop is in a vehicle, also mark the vehicle
            if IsPedInAnyVehicle(copPed, false) then
                local vehicle = GetVehiclePedIsIn(copPed, false)
                if vehicle and DoesEntityExist(vehicle) then
                    SetEntityAsNoLongerNeeded(vehicle)
                end
            end
            
            if NotifyUtils then
                NotifyUtils.DebugLog("ArrestSystem", "Released cop " .. copPed .. " and marked as no longer needed")
            elseif Config.Debug then
                print("Released cop " .. copPed .. " and marked as no longer needed")
            end
        end
    end
    
    -- Report cuffing completion to server
    TriggerServerEvent('wh-cops:client:cuffingComplete')
    
    return true
end

-- Main cuffing function refactored
local function cuffPlayer(cops)
    if #cops == 0 then return false end
    
    -- Track cops involved directly in this function
    copPedsInvolved = {}
    for _, copPed in ipairs(cops) do
        table.insert(copPedsInvolved, copPed)
    end
    
    if NotifyUtils then
        NotifyUtils.DebugLog("ArrestSystem", ("Tracking %d cops for arrest"):format(#cops))
    elseif Config.Debug then
        print(("Tracking %d cops for arrest"):format(#cops))
    end
    
    local playerPed = PlayerPedId()
    local playerCoords = GetEntityCoords(playerPed)
    
    -- Step 1: Direct all cops to approach simultaneously
    directCopsToApproach(cops)
    
    -- Step 2: Determine which officer reaches the player first
    local primaryCop = findFirstOfficerToReachPlayer(cops)
    if not primaryCop or not arrestInProgress then
        if NotifyUtils then
            NotifyUtils.DebugLog("ArrestSystem", "Failed to determine which officer reached player first or arrest was interrupted")
        elseif Config.Debug then
            print("Failed to determine which officer reached player first or arrest was interrupted")
        end
        for _, copPed in ipairs(cops) do
            if DoesEntityExist(copPed) then
                ClearPedTasks(copPed)
            end
        end
        return false
    end
    
    -- Step 3: Ensure all cops are still valid
    if not areCopsStillValid() then
        if NotifyUtils then
            NotifyUtils.DebugLog("ArrestSystem", "Cops became invalid before cuffing")
        elseif Config.Debug then
            print("Cops became invalid before cuffing")
        end
        return false
    end
    
    -- Step 4: Perform cuffing animation with the primary officer
    if not performCuffingAnimation(primaryCop, playerCoords) then
        return false
    end
    
    -- If arrest is no longer in progress, return
    if not arrestInProgress then
        return false
    end
    
    -- Step 5: Finalize cuffing
    return finalizeCuffing(cops)
end

function startArrestSequence()
    if arrestInProgress then
        if NotifyUtils then
            NotifyUtils.DebugLog("ArrestSystem", "Arrest already in progress, skipping new attempt")
        elseif Config.Debug then
            print("Arrest already in progress, skipping new attempt")
        end
        return
    end

    local serverId = GetPlayerServerId(PlayerId())
    local boloLevel = 0
    
    -- Safely try to get BOLO level
    local success, result = pcall(function()
        return exports["wh-cops"]:GetBoloLevel(serverId)
    end)
    
    if success and result then
        boloLevel = result
        if NotifyUtils then
            NotifyUtils.DebugLog("ArrestSystem", "Player has BOLO level: " .. boloLevel)
        end
    end
    
    -- Make cops more aggressive based on BOLO level
    if boloLevel > 2 then
        maxArrestAttempts = 5  -- More persistent for high BOLO targets
        if NotifyUtils then
            NotifyUtils.DebugLog("ArrestSystem", "Increased arrest attempts due to high BOLO level")
        end
    end
    
    local currentTime = GetGameTimer()
    if (currentTime - lastArrestAttempt) < arrestCooldown then
        if NotifyUtils then
            NotifyUtils.DebugLog("ArrestSystem", "Arrest on cooldown, waiting before new attempt")
        elseif Config.Debug then
            print("Arrest on cooldown, waiting before new attempt")
        end
        return
    end
    
    arrestInProgress = true
    arrestAttempts = arrestAttempts + 1
    lastArrestAttempt = currentTime
    
    local cops = getNearestCops(50.0, 3)
    if #cops > 0 then
        TriggerServerEvent('wh-cops:client:playerArrested')
        if NotifyUtils then
            NotifyUtils.DebugLog("ArrestSystem", "Player killed and arrested - reported to server - Attempt " .. arrestAttempts)
        elseif Config.Debug then
            print("Player killed and arrested - reported to server - Attempt " .. arrestAttempts)
        end
        
        -- Start monitoring the arrest process for interruptions
        monitorArrestProcess()
        
        local arrestSuccessful = cuffPlayer(cops)
        
        if arrestSuccessful then
            -- If arrest was successful, handle the teleport to the station
            TriggerEvent('wh-cops:beginStationTeleport')
        else
            if NotifyUtils then
                NotifyUtils.DebugLog("ArrestSystem", "Arrest sequence failed")
            elseif Config.Debug then
                print("Arrest sequence failed")
            end
            arrestInProgress = false
        end
    else
        if NotifyUtils then
            NotifyUtils.DebugLog("ArrestSystem", "No cops found for arrest")
        elseif Config.Debug then
            print("No cops found for arrest")
        end
        arrestInProgress = false
    end
    
    -- If we've reached max attempts and still failed, reset counter after some time
    if arrestAttempts >= maxArrestAttempts then
        Citizen.SetTimeout(30000, function()
            arrestAttempts = 0
            if NotifyUtils then
                NotifyUtils.DebugLog("ArrestSystem", "Max arrest attempts reached, resetting counter")
            elseif Config.Debug then
                print("Max arrest attempts reached, resetting counter")
            end
        end)
    end
end

Citizen.CreateThread(function()
    while true do
        local playerId = PlayerId()
        if isPlayerDead() and GetPlayerWantedLevel(playerId) > 0 and not arrestInProgress then
            startArrestSequence()
        end
        Citizen.Wait(1000)
    end
end)

-- Export the function to reset arrest state
exports('ResetArrestState', function()
    arrestInProgress = false
    arrestAttempts = 0
    
    -- Properly release all cops involved in the arrest
    for _, copPed in ipairs(copPedsInvolved) do
        if DoesEntityExist(copPed) then
            SetBlockingOfNonTemporaryEvents(copPed, false)
            ClearPedTasks(copPed)
            SetEntityAsNoLongerNeeded(copPed)
            
            -- Also release their vehicle if they're in one
            if IsPedInAnyVehicle(copPed, false) then
                local vehicle = GetVehiclePedIsIn(copPed, false)
                if DoesEntityExist(vehicle) then
                    SetEntityAsNoLongerNeeded(vehicle)
                end
            end
        end
    end
    
    copPedsInvolved = {}
    
    if arrestMonitorActive then
        arrestMonitorActive = false
    end
    
    if NotifyUtils then
        NotifyUtils.DebugLog("ArrestSystem", "Reset arrest state and released all officers")
    end
end)

-- Export the function to check if arrest is in progress
exports('IsArrestInProgress', function()
    return arrestInProgress
end)

exports('GetArrestingOfficers', function()
    return copPedsInvolved
end)