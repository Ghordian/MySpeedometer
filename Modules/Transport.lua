local _, addon = ...

---@class SpeedometerMapPosition
---@field GetXY fun(self: SpeedometerMapPosition): number, number

---@class SpeedometerCMap
---@field GetBestMapForUnit fun(unit: string): number|nil
---@field GetPlayerMapPosition fun(mapID: number, unit: string): SpeedometerMapPosition|nil

---@class SpeedometerWoWAPI
---@field C_Map SpeedometerCMap|nil
---@field GetCurrentMapContinent fun(): number|nil
---@field GetPlayerMapPosition fun(unit: string): number|nil, number|nil
---@field UnitOnTaxi fun(unit: string): boolean
---@field UnitInVehicle fun(unit: string): boolean

---@type SpeedometerWoWAPI
local WoWAPI = _G

local Transport = {}
addon.Transport = Transport

local STATION_RADIUS = 0.01

---@return number|nil mapID, number|nil x, number|nil y
local function GetPlayerPosition()
    local mapID
    local cMap = WoWAPI.C_Map
    if cMap and type(cMap.GetBestMapForUnit) == "function" then
        local ok, value = pcall(cMap.GetBestMapForUnit, "player")
        if ok then
            mapID = value
        end
    elseif type(WoWAPI.GetCurrentMapContinent) == "function" then
        mapID = WoWAPI.GetCurrentMapContinent()
    end

    if type(mapID) ~= "number" then
        return nil
    end

    if cMap and type(cMap.GetPlayerMapPosition) == "function" then
        local ok, position = pcall(cMap.GetPlayerMapPosition, mapID, "player")
        if not ok then
            position = nil
        end
        if position and type(position.GetXY) == "function" then
            local x, y = position:GetXY()
            return mapID, x, y
        end
    end

    if type(WoWAPI.GetPlayerMapPosition) == "function" then
        local ok, x, y = pcall(WoWAPI.GetPlayerMapPosition, "player")
        if ok then
            return mapID, x, y
        end
    end

    if type(WoWAPI.GetCurrentMapContinent) == "function" and not mapID then
        mapID = WoWAPI.GetCurrentMapContinent()
        if type(WoWAPI.GetPlayerMapPosition) == "function" then
            local ok, x, y = pcall(WoWAPI.GetPlayerMapPosition, "player")
            if ok then
                return mapID, x, y
            end
        end
    end

    if mapID then
        return mapID
    end

    return nil
end

---@param mapID number
---@param x number|nil
---@param y number|nil
---@return table|nil station
local function IsNearStation(mapID, x, y)
    if type(x) ~= "number" or type(y) ~= "number" then
        return nil
    end

    local stations = addon.TransportData and addon.TransportData.stations
    if type(stations) ~= "table" then
        return nil
    end

    local closest
    local closestDistance
    for i = 1, #stations do
        local station = stations[i]
        if station.mapID == mapID then
            local dx = x - (station.x / 100)
            local dy = y - (station.y / 100)
            local distance = (dx * dx) + (dy * dy)
            if distance <= (STATION_RADIUS * STATION_RADIUS)
                and (not closestDistance or distance < closestDistance) then
                closest = station
                closestDistance = distance
            end
        end
    end
    return closest
end

---@return boolean isActive
function Transport:IsActive()
    if type(WoWAPI.UnitOnTaxi) == "function" and WoWAPI.UnitOnTaxi("player") then
        return true
    end
    if type(WoWAPI.UnitInVehicle) == "function" and WoWAPI.UnitInVehicle("player") then
        return true
    end
    local mapID, x, y = GetPlayerPosition()
    if not mapID then
        return false
    end

    local station = IsNearStation(mapID, x, y)
    if station then
        return true
    end

    return false
end

return Transport
