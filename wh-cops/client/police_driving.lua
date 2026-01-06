local NotifyUtils = nil
local activePursuitVehicles = {}
local updateFrequency = 15000 -- ms between updates
local enhancementLifetime = 20000 -- How long enhancements last before needing refresh

-- Initialize notification utilities
Citizen.CreateThread(function()
    Citizen.Wait(1000)
    NotifyUtils = exports["wh-cops"]:GetNotifyUtils()
    
    if not NotifyUtils then
        print("ERROR: NotifyUtils not available in police_driving.lua")
    else
        NotifyUtils.DebugLog("PoliceDriving", "System initialized")
    end
end)

-- Driving style for all police vehicles - aggressive but competent
local DRIVING_STYLE = 786468 -- Combination of rushed and somewhat aggressive driving

-- Check if entity is a valid NPC police officer
local function isPoliceNPC(ped)
    if not DoesEntityExist(ped) then return false end
    if IsPedAPlayer(ped) then return false end
    if GetPedType(ped) ~= 6 then return false end -- Check for police ped type
    
    -- Additional check against police model list for certainty
    local pedModel = GetEntityModel(ped)
    for _, model in ipairs(Config.policePedModels) do
        if pedModel == GetHashKey(model) then
            return true
        end
    end
    
    return false
end

-- Apply enhanced driving parameters to a police vehicle
local function enhancePoliceDriving(vehicle, driver)
    if not DoesEntityExist(vehicle) or not DoesEntityExist(driver) then return false end
    if not isPoliceNPC(driver) then return false end
    
    -- Get player's current situation
    local playerPed = PlayerPedId()
    local isPlayerInVehicle = IsPedInAnyVehicle(playerPed, false)
    local playerVehicle = isPlayerInVehicle and GetVehiclePedIsIn(playerPed, false) or nil
    local isInPursuit = isPlayerInVehicle and GetPlayerWantedLevel(PlayerId()) > 0
    
    -- Set consistent high performance parameters
    local maxSpeed = 50.0  -- m/s (around.0 112 mph)
    local aggressiveness = 0.8  -- High but not maximum
    
    -- Set driving ability and aggressiveness
    SetDriverAbility(driver, 1.0)  -- Maximum driving skill
    SetDriverAggressiveness(driver, aggressiveness)
    
    -- Handle tasks based on situation
    if isInPursuit and isPlayerInVehicle then
        -- Clear existing tasks first to avoid conflicts
        ClearPedTasks(driver)
        
        -- Advanced pursuit tasks
        TaskVehicleChase(driver, playerPed)
        SetTaskVehicleChaseIdealPursuitDistance(driver, 8.0)  -- Closer follow distance
        SetTaskVehicleChaseBehaviorFlag(driver, 1, true)  -- Aggressive overtaking
        
        -- Make sure police vehicles can actually reach the player
        if not GetIsTaskActive(driver, 352) then  -- If chase task isn't active
            TaskVehicleDriveToCoord(driver, vehicle, GetEntityCoords(playerPed), maxSpeed, 0, GetEntityModel(vehicle), DRIVING_STYLE, 5.0)
        end
    else
        -- Better general driving when not chasing player
        TaskVehicleDriveWander(driver, vehicle, maxSpeed, DRIVING_STYLE)
    end
    
    -- Enhanced vehicle handling parameters - consistent improvements
    ModifyVehicleTopSpeed(vehicle, 1.5)  -- 50% more top speed
    
    -- Better handling for all police vehicles
    SetVehicleHandlingFloat(vehicle, "CHandlingData", "fTractionCurveMin", 2.5)
    SetVehicleHandlingFloat(vehicle, "CHandlingData", "fTractionCurveMax", 2.6)
    SetVehicleHandlingFloat(vehicle, "CHandlingData", "fTractionCurveLateral", 22.5)
    SetVehicleHandlingFloat(vehicle, "CHandlingData", "fLowSpeedTractionLossMult", 0.1)  -- Less loss of control at low speed
    SetVehicleHandlingFloat(vehicle, "CHandlingData", "fTractionLossMult", 0.4)  -- Better traction in all conditions
    
    -- Improved braking and acceleration
    SetVehicleHandlingFloat(vehicle, "CHandlingData", "fBrakeForce", 1.5)  -- Better braking
    SetVehicleHandlingFloat(vehicle, "CHandlingData", "fBrakeBiasFront", 0.5)  -- Balanced braking
    SetVehicleHandlingFloat(vehicle, "CHandlingData", "fInitialDriveForce", 0.45)  -- Better acceleration
    SetVehicleHandlingFloat(vehicle, "CHandlingData", "fDriveBiasFront", 0.25)  -- Slight rear-wheel bias for better cornering
    
    -- More power for all police vehicles
    SetVehicleEnginePowerMultiplier(vehicle, 1.8)
    SetVehicleEngineTorqueMultiplier(vehicle, 1.8)
    
    if NotifyUtils then
        NotifyUtils.DebugLog("PoliceDriving", "Enhanced police driving for vehicle " .. vehicle)
    end
    
    return true
end

-- Main thread to monitor and enhance police vehicles
Citizen.CreateThread(function()
    while true do
        local playerPed = PlayerPedId()
        local playerCoords = GetEntityCoords(playerPed)
        local updatedVehicles = {}
        
        -- Fixed processing range for all police vehicles
        local processingRange = 150.0
        
        -- Find police vehicles in range
        local nearbyVehicles = GetGamePool('CVehicle')
        for i = 1, #nearbyVehicles do
            local vehicle = nearbyVehicles[i]
            
            if DoesEntityExist(vehicle) and IsVehicleInPoliceList(vehicle) then
                local vehicleCoords = GetEntityCoords(vehicle)
                local distance = #(vehicleCoords - playerCoords)
                
                -- Only process vehicles within range
                if distance < processingRange then
                    local driver = GetPedInVehicleSeat(vehicle, -1)
                    
                    -- Check if it's a police NPC driver with additional validation
                    if DoesEntityExist(driver) and isPoliceNPC(driver) then
                        local vehicleId = NetworkGetNetworkIdFromEntity(vehicle)
                        updatedVehicles[vehicleId] = true
                        
                        -- Only update if we haven't processed this vehicle recently
                        if not activePursuitVehicles[vehicleId] or 
                           (GetGameTimer() - activePursuitVehicles[vehicleId]) > enhancementLifetime then
                            
                            activePursuitVehicles[vehicleId] = GetGameTimer()
                            enhancePoliceDriving(vehicle, driver)
                        end
                    end
                end
            end
        end
        
        -- Clean up vehicles no longer in range
        for vehicleId, lastUpdate in pairs(activePursuitVehicles) do
            if not updatedVehicles[vehicleId] or (GetGameTimer() - lastUpdate) > enhancementLifetime * 2 then
                activePursuitVehicles[vehicleId] = nil
            end
        end
        
        Citizen.Wait(updateFrequency)
    end
end)

-- Function to manually add pursuit vehicles (for use by other scripts)
function AddPolicePursuitVehicle(vehicle)
    if DoesEntityExist(vehicle) and IsVehicleInPoliceList(vehicle) then
        local driver = GetPedInVehicleSeat(vehicle, -1)
        if DoesEntityExist(driver) and isPoliceNPC(driver) then
            local vehicleId = NetworkGetNetworkIdFromEntity(vehicle)
            activePursuitVehicles[vehicleId] = GetGameTimer()
            enhancePoliceDriving(vehicle, driver)
            return true
        end
    end
    return false
end

-- Export the function for other scripts to use
exports('AddPolicePursuitVehicle', AddPolicePursuitVehicle)