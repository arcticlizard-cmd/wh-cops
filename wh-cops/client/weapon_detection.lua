local ReportingSystem = nil
local NotifyUtils = nil

Citizen.CreateThread(function()
    Citizen.Wait(2000)
    
    -- Get NotifyUtils
    NotifyUtils = exports["wh-cops"]:GetNotifyUtils()
    if not NotifyUtils then
        print("ERROR: NotifyUtils not available in weapon_detection.lua")
    end
    
    -- Get ReportingSystem
    ReportingSystem = exports["wh-cops"]:GetReportingSystem() 
    if not ReportingSystem then
        if NotifyUtils then
            NotifyUtils.ErrorLog("WeaponDetection", "ReportingSystem not available")
        else
            print("ERROR: ReportingSystem not available in weapon_detection.lua")
        end
        return
    end
    
    if NotifyUtils then
        NotifyUtils.DebugLog("WeaponDetection", "System initialized with ReportingSystem")
    elseif Config.Debug then
        print("Weapon detection system initialized with ReportingSystem")
    end
    
    while true do
        local sleepTime = 500
        local playerPed = PlayerPedId()
        if ReportingSystem.IsPlayerWanted() then
            Citizen.Wait(3000)
        else
            local isArmed = IsPedArmed(playerPed, 4)
            if isArmed then
                sleepTime = 500
                local playerCoords = GetEntityCoords(playerPed)
                local officersNearby = ReportingSystem.AreOfficersInProximity(playerCoords, 50.0)
                
                if officersNearby then
                    if NotifyUtils then
                        NotifyUtils.DebugLog("WeaponDetection", "Officers in proximity")
                    elseif Config.Debug then
                        print("Weapon detection - Officers in proximity")
                    end
                    
                    local wasReported = ReportingSystem.ReportVisibleCrime('brandishingWeapon', 30.0, 5000)
                    
                    if wasReported then
                        if NotifyUtils then
                            NotifyUtils.DebugLog("WeaponDetection", "Weapon brandished - reported by police")
                        elseif Config.Debug then
                            print("Weapon brandished - reported by police")
                        end
                        sleepTime = 5000
                    end
                end
            end
            Citizen.Wait(sleepTime)
        end
    end
end)