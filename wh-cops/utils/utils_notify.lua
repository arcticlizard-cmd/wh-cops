-- Unified notification, logging, and debugging utility
local NotifyUtils = {}

-- Notify function with standardized formatting
function NotifyUtils.Notify(source, notifyType, title, message, notifyStyle)
    -- Default title if none provided
    local displayTitle = title or "WH-Cops"
    
    -- For client-side notifications
    if not source then
        if lib then
            lib.notify({
                title = displayTitle,
                description = message,
                type = notifyStyle or "inform"
            })
        else
            -- Fallback if lib isn't available
            BeginTextCommandThefeedPost("STRING")
            AddTextComponentSubstringPlayerName(message)
            EndTextCommandThefeedPostTicker(true, true)
        end
    -- For server-side notifications to a specific player
    elseif source > 0 then
        lib.notify(source, {
            title = displayTitle,
            description = message,
            type = notifyStyle or "inform"
        })
    end
end

-- Debug log function
function NotifyUtils.DebugLog(moduleName, message)
    if not Config or not Config.Debug then return end
    
    local modulePrefix = moduleName and "[" .. moduleName .. "] " or ""
    print(modulePrefix .. message)
end

-- Error log function (always prints, regardless of debug setting)
function NotifyUtils.ErrorLog(moduleName, message)
    local modulePrefix = moduleName and "[" .. moduleName .. "] " or ""
    print("ERROR: " .. modulePrefix .. message)
end

-- Warning log function (always prints, regardless of debug setting)
function NotifyUtils.WarnLog(moduleName, message)
    local modulePrefix = moduleName and "[" .. moduleName .. "] " or ""
    print("WARNING: " .. modulePrefix .. message)
end

-- Utils to convert table to string for debugging
function NotifyUtils.TableToString(tbl, indent)
    if not tbl or type(tbl) ~= "table" then return "Not a table" end
    
    indent = indent or 0
    local result = "{\n"
    local indentStr = string.rep("  ", indent + 1)
    
    for k, v in pairs(tbl) do
        result = result .. indentStr
        
        -- Handle key
        if type(k) == "string" then
            result = result .. '["' .. k .. '"] = '
        else
            result = result .. "[" .. tostring(k) .. "] = "
        end
        
        -- Handle value
        if type(v) == "table" then
            result = result .. NotifyUtils.TableToString(v, indent + 1)
        elseif type(v) == "string" then
            result = result .. '"' .. v .. '"'
        else
            result = result .. tostring(v)
        end
        
        result = result .. ",\n"
    end
    
    result = result .. string.rep("  ", indent) .. "}"
    return result
end

-- Create a minimal fallback for early use
local function CreateFallbackUtils()
    return {
        DebugLog = function(module, message) if Config and Config.Debug then print("[" .. module .. "] " .. message) end end,
        ErrorLog = function(module, message) print("ERROR: [" .. module .. "] " .. message) end,
        WarnLog = function(module, message) print("WARNING: [" .. module .. "] " .. message) end,
        Notify = function(...) end,
        TableToString = function(tbl) return "Table conversion not available" end
    }
end

-- Make NotifyUtils immediately available with fallback methods
local GlobalNotifyUtils = CreateFallbackUtils()

-- Update global functions with proper ones
for k, v in pairs(NotifyUtils) do
    GlobalNotifyUtils[k] = v
end

return GlobalNotifyUtils