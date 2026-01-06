-- Police vehicle detection
local NotifyUtils = nil
local lastCheck = 0
local checkCooldown = 5000 -- 5 seconds between checks
local ReportingSystem = nil

-- Initialize notification utilities
Citizen.CreateThread(function()
    Citizen.Wait(2000) -- Wait for resource to fully initialize
    
    -- Get NotifyUtils
    NotifyUtils = exports["wh-cops"]:GetNotifyUtils()
    if not NotifyUtils then
        print("ERROR: NotifyUtils not available in cl_policeveh.lua")
    end
    
    -- Get ReportingSystem
    ReportingSystem = exports["wh-cops"]:GetReportingSystem()
    if not ReportingSystem then
        if NotifyUtils then
            NotifyUtils.ErrorLog("PoliceVehicle", "ReportingSystem not available")
        else
            print("ERROR: ReportingSystem not available in cl_policeveh.lua")
        end
    end
    
    if NotifyUtils then
        NotifyUtils.DebugLog("PoliceVehicle", "Detection system initialized")
    elseif Config.Debug then
        print("Police vehicle detection system initialized")
    end
end)

-- Function to check if a vehicle is in the police vehicle list
local function IsPoliceVehicle(vehicle)
    if not DoesEntityExist(vehicle) then return false end
    
    local model = GetEntityModel(vehicle)
    for _, policeModel in ipairs(Config.policeVehicles) do
        if model == GetHashKey(policeModel) then
            return true
        end
    end
    return false
end

-- Main thread to detect player in police vehicle
Citizen.CreateThread(function()
    while true do
        local sleep = 1000
        local playerPed = PlayerPedId()
        
        if IsPedInAnyVehicle(playerPed, false) then
            local currentTime = GetGameTimer()
            if (currentTime - lastCheck) > checkCooldown then
                lastCheck = currentTime
                
                local vehicle = GetVehiclePedIsIn(playerPed, false)
                if DoesEntityExist(vehicle) and GetPedInVehicleSeat(vehicle, -1) == playerPed then
                    -- Check if it's a police vehicle
                    if IsPoliceVehicle(vehicle) then
                        -- Report the crime
                        TriggerServerEvent('wh-cops:client:crimeReported', 'policeVehicleTheft')
                        
                        if NotifyUtils then
                            NotifyUtils.DebugLog("PoliceVehicle", "Player driving police vehicle - crime reported")
                        elseif Config.Debug then
                            print("Player driving police vehicle - crime reported")
                        end
                        
                        sleep = checkCooldown -- Wait longer after reporting
                    end
                end
            end
        end
        
        Citizen.Wait(sleep)
    end
end)