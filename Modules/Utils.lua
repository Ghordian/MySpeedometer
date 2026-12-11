local _, addon = ...

addon.Utils = addon.Utils or {}
local Utils = addon.Utils

local LOCALE_ALIASES = {
    en = "enUS",
    enus = "enUS",
    engb = "enUS",
    es = "esES",
    eses = "esES",
    esmx = "esES",
    de = "deDE",
    dede = "deDE",
    fr = "frFR",
    frfr = "frFR",
    it = "itIT",
    itit = "itIT",
    pt = "ptBR",
    ptbr = "ptBR",
    ptpt = "ptBR",
}

---@param addonName string
---@param field string
---@return string|nil
function Utils.GetAddonMetadata(addonName, field)
    local cAddOns = _G.C_AddOns
    if cAddOns and type(cAddOns.GetAddOnMetadata) == "function" then
        return cAddOns.GetAddOnMetadata(addonName, field)
    end
    if type(_G.GetAddOnMetadata) == "function" then
        return _G.GetAddOnMetadata(addonName, field)
    end
    return nil
end

---@param raw any
---@return string|nil
function Utils.NormalizeLocaleCode(raw)
    if type(raw) ~= "string" or raw == "" then
        return nil
    end
    local cleaned = string.lower(strtrim(raw))
    if cleaned == "auto" then
        return "auto"
    end
    return LOCALE_ALIASES[cleaned] or raw
end

---@param value any
---@return boolean
function Utils.IsSecret(value)
    if type(issecretvalue) == "function" then
        local ok, secret = pcall(issecretvalue, value)
        if ok and secret then
            return true
        end
    end
    return false
end

---@param fn function|nil
---@param ... any
---@return any
function Utils.SafeCall(fn, ...)
    if type(fn) ~= "function" then
        return nil
    end
    local ok, res = pcall(fn, ...)
    if not ok or Utils.IsSecret(res) then
        return nil
    end
    return res
end

---@param value any
---@param fallback number|nil
---@return number
function Utils.SafeNumber(value, fallback)
    if type(value) ~= "number" or Utils.IsSecret(value) then
        return fallback or 0
    end
    local ok, isNanOrInf = pcall(function(number)
        return (number ~= number) or (number == math.huge) or (number == -math.huge)
    end, value)
    if not ok or isNanOrInf then
        return fallback or 0
    end
    return value
end

---@param value any
---@return string|nil
function Utils.SafeString(value)
    if type(value) ~= "string" or Utils.IsSecret(value) then
        return nil
    end
    local ok, lower = pcall(string.lower, value)
    if ok and type(lower) == "string" and not Utils.IsSecret(lower) then
        return lower
    end
    return nil
end

---@param text any
---@param keywords table
---@return boolean
function Utils.MatchesKeywords(text, keywords)
    local lower = Utils.SafeString(text)
    if not lower then
        return false
    end
    for i = 1, #keywords do
        local ok, found = pcall(string.find, lower, keywords[i], 1, true)
        if ok and found then
            return true
        end
    end
    return false
end

---@param frame table|nil
---@return boolean
function Utils.IsFrameVisible(frame)
    if not frame or type(frame.IsShown) ~= "function" then
        return false
    end
    local shown = Utils.SafeCall(frame.IsShown, frame)
    return shown and true or false
end

---@param classToken string|nil
---@return table|nil coords, table|nil color
function Utils.GetClassVisuals(classToken)
    local coords = (type(CLASS_ICON_TCOORDS) == "table" and classToken) and CLASS_ICON_TCOORDS[classToken] or nil
    local color = (type(RAID_CLASS_COLORS) == "table" and classToken) and RAID_CLASS_COLORS[classToken] or nil
    return coords, color
end
