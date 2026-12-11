local addonName, addon = ...

-----------------------------------------------------------------------
-- Make sure we are prepared
--

local F = _G.Foundry_1_0
if not F then
    error(format("%s requires Foundry-1.0. Please install or enable it.", addonName))
end

addon = addon or {}
local Utils = addon.Utils

addon.title = Utils.GetAddonMetadata(addonName, "Title") or addonName
addon.version = Utils.GetAddonMetadata(addonName, "Version") or "unknown"

addon.Defaults = {
    profile = {
        shown = true,
        locale = "auto",
    },
    char = {
        combat = 0,
        ghost = 0,
        bank = 0,
        merchant = 0,
        crafting = 0,
        mail = 0,
        auction = 0,
        transport = 0,
        flying = 0,
        traveling = 0,
        gathering = 0,
        eating = 0,
        resting = 0,
        idle = 0,
        class = nil,
    },
    global = {
        minimap = {
            hide = false,
            minimapPos = 220,
        },
    },
}

function addon:OnInitialize()
    F:RequireModule("DB", 2)                      -- refuse to start if DB is missing/old
    self.db = F.DB:New({
        name           = addonName,
        sv             = "SpeedometerDB",
        defaults       = addon.Defaults,
        defaultProfile = true,
    })
    self.profileDB = self.db.profile
    self.charDB = self.db.char
    self.globalDB = self.db.global
end

local lifecycle = F:RequireModule("Lifecycle", 1):New(addon, addonName)
lifecycle:OnAddonLoaded(function()
    addon:OnInitialize()
end)

--------------------------------------------------------------------------------
-- 1. CARGA DE LOCALIZACIÓN (BASE enUS + SOBRESCRITURA POR IDIOMA)
--------------------------------------------------------------------------------
SpeedometerLocales = SpeedometerLocales or {}

local L = setmetatable({}, {
    __index = function(t, k)
        rawset(t, k, k)
        return k
    end,
})

local NormalizeLocaleCode = Utils.NormalizeLocaleCode

local activeLocaleCode = "enUS"

local function ApplyLocale(preferredLang)
    local clientLocale = (type(GetLocale) == "function" and GetLocale()) or "enUS"
    local normalizedPref = NormalizeLocaleCode(preferredLang)
    local target

    if not normalizedPref or normalizedPref == "auto" then
        target = NormalizeLocaleCode(clientLocale) or "enUS"
    else
        target = normalizedPref
    end

    -- 1. Cargar siempre el idioma base en inglés
    local base = SpeedometerLocales["enUS"]
    if type(base) == "table" then
        for k, v in pairs(base) do
            L[k] = v
        end
    end

    -- 2. Sobrescribir con el idioma activo si existe
    if target ~= "enUS" and type(SpeedometerLocales[target]) == "table" then
        for k, v in pairs(SpeedometerLocales[target]) do
            L[k] = v
        end
        activeLocaleCode = target
    else
        activeLocaleCode = "enUS"
    end
end

ApplyLocale("auto")

local CATEGORY_ICONS = {
    combat    = "Interface\\Icons\\Ability_Warrior_BattleShout",
    ghost     = "Interface\\Icons\\Ability_Rogue_FeignDeath",
    bank      = "Interface\\Icons\\INV_Misc_Coin_02",
    merchant  = "Interface\\Icons\\INV_Misc_Coin_01",
    auction   = "Interface\\Icons\\INV_Misc_Coin_03",
    crafting  = "Interface\\Icons\\Trade_Engineering",
    mail      = "Interface\\Icons\\INV_Letter_15",
    transport = "Interface\\Icons\\Spell_Arcane_PortalOrgrimmar",
    flying    = "Interface\\Icons\\Ability_Mount_Drake_Bronze",
    traveling = "Interface\\Icons\\Ability_Rogue_Sprint",
    gathering = "Interface\\Icons\\INV_Pick_02",
    eating    = "Interface\\Icons\\INV_Misc_Food_15",
    resting   = "Interface\\Icons\\Spell_Nature_Sleep",
    idle      = "Interface\\Icons\\INV_Misc_PocketWatch_01",
}

--------------------------------------------------------------------------------
-- 2. CONFIGURACIÓN Y UTILIDADES
--------------------------------------------------------------------------------
local BASE_SPEED = 7.0
local UI_REFRESH_INTERVAL = 0.1
local TITLE_HIDE_DELAY = 0.25
local GATHER_GRACE_SECONDS = 1.2
local CRAFT_GRACE_SECONDS = 0.8
local ADDON_TITLE = addon.title

local function PrintInfo(message)
    _G.print("|cff33ff99" .. ADDON_TITLE .. ":|r " .. tostring(message))
end

local function PrintError(message)
    _G.print("|cffff2020" .. ADDON_TITLE .. ":|r " .. tostring(message))
end

local CATEGORY_ORDER = {
    "combat", "ghost", "bank", "merchant", "auction", "crafting", "mail",
    "transport", "flying", "traveling", "gathering", "eating", "resting", "idle",
}

local CATEGORIES = {
    combat    = { labelKey = "CAT_COMBAT_LABEL",    tagKey = "CAT_COMBAT_TAG",    color = { 1.00, 0.15, 0.15 } },
    ghost     = { labelKey = "CAT_GHOST_LABEL",     tagKey = "CAT_GHOST_TAG",     color = { 0.60, 0.80, 1.00 } },
    bank      = { labelKey = "CAT_BANK_LABEL",      tagKey = "CAT_BANK_TAG",      color = { 1.00, 0.80, 0.00 } },
    merchant  = { labelKey = "CAT_MERCHANT_LABEL",  tagKey = "CAT_MERCHANT_TAG",  color = { 0.00, 1.00, 0.67 } },
    auction   = { labelKey = "CAT_AUCTION_LABEL",   tagKey = "CAT_AUCTION_TAG",   color = { 0.40, 0.80, 1.00 } },
    crafting  = { labelKey = "CAT_CRAFTING_LABEL",  tagKey = "CAT_CRAFTING_TAG",  color = { 1.00, 0.53, 0.00 } },
    mail      = { labelKey = "CAT_MAIL_LABEL",      tagKey = "CAT_MAIL_TAG",      color = { 0.87, 0.67, 1.00 } },
    transport = { labelKey = "CAT_TRANSPORT_LABEL", tagKey = "CAT_TRANSPORT_TAG", color = { 0.40, 0.87, 1.00 } },
    flying    = { labelKey = "CAT_FLYING_LABEL",    tagKey = "CAT_FLYING_TAG",    color = { 0.00, 0.80, 1.00 } },
    traveling = { labelKey = "CAT_TRAVELING_LABEL", tagKey = "CAT_TRAVELING_TAG", color = { 1.00, 1.00, 0.00 } },
    gathering = { labelKey = "CAT_GATHERING_LABEL", tagKey = "CAT_GATHERING_TAG", color = { 0.40, 1.00, 0.60 } },
    eating    = { labelKey = "CAT_EATING_LABEL",    tagKey = "CAT_EATING_TAG",    color = { 0.40, 0.87, 1.00 } },
    resting   = { labelKey = "CAT_RESTING_LABEL",   tagKey = "CAT_RESTING_TAG",   color = { 0.20, 1.00, 0.20 } },
    idle      = { labelKey = "CAT_IDLE_LABEL",      tagKey = "CAT_IDLE_TAG",      color = { 0.67, 0.67, 0.67 } },
}

local META_CATEGORY_ORDER = {
    "combat_death",
    "movement",
    "professions",
    "town_trade",
    "downtime",
}

local META_CATEGORIES = {
    combat_death = {
        labelKey = "META_COMBAT_DEATH_LABEL",
        fallback = "Combat & Death",
        color    = { 1.00, 0.22, 0.22 },
        children = { "combat", "ghost" },
    },
    movement = {
        labelKey = "META_MOVEMENT_LABEL",
        fallback = "Movement",
        color    = { 1.00, 0.90, 0.15 },
        children = { "traveling", "flying", "transport" },
    },
    professions = {
        labelKey = "META_PROFESSIONS_LABEL",
        fallback = "Professions",
        color    = { 0.25, 0.95, 0.55 },
        children = { "gathering", "crafting" },
    },
    town_trade = {
        labelKey = "META_TOWN_TRADE_LABEL",
        fallback = "Town & Trade",
        color    = { 1.00, 0.65, 0.10 },
        children = { "bank", "merchant", "auction", "mail" },
    },
    downtime = {
        labelKey = "META_DOWNTIME_LABEL",
        fallback = "Rest & Idle",
        color    = { 0.55, 0.78, 1.00 },
        children = { "eating", "resting", "idle" },
    },
}

local function GetCategoryMeta(key)
    local cfg = CATEGORIES[key] or CATEGORIES.idle
    return {
        label = L[cfg.labelKey],
        tag   = L[cfg.tagKey],
        color = cfg.color or { 0.7, 0.7, 0.7 },
    }
end

local function GetMetaCategoryInfo(metaKey)
    local cfg = META_CATEGORIES[metaKey] or META_CATEGORIES.downtime
    return {
        label    = L[cfg.labelKey],
        color    = cfg.color or { 0.7, 0.7, 0.7 },
        children = cfg.children or {},
    }
end

local GATHER_SPELL_IDS = {
    [8613]    = true, [8617]    = true, [8618]    = true, [10768]   = true, [1240952] = true,
    [2575]    = true, [2576]    = true, [3564]    = true, [10248]   = true, [2656]    = true,
    [2366]    = true, [2368]    = true, [3570]    = true, [11993]   = true, [28695]   = true,
    [7620]    = true, [7731]    = true, [7732]    = true, [18248]   = true, [33095]   = true,
}

local GATHER_KEYWORDS = {
    "mining", "minería", "mineria",
    "herbalism", "herboristería", "herboristeria", "botánica", "botanica",
    "skinning", "desuello", "desollar",
    "fishing", "pesca", "pescar",
    "gather", "gathering", "recolectar",
}

local EAT_DRINK_KEYWORDS = {
    "food", "drink", "refreshment", "mana biscuit",
    "comida", "bebida", "comer", "beber", "refrigerio",
}

local function CreateEmptyStats()
    return {
        combat = 0, ghost = 0, bank = 0, merchant = 0, auction = 0, crafting = 0, mail = 0,
        transport = 0, flying = 0, traveling = 0, gathering = 0, eating = 0, resting = 0, idle = 0,
    }
end

local IsSecret = Utils.IsSecret
local SafeCall = Utils.SafeCall
local SafeNumber = Utils.SafeNumber
local SafeString = Utils.SafeString
local MatchesKeywords = Utils.MatchesKeywords
local IsFrameVisible = Utils.IsFrameVisible
local GetClassVisuals = Utils.GetClassVisuals

local function IsInCombatSafe()
    return SafeCall(InCombatLockdown) and true or false
end

local function IsGatherSpellID(spellID)
    if type(spellID) ~= "number" or IsSecret(spellID) then
        return false
    end
    local ok, matched = pcall(function(id)
        return GATHER_SPELL_IDS[id] == true
    end, spellID)
    return ok and matched and true or false
end

local function ResolveSpellNameSafe(spellID)
    if type(spellID) ~= "number" or IsSecret(spellID) then
        return nil
    end
    if type(C_Spell) == "table" and type(C_Spell.GetSpellName) == "function" then
        local ok, name = pcall(C_Spell.GetSpellName, spellID)
        if ok and type(name) == "string" and not IsSecret(name) then
            return name
        end
    end
    if type(GetSpellInfo) == "function" then
        local ok, name = pcall(GetSpellInfo, spellID)
        if ok and type(name) == "string" and not IsSecret(name) then
            return name
        end
    end
    return nil
end

local function IsGatherSpellName(spellName)
    return MatchesKeywords(spellName, GATHER_KEYWORDS)
end

local function IsEatingOrDrinking()
    if type(C_UnitAuras) == "table" and type(C_UnitAuras.GetAuraDataByIndex) == "function" then
        for idx = 1, 40 do
            local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, "player", idx, "HELPFUL")
            if not ok or aura == nil then
                break
            end
            if type(aura) == "table" and not IsSecret(aura.name) then
                if MatchesKeywords(aura.name, EAT_DRINK_KEYWORDS) then
                    return true
                end
            end
        end
    elseif type(UnitBuff) == "function" then
        for idx = 1, 40 do
            local ok, buffName = pcall(UnitBuff, "player", idx)
            if not ok or buffName == nil then
                break
            end
            if MatchesKeywords(buffName, EAT_DRINK_KEYWORDS) then
                return true
            end
        end
    end
    return false
end

local function PlayStatsToggleSound(isExpanding)
    if type(PlaySound) ~= "function" then
        return
    end

    local soundRef = nil
    if type(SOUNDKIT) == "table" then
        if isExpanding then
            soundRef = SOUNDKIT.IG_MAIN_MENU_OPEN or SOUNDKIT.IG_CHARACTER_INFO_OPEN or SOUNDKIT.U_CHAT_SCROLL_BUTTON
        else
            soundRef = SOUNDKIT.IG_MAIN_MENU_CLOSE or SOUNDKIT.IG_CHARACTER_INFO_CLOSE or SOUNDKIT.U_CHAT_SCROLL_BUTTON
        end
    end

    if soundRef ~= nil then
        pcall(PlaySound, soundRef, "Master")
    end
end

local gatheringGraceTimer = 0
local craftGraceTimer = 0
local debugSpellMode = false

local function PrintDebug(message)
    if debugSpellMode then
        _G.print("|cff66ccff" .. ADDON_TITLE .. " debug:|r " .. tostring(message))
    end
end

local function TriggerGatherGrace(spellID, spellName)
    if IsGatherSpellID(spellID) or IsGatherSpellName(spellName) then
        gatheringGraceTimer = GATHER_GRACE_SECONDS
        return true
    end
    return false
end

local function IsActivelyGathering()
    if gatheringGraceTimer > 0 then
        return true
    end

    if type(UnitCastingInfo) == "function" then
        local ok, castName, _, _, _, _, _, _, castSpellID = pcall(UnitCastingInfo, "player")
        if ok and (IsGatherSpellID(castSpellID) or IsGatherSpellName(castName)) then
            return true
        end
    end

    if type(UnitChannelInfo) == "function" then
        local ok, chanName, _, _, _, _, _, chanSpellID = pcall(UnitChannelInfo, "player")
        if ok and (IsGatherSpellID(chanSpellID) or IsGatherSpellName(chanName)) then
            return true
        end
    end

    return false
end

local function IsActivelyCrafting()
    if craftGraceTimer > 0 then
        return true
    end

    if type(UnitCastingInfo) == "function" then
        local ok, castName = pcall(UnitCastingInfo, "player")
        if ok and castName ~= nil and not IsSecret(castName) then
            return true
        end
    end

    if type(UnitChannelInfo) == "function" then
        local ok, chanName = pcall(UnitChannelInfo, "player")
        if ok and chanName ~= nil and not IsSecret(chanName) then
            return true
        end
    end

    return false
end

local function GetCharacterKey()
    local name = SafeCall(UnitName, "player") or "Unknown"
    local realm = SafeCall(GetRealmName)
    if realm and realm ~= "" then
        return string.format("%s - %s", name, realm)
    end
    return name
end

local cachedDB, cachedStats, cachedCharKey

local function EnsureDB()
    local charKey = GetCharacterKey()
    local stats = addon and addon.charDB
    if type(stats) ~= "table" then
        error("Speedometer: Foundry character database is not initialized.")
    end
    if type(UnitClass) == "function" then
        local _, classToken = UnitClass("player")
        if type(classToken) == "string" and classToken ~= "" then
            stats.class = classToken
        end
    end
    for key in pairs(CATEGORIES) do
        if type(stats[key]) ~= "number" then
            stats[key] = 0
        end
    end

    cachedDB = addon.db and addon.db.sv
    cachedStats = stats
    local nativeHandles = addon and addon.db and addon.db:GetNativeHandles()
    cachedCharKey = nativeHandles and nativeHandles.charKey or charKey
    return cachedDB, cachedStats, cachedCharKey
end

local function FormatTime(seconds)
    local safeSec = SafeNumber(seconds, 0)
    local total = math.floor(math.max(0, safeSec))
    local d = math.floor(total / 86400)
    local h = math.floor((total % 86400) / 3600)
    local m = math.floor((total % 3600) / 60)
    local s = total % 60
    if d > 0 then
        if type(L.TIME_DHMS) == "string" and L.TIME_DHMS ~= "TIME_DHMS" then
            return string.format(L.TIME_DHMS, d, h, m, s)
        end
        return string.format("%d d %d h %d m %d s", d, h, m, s)
    elseif h > 0 then
        return string.format(L.TIME_HMS, h, m, s)
    elseif m > 0 then
        return string.format(L.TIME_MS, m, s)
    end
    return string.format(L.TIME_S, s)
end

local function FormatTimeHMS(seconds)
    local safeSec = SafeNumber(seconds, 0)
    local total = math.floor(math.max(0, safeSec))
    local h = math.floor(total / 3600)
    local m = math.floor((total % 3600) / 60)
    local s = total % 60
    if h > 0 then
        return string.format(L.TIME_HMS, h, m, s)
    elseif m > 0 then
        return string.format(L.TIME_MS, m, s)
    end
    return string.format(L.TIME_S, s)
end

local function IsOnTransport()
    return addon.Transport and addon.Transport:IsActive() or false
end

local function GetSpeedPercent()
    if type(GetUnitSpeed) ~= "function" then
        return 0
    end
    local ok, rawSpeed = pcall(GetUnitSpeed, "player")
    if not ok or type(rawSpeed) ~= "number" or IsSecret(rawSpeed) then
        return 0
    end
    local calcOk, pct = pcall(function(spd)
        return math.floor((spd / BASE_SPEED) * 100 + 0.5)
    end, rawSpeed)
    if not calcOk or type(pct) ~= "number" or IsSecret(pct) then
        return 0
    end
    return pct
end

local function IsMovingSpeed(speedPercent)
    if type(speedPercent) ~= "number" or IsSecret(speedPercent) then
        return false
    end
    local ok, moving = pcall(function(p)
        return p > 0
    end, speedPercent)
    return ok and moving and true or false
end

local forcedCategory = nil

local function ResolveCategoryKey(isMoving)
    if forcedCategory and isMoving then
        forcedCategory = nil
        return "traveling"
    end
    if forcedCategory then
        return forcedCategory
    end
    if IsInCombatSafe() then
        return "combat"
    end
    if SafeCall(UnitIsGhost, "player") then
        return "ghost"
    end
    if (IsFrameVisible(_G.TradeSkillFrame)
        or IsFrameVisible(_G.CraftFrame)
        or IsFrameVisible(_G.ProfessionsFrame))
        and IsActivelyCrafting() then
        return "crafting"
    end
    if IsFrameVisible(_G.BankFrame) then
        return "bank"
    end
    if IsFrameVisible(_G.AuctionHouseFrame)
        or IsFrameVisible(_G.AuctionFrame) then
        return "auction"
    end
    if IsFrameVisible(_G.MerchantFrame) then
        return "merchant"
    end
    if IsFrameVisible(_G.MailFrame) then
        return "mail"
    end
    if IsOnTransport() then
        return "transport"
    end
    if SafeCall(IsFlying) then
        return "flying"
    end
    if isMoving then
        return "traveling"
    end
    if IsActivelyGathering() then
        return "gathering"
    end
    if IsEatingOrDrinking() then
        return "eating"
    end
    if IsFrameVisible(_G.WorldMapFrame) then
        return "traveling"
    end
    if SafeCall(IsResting) then
        return "resting"
    end
    return "idle"
end

local function AddThinBorder(frame, r, g, b, a)
    local thing_size = 2
    local top = frame:CreateTexture(nil, "OVERLAY")
    top:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
    top:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)
    top:SetHeight(thing_size)
    top:SetColorTexture(r, g, b, a)

    local bottom = frame:CreateTexture(nil, "OVERLAY")
    bottom:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 0, 0)
    bottom:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
    bottom:SetHeight(thing_size)
    bottom:SetColorTexture(r, g, b, a)

    local left = frame:CreateTexture(nil, "OVERLAY")
    left:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, -1)
    left:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 0, 1)
    left:SetWidth(thing_size)
    left:SetColorTexture(r, g, b, a)

    local right = frame:CreateTexture(nil, "OVERLAY")
    right:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, -1)
    right:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 1)
    right:SetWidth(thing_size)
    right:SetColorTexture(r, g, b, a)

    local textures = { top, bottom, left, right }
    for i = 1, 4 do
        if textures[i].SetSnapToPixelGrid then
            textures[i]:SetSnapToPixelGrid(false)
            textures[i]:SetTexelSnappingBias(0)
        end
    end
end

local SPEEDOMETER_WIDTH = 192
local SPEEDOMETER_HEIGHT = 136

--------------------------------------------------------------------------------
-- 3. INTERFAZ: CONTENEDOR TRANSPARENTE, BARRA DE TÍTULO, MARCO HIJO Y HISTOGRAMA COMPACTO
--------------------------------------------------------------------------------
local mainFrame = CreateFrame("Frame", "SpeedometerFrame", UIParent)
mainFrame:SetSize(SPEEDOMETER_WIDTH, SPEEDOMETER_HEIGHT)
mainFrame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)

local panelWindow = F:RequireModule("Window", 1)
local isDraggingPanel = false
local leaveElapsed = 0

local function ResetPanelPosition()
    if IsInCombatSafe() then
        return false
    end
    panelWindow:Reset(mainFrame)
    return true
end

local statsViewMode = "CHARACTER" -- "CHARACTER" | "ALL" | "COMPARE"
local selectedStatsCharKey = nil
local comparisonStatsCharKey = nil

local function GetFoundryCharacterStore()
    if addon and addon.db and type(addon.db.sv) == "table"
        and type(addon.db.sv.char) == "table" then
        return addon.db.sv.char
    end
    return nil
end

local function GetSortedCharacterKeys()
    EnsureDB()
    local characters = GetFoundryCharacterStore()
    local keys = {}
    if type(characters) == "table" then
        for k, v in pairs(characters) do
            if type(k) == "string" and type(v) == "table" then
                keys[#keys + 1] = k
            end
        end
    end
    table.sort(keys)
    return keys
end

local function GetActiveHistogramStats()
    local _, currentStats, currentCharKey = EnsureDB()
    local characters = GetFoundryCharacterStore()
    if type(characters) ~= "table" then
        return currentStats, currentCharKey
    end

    if statsViewMode == "ALL" then
        local sumStats = CreateEmptyStats()
        for charKey, charData in pairs(characters) do
            if type(charData) == "table" then
                if charKey == currentCharKey then
                    charData = currentStats
                end
                for i = 1, #CATEGORY_ORDER do
                    local catKey = CATEGORY_ORDER[i]
                    sumStats[catKey] = sumStats[catKey] + math.max(0, SafeNumber(charData[catKey], 0))
                end
            end
        end
        return sumStats, "ALL"
    end

    local targetKey = selectedStatsCharKey or currentCharKey
    if type(characters[targetKey]) ~= "table" then
        targetKey = currentCharKey
        selectedStatsCharKey = currentCharKey
    end
    if targetKey == currentCharKey then
        return currentStats, targetKey
    end
    return characters[targetKey] or currentStats, targetKey
end

local function ShowTitleBarOnHover()
    leaveElapsed = 0
    if mainFrame:IsShown() then
        mainFrame.titleBar:Show()
    end
end

mainFrame.titleBar = CreateFrame("Frame", "SpeedometerTitleBar", mainFrame)
mainFrame.titleBar:SetPoint("TOPLEFT", mainFrame, "TOPLEFT", 0, 0)
mainFrame.titleBar:SetPoint("TOPRIGHT", mainFrame, "TOPRIGHT", 0, 0)
mainFrame.titleBar:SetHeight(24)
mainFrame.titleBar:EnableMouse(true)
mainFrame.titleBar:RegisterForDrag("LeftButton")
mainFrame.titleBar:Hide()

mainFrame.titleBar.bg = mainFrame.titleBar:CreateTexture(nil, "BACKGROUND")
mainFrame.titleBar.bg:SetAllPoints(mainFrame.titleBar)
mainFrame.titleBar.bg:SetColorTexture(0.07, 0.08, 0.10, 0.92)

mainFrame.titleBar.accent = mainFrame.titleBar:CreateTexture(nil, "BORDER")
mainFrame.titleBar.accent:SetPoint("TOPLEFT", mainFrame.titleBar, "TOPLEFT", 0, 0)
mainFrame.titleBar.accent:SetPoint("TOPRIGHT", mainFrame.titleBar, "TOPRIGHT", 0, 0)
mainFrame.titleBar.accent:SetHeight(2)
mainFrame.titleBar.accent:SetColorTexture(0.82, 0.68, 0.25, 0.85)

mainFrame.titleText = mainFrame.titleBar:CreateFontString(nil, "OVERLAY", "GameFontNormal")
mainFrame.titleText:SetPoint("LEFT", mainFrame.titleBar, "LEFT", 8, 0)
mainFrame.titleText:SetText(ADDON_TITLE)

-- Ventana auxiliar ultra-compacta de histograma vertical (sin etiquetas bajo las barras)
local META_COL_WIDTH = 26
local META_COL_SPACING = 2
local META_BAR_WIDTH = 19
local META_BAR_MAX_HEIGHT = 82
local HISTOGRAM_WIDTH = (#META_CATEGORY_ORDER * META_COL_WIDTH) + ((#META_CATEGORY_ORDER - 1) * META_COL_SPACING) + 18
local HISTOGRAM_HEIGHT = SPEEDOMETER_HEIGHT

local statsFrame = CreateFrame("Frame", "SpeedometerStatsFrame", mainFrame)
statsFrame:SetSize(HISTOGRAM_WIDTH, HISTOGRAM_HEIGHT)
statsFrame:SetPoint("TOPLEFT", mainFrame, "TOPRIGHT", 4, 0)
statsFrame:EnableMouse(true)
statsFrame:Hide()

statsFrame.bg = statsFrame:CreateTexture(nil, "BACKGROUND")
statsFrame.bg:SetAllPoints(statsFrame)
statsFrame.bg:SetColorTexture(0.07, 0.08, 0.10, 0.94)
AddThinBorder(statsFrame, 0.24, 0.27, 0.32, 0.90)


statsFrame.headerText = statsFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
statsFrame.headerText:SetPoint("TOPLEFT", statsFrame, "TOPLEFT", 10, -8)
statsFrame.headerText:SetText(L.STATS_TITLE)

statsFrame.totalHeaderText = statsFrame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
statsFrame.totalHeaderText:SetPoint("TOPLEFT", statsFrame.headerText, "BOTTOMLEFT", 0, -2)
statsFrame.totalHeaderText:SetText(string.format(L.STATS_TOTAL_LABEL, FormatTime(0)))

local metaColumns = {}
local comparisonColumns = {}

local function SyncStatsToggleButton()
    if not mainFrame.statsBtn then
        return
    end
    if statsFrame:IsShown() then
        mainFrame.statsBtn:SetText("<<")
    else
        mainFrame.statsBtn:SetText(">>")
    end
end

local function RefreshStatsHistogram(stats)
    if not statsFrame:IsShown() then
        return
    end

    if statsViewMode == "COMPARE" and comparisonStatsCharKey then
        local _, currentStats, currentCharKey = EnsureDB()
        local characters = GetFoundryCharacterStore()
        local comparisonStats = characters and characters[comparisonStatsCharKey]
        if type(comparisonStats) ~= "table" then
            statsViewMode = "CHARACTER"
        else
            statsFrame.headerText:SetText(string.format(
                L.STATS_COMPARE_TITLE,
                tostring(currentCharKey),
                tostring(comparisonStatsCharKey)
            ))
            statsFrame.scopeBtn.text:SetText("A/B")
            for i = 1, #META_CATEGORY_ORDER do
                local metaKey = META_CATEGORY_ORDER[i]
                if metaColumns[metaKey] then
                    metaColumns[metaKey]:Hide()
                end
            end

            local totalA = 0
            local totalB = 0
            local valuesA = {}
            local valuesB = {}
            local maxValue = 0

            for i = 1, #META_CATEGORY_ORDER do
                local metaKey = META_CATEGORY_ORDER[i]
                local mInfo = GetMetaCategoryInfo(metaKey)
                local valueA = 0
                local valueB = 0
                for c = 1, #mInfo.children do
                    local childKey = mInfo.children[c]
                    valueA = valueA + math.max(0, SafeNumber(currentStats[childKey], 0))
                    valueB = valueB + math.max(0, SafeNumber(comparisonStats[childKey], 0))
                end
                valuesA[metaKey] = valueA
                valuesB[metaKey] = valueB
                totalA = totalA + valueA
                totalB = totalB + valueB
                maxValue = math.max(maxValue, valueA, valueB)
            end

            statsFrame.totalHeaderText:SetText(string.format(
                L.STATS_COMPARE_TOTAL,
                FormatTime(totalA),
                FormatTime(totalB)
            ))

            for i = 1, #META_CATEGORY_ORDER do
                local metaKey = META_CATEGORY_ORDER[i]
                local col = comparisonColumns[metaKey]
                local mInfo = GetMetaCategoryInfo(metaKey)
                local valueA = valuesA[metaKey] or 0
                local valueB = valuesB[metaKey] or 0
                if col then
                    col.barA:SetHeight(math.max(0.01, maxValue > 0 and (valueA / maxValue) * META_BAR_MAX_HEIGHT or 0.01))
                    col.barB:SetHeight(math.max(0.01, maxValue > 0 and (valueB / maxValue) * META_BAR_MAX_HEIGHT or 0.01))
                    col.barA:SetColorTexture(mInfo.color[1], mInfo.color[2], mInfo.color[3], 0.95)
                    col.barB:SetColorTexture(
                        (mInfo.color[1] * 0.55) + 0.20,
                        (mInfo.color[2] * 0.55) + 0.20,
                        (mInfo.color[3] * 0.55) + 0.20,
                        0.95
                    )
                    col.valueA = valueA
                    col.valueB = valueB
                    col.label = mInfo.label
                    col:Show()
                end
                if metaColumns[metaKey] then
                    metaColumns[metaKey]:Hide()
                end
            end
            return
        end
    end

    local resolvedStats, scopeLabel = GetActiveHistogramStats()
    local targetStats = stats or resolvedStats
    if not targetStats then
        _, targetStats = EnsureDB()
    end

    if statsFrame.scopeBtn and statsFrame.scopeBtn.text then
        if scopeLabel == "ALL" then
            statsFrame.scopeBtn.text:SetText("ALL")
        else
            local shortName = tostring(scopeLabel):match("^[^%-]+") or tostring(scopeLabel)
            shortName = strtrim(shortName)
            statsFrame.scopeBtn.text:SetText(string.sub(shortName, 1, 3))
        end
    end

    statsFrame.headerText:SetText(L.STATS_TITLE)
    statsFrame.totalHeaderText:SetText(string.format(L.STATS_TOTAL_LABEL, FormatTime(0)))
    for i = 1, #META_CATEGORY_ORDER do
        local metaKey = META_CATEGORY_ORDER[i]
        if comparisonColumns[metaKey] then
            comparisonColumns[metaKey]:Hide()
        end
    end

    local totalSeconds = 0
    local metaSeconds = {}

    for i = 1, #META_CATEGORY_ORDER do
        local metaKey = META_CATEGORY_ORDER[i]
        local mInfo = GetMetaCategoryInfo(metaKey)
        local sum = 0
        for c = 1, #mInfo.children do
            local childKey = mInfo.children[c]
            sum = sum + math.max(0, SafeNumber(targetStats[childKey], 0))
        end
        metaSeconds[metaKey] = sum
        totalSeconds = totalSeconds + sum
    end

    statsFrame.totalHeaderText:SetText(string.format(L.STATS_TOTAL_LABEL, FormatTime(totalSeconds)))

    local maxPct = 0
    local metaPcts = {}

    for i = 1, #META_CATEGORY_ORDER do
        local metaKey = META_CATEGORY_ORDER[i]
        local val = metaSeconds[metaKey] or 0
        local pct = 0
        if totalSeconds > 0 then
            pct = (val / totalSeconds) * 100
        end
        metaPcts[metaKey] = pct
        if pct > maxPct then
            maxPct = pct
        end
    end

    for i = 1, #META_CATEGORY_ORDER do
        local metaKey = META_CATEGORY_ORDER[i]
        local mInfo = GetMetaCategoryInfo(metaKey)
        local col = metaColumns[metaKey]
        if col then
            local val = metaSeconds[metaKey] or 0
            local pct = metaPcts[metaKey] or 0

            local ratio = 0
            if maxPct > 0 then
                ratio = pct / maxPct
            end

            local fillHeight = ratio * META_BAR_MAX_HEIGHT
            if fillHeight < 0.01 then
                fillHeight = 0.01
            end

            col.currentPct = pct
            col.currentSeconds = val
            col.barFill:SetColorTexture(mInfo.color[1], mInfo.color[2], mInfo.color[3], 0.90)
            col.barFill:SetHeight(fillHeight)
            col.pctText:SetText(string.format("%.0f%%", pct))
        end
    end
end

statsFrame.closeBtn = CreateFrame("Button", nil, statsFrame, "UIPanelCloseButton")
statsFrame.closeBtn:SetPoint("TOPRIGHT", statsFrame, "TOPRIGHT", 1, 1)
statsFrame.closeBtn:SetScale(0.76)
statsFrame.closeBtn:SetScript("OnClick", function()
    statsFrame:Hide()
    SyncStatsToggleButton()
    PlayStatsToggleSound(false)
end)

local CLASS_ICON_TEXTURE = "Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES"

statsFrame.charMenu = CreateFrame("Frame", "SpeedometerCharMenu", statsFrame)
statsFrame.charMenu:SetPoint("TOPLEFT", statsFrame, "TOPRIGHT", 28, 0)
statsFrame.charMenu:SetSize(148, 40)
statsFrame.charMenu:EnableMouse(true)
statsFrame.charMenu:SetFrameStrata("DIALOG")
statsFrame.charMenu:Hide()

statsFrame.charMenu.bg = statsFrame.charMenu:CreateTexture(nil, "BACKGROUND")
statsFrame.charMenu.bg:SetAllPoints(statsFrame.charMenu)
statsFrame.charMenu.bg:SetColorTexture(0.07, 0.08, 0.10, 0.96)
AddThinBorder(statsFrame.charMenu, 0.38, 0.33, 0.18, 0.95)

statsFrame.charMenu.buttons = {}

statsFrame:HookScript("OnHide", function()
    if statsFrame.charMenu then
        statsFrame.charMenu:Hide()
    end
end)

local function RebuildCharacterMenu()
    local menu = statsFrame.charMenu
    EnsureDB()
    local characters = GetFoundryCharacterStore()
    local keys = GetSortedCharacterKeys()
    local _, activeScope = GetActiveHistogramStats()

    local entries = {}
    for i = 1, #keys do
        local cKey = keys[i]
        local cData = characters and characters[cKey]
        entries[#entries + 1] = {
            scope = cKey,
            label = cKey,
            classToken = type(cData) == "table" and cData.class or nil,
            isAll = false,
        }
    end
    entries[#entries + 1] = {
        scope = "ALL",
        label = L.STATS_SCOPE_ALL_SHORT,
        isAll = true,
    }

    local rowHeight = 20
    local rowSpacing = 3
    local pad = 5

    for i = 1, #entries do
        local entry = entries[i]
        local btn = menu.buttons[i]
        if not btn then
            btn = CreateFrame("Button", nil, menu)
            btn:SetHeight(rowHeight)
            btn:EnableMouse(true)

            btn.bg = btn:CreateTexture(nil, "BACKGROUND")
            btn.bg:SetAllPoints(btn)
            AddThinBorder(btn, 0.24, 0.27, 0.32, 0.85)

            btn.icon = btn:CreateTexture(nil, "ARTWORK")
            btn.icon:SetSize(14, 14)
            btn.icon:SetPoint("LEFT", btn, "LEFT", 5, 0)

            btn.text = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            btn.text:SetPoint("LEFT", btn.icon, "RIGHT", 5, 0)
            btn.text:SetPoint("RIGHT", btn, "RIGHT", -5, 0)
            btn.text:SetJustifyH("LEFT")
            btn.text:SetWordWrap(false)

            btn:SetScript("OnEnter", function(self)
                self.bg:SetColorTexture(0.28, 0.12, 0.12, 0.95)
                ShowTitleBarOnHover()
            end)
            btn:SetScript("OnLeave", function(self)
                if self.isSelected then
                    self.bg:SetColorTexture(0.24, 0.10, 0.10, 0.92)
                else
                    self.bg:SetColorTexture(0.12, 0.13, 0.16, 0.90)
                end
            end)
            btn:SetScript("OnClick", function(self)
                if self.targetScope == "ALL" then
                    statsViewMode = "ALL"
                else
                    statsViewMode = "CHARACTER"
                    selectedStatsCharKey = self.targetScope
                end
                menu:Hide()
                RefreshStatsHistogram()
            end)

            menu.buttons[i] = btn
        end

        btn:ClearAllPoints()
        btn:SetPoint("TOPLEFT", menu, "TOPLEFT", pad, -pad - ((i - 1) * (rowHeight + rowSpacing)))
        btn:SetPoint("TOPRIGHT", menu, "TOPRIGHT", -pad, -pad - ((i - 1) * (rowHeight + rowSpacing)))

        btn.targetScope = entry.scope
        btn.isSelected = (activeScope == entry.scope)

        if btn.isSelected then
            btn.bg:SetColorTexture(0.24, 0.10, 0.10, 0.92)
        else
            btn.bg:SetColorTexture(0.12, 0.13, 0.16, 0.90)
        end

        if entry.isAll then
            btn.icon:SetTexture("Interface\\Icons\\Spell_ChargePositive")
            btn.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            btn.text:SetTextColor(1.00, 0.82, 0.10)
            btn.text:SetText(entry.label)
        else
            local coords, classColor = GetClassVisuals(entry.classToken)
            if coords then
                btn.icon:SetTexture(CLASS_ICON_TEXTURE)
                btn.icon:SetTexCoord(coords[1], coords[2], coords[3], coords[4])
            else
                btn.icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
                btn.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            end
            if classColor then
                btn.text:SetTextColor(classColor.r, classColor.g, classColor.b)
            else
                btn.text:SetTextColor(0.90, 0.90, 0.90)
            end
            btn.text:SetText(entry.label)
        end

        btn:Show()
    end

    for j = #entries + 1, #menu.buttons do
        menu.buttons[j]:Hide()
    end

    local totalHeight = (pad * 2) + (#entries * rowHeight) + (math.max(0, #entries - 1) * rowSpacing)
    menu:SetHeight(totalHeight)
end

-- Pestaña lateral derecha para desplegar el selector de personaje / ALL
statsFrame.scopeBtn = CreateFrame("Button", nil, statsFrame)
statsFrame.scopeBtn:SetSize(30, 24)
statsFrame.scopeBtn:SetPoint("TOPLEFT", statsFrame, "TOPRIGHT", 1, -28)
statsFrame.scopeBtn:EnableMouse(true)

statsFrame.scopeBtn.bg = statsFrame.scopeBtn:CreateTexture(nil, "BACKGROUND")
statsFrame.scopeBtn.bg:SetAllPoints(statsFrame.scopeBtn)
statsFrame.scopeBtn.bg:SetColorTexture(0.07, 0.08, 0.10, 0.94)

statsFrame.scopeBtn.border = {}
local scopeBorderSize = 2
local scopeBorderParts = {
    { "TOPLEFT", "TOPLEFT", "TOPRIGHT", "TOPRIGHT", "height" },
    { "BOTTOMLEFT", "BOTTOMLEFT", "BOTTOMRIGHT", "BOTTOMRIGHT", "height" },
    { "TOPLEFT", "TOPLEFT", "BOTTOMLEFT", "BOTTOMLEFT", "width" },
    { "TOPRIGHT", "TOPRIGHT", "BOTTOMRIGHT", "BOTTOMRIGHT", "width" },
}
for i = 1, #scopeBorderParts do
    local part = scopeBorderParts[i]
    local texture = statsFrame.scopeBtn:CreateTexture(nil, "OVERLAY")
    texture:SetPoint(part[1], statsFrame.scopeBtn, part[2], 0, 0)
    texture:SetPoint(part[3], statsFrame.scopeBtn, part[4], 0, 0)
    if part[5] == "height" then
        texture:SetHeight(scopeBorderSize)
    else
        texture:SetWidth(scopeBorderSize)
    end
    statsFrame.scopeBtn.border[i] = texture
end

local function SetScopeButtonColors(background, border)
    statsFrame.scopeBtn.bg:SetColorTexture(background[1], background[2], background[3], background[4])
    for i = 1, #statsFrame.scopeBtn.border do
        statsFrame.scopeBtn.border[i]:SetColorTexture(border[1], border[2], border[3], border[4])
    end
end

SetScopeButtonColors({ 0.07, 0.08, 0.10, 0.94 }, { 0.82, 0.68, 0.25, 0.90 })

statsFrame.scopeBtn.text = statsFrame.scopeBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
statsFrame.scopeBtn.text:SetPoint("CENTER", statsFrame.scopeBtn, "CENTER", 0, 0)
statsFrame.scopeBtn.text:SetText("PJ")

statsFrame.scopeBtn:SetScript("OnEnter", function(self)
    SetScopeButtonColors({ 0.14, 0.17, 0.22, 0.96 }, { 1.00, 0.82, 0.30, 1.00 })
    ShowTitleBarOnHover()
    if type(GameTooltip) == "table" and type(GameTooltip.SetOwner) == "function" then
        local _, scopeLabel = GetActiveHistogramStats()
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(L.STATS_SCOPE_TITLE, 1.0, 0.82, 0.20)
        if scopeLabel == "ALL" then
            GameTooltip:AddLine(L.STATS_SCOPE_ALL, 0.85, 0.95, 1.0)
        else
            GameTooltip:AddLine(tostring(scopeLabel), 0.85, 0.95, 1.0)
        end
        GameTooltip:AddLine(L.STATS_SCOPE_HINT, 0.65, 0.65, 0.65)
        GameTooltip:Show()
    end
end)

statsFrame.scopeBtn:SetScript("OnLeave", function(self)
    SetScopeButtonColors({ 0.07, 0.08, 0.10, 0.94 }, { 0.82, 0.68, 0.25, 0.90 })
    if type(GameTooltip) == "table" and type(GameTooltip.Hide) == "function" then
        GameTooltip:Hide()
    end
end)

statsFrame.scopeBtn:SetScript("OnClick", function()
    if statsFrame.charMenu:IsShown() then
        statsFrame.charMenu:Hide()
    else
        RebuildCharacterMenu()
        statsFrame.charMenu:Show()
    end
end)

-- Línea base horizontal del histograma vertical
statsFrame.baseline = statsFrame:CreateTexture(nil, "BORDER")
statsFrame.baseline:SetPoint("BOTTOMLEFT", statsFrame, "BOTTOMLEFT", 9, 8)
statsFrame.baseline:SetSize(HISTOGRAM_WIDTH - 18, 1)
statsFrame.baseline:SetColorTexture(0.45, 0.45, 0.45, 0.85)

for i = 1, #META_CATEGORY_ORDER do
    local metaKey = META_CATEGORY_ORDER[i]
    local mInfo = GetMetaCategoryInfo(metaKey)
    local xOffset = 9 + ((i - 1) * (META_COL_WIDTH + META_COL_SPACING))

    local col = CreateFrame("Frame", nil, statsFrame)
    col:SetSize(META_COL_WIDTH, META_BAR_MAX_HEIGHT + 14)
    col:SetPoint("BOTTOMLEFT", statsFrame.baseline, "TOPLEFT", xOffset - 9, 1)
    col:EnableMouse(true)

    col.barFill = col:CreateTexture(nil, "ARTWORK")
    col.barFill:SetPoint("BOTTOM", col, "BOTTOM", 0, 0)
    col.barFill:SetSize(META_BAR_WIDTH, 0.01)
    col.barFill:SetColorTexture(mInfo.color[1], mInfo.color[2], mInfo.color[3], 0.90)

    col.pctText = col:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    col.pctText:SetPoint("BOTTOM", col.barFill, "TOP", 0, 2)
    col.pctText:SetJustifyH("CENTER")
    col.pctText:SetText("0%")

    col.metaKey = metaKey
    col.currentPct = 0
    col.currentSeconds = 0

    col:SetScript("OnEnter", function(self)
        local currentMeta = GetMetaCategoryInfo(self.metaKey)
        local targetStats = GetActiveHistogramStats()
        if type(GameTooltip) == "table" and type(GameTooltip.SetOwner) == "function" then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(currentMeta.label, currentMeta.color[1], currentMeta.color[2], currentMeta.color[3])
            GameTooltip:AddLine(
                string.format(L.STATS_ROW_FORMAT, self.currentPct, FormatTime(self.currentSeconds)),
                1.0, 1.0, 1.0
            )
            for c = 1, #currentMeta.children do
                local childKey = currentMeta.children[c]
                local childMeta = GetCategoryMeta(childKey)
                local childSec = math.max(0, SafeNumber(targetStats[childKey], 0))
                GameTooltip:AddLine(
                    string.format("  %s: %s", childMeta.label, FormatTime(childSec)),
                    0.82, 0.82, 0.82
                )
            end
            GameTooltip:Show()
        end
    end)

    col:SetScript("OnLeave", function()
        if type(GameTooltip) == "table" and type(GameTooltip.Hide) == "function" then
            GameTooltip:Hide()
        end
    end)

    metaColumns[metaKey] = col
end

for i = 1, #META_CATEGORY_ORDER do
    local metaKey = META_CATEGORY_ORDER[i]
    local mInfo = GetMetaCategoryInfo(metaKey)
    local xOffset = 9 + ((i - 1) * (META_COL_WIDTH + META_COL_SPACING))

    local col = CreateFrame("Frame", nil, statsFrame)
    col:SetSize(META_COL_WIDTH, META_BAR_MAX_HEIGHT + 14)
    col:SetPoint("BOTTOMLEFT", statsFrame.baseline, "TOPLEFT", xOffset - 9, 1)
    col:EnableMouse(true)
    col:Hide()

    col.barA = col:CreateTexture(nil, "ARTWORK")
    col.barA:SetPoint("BOTTOM", col, "BOTTOM", -5, 0)
    col.barA:SetSize(8, 0.01)
    col.barA:SetColorTexture(mInfo.color[1], mInfo.color[2], mInfo.color[3], 0.95)

    col.barB = col:CreateTexture(nil, "ARTWORK")
    col.barB:SetPoint("BOTTOM", col, "BOTTOM", 5, 0)
    col.barB:SetSize(8, 0.01)
    col.barB:SetColorTexture(
        (mInfo.color[1] * 0.55) + 0.20,
        (mInfo.color[2] * 0.55) + 0.20,
        (mInfo.color[3] * 0.55) + 0.20,
        0.95
    )

    col.metaKey = metaKey
    col.valueA = 0
    col.valueB = 0
    col.label = mInfo.label

    col:SetScript("OnEnter", function(self)
        if type(GameTooltip) == "table" and type(GameTooltip.SetOwner) == "function" then
            local currentMeta = GetMetaCategoryInfo(self.metaKey)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(self.label, currentMeta.color[1], currentMeta.color[2], currentMeta.color[3])
            GameTooltip:AddLine(
                string.format(L.STATS_COMPARE_PLAYER_A, FormatTime(self.valueA)),
                currentMeta.color[1],
                currentMeta.color[2],
                currentMeta.color[3]
            )
            GameTooltip:AddLine(
                string.format(L.STATS_COMPARE_PLAYER_B, FormatTime(self.valueB)),
                (currentMeta.color[1] * 0.55) + 0.20,
                (currentMeta.color[2] * 0.55) + 0.20,
                (currentMeta.color[3] * 0.55) + 0.20
            )
            GameTooltip:Show()
        end
    end)

    col:SetScript("OnLeave", function()
        if type(GameTooltip) == "table" and type(GameTooltip.Hide) == "function" then
            GameTooltip:Hide()
        end
    end)

    comparisonColumns[metaKey] = col
end

local function SetPanelVisible(visible)
    EnsureDB()
    addon.profileDB.shown = visible and true or false
    if addon.profileDB.shown then
        mainFrame:Show()
    else
        statsFrame:Hide()
        SyncStatsToggleButton()
        mainFrame.titleBar:Hide()
        mainFrame:Hide()
    end

end

local minimapIconData

local function SetupMinimapIcon()
    if minimapIconData then
        return
    end

    EnsureDB()
    if type(addon.globalDB.minimap) ~= "table" then
        addon.globalDB.minimap = {
            hide = false,
            minimapPos = 220,
        }
    end

    local dataBroker = LibStub("LibDataBroker-1.1")
    local dbIcon = LibStub("LibDBIcon-1.0")
    minimapIconData = dataBroker:NewDataObject(addonName, {
        type = "launcher",
        text = ADDON_TITLE,
        icon = "Interface\\Icons\\INV_Misc_PocketWatch_01",
        OnClick = function(_, button)
            if button == "LeftButton" then
                SetPanelVisible(not addon.profileDB.shown)
            end
        end,
        OnTooltipShow = function(tooltip)
            tooltip:AddLine(ADDON_TITLE)
            tooltip:AddLine(L.MINIMAP_TOOLTIP)
        end,
    })
    dbIcon:Register(addonName, minimapIconData, addon.globalDB.minimap)
end

mainFrame.closeBtn = CreateFrame("Button", nil, mainFrame.titleBar, "UIPanelCloseButton")
mainFrame.closeBtn:SetPoint("RIGHT", mainFrame.titleBar, "RIGHT", 2, 0)
mainFrame.closeBtn:SetScript("OnClick", function()
    SetPanelVisible(false)
end)

-- Marco secundario visible (hijo del principal) con borde fino, jerarquía tipográfica y botón [>> / <<] al pie
mainFrame.contentFrame = CreateFrame("Frame", "SpeedometerContentFrame", mainFrame)
mainFrame.contentFrame:SetPoint("TOPLEFT", mainFrame.titleBar, "BOTTOMLEFT", 0, -2)
mainFrame.contentFrame:SetPoint("BOTTOMRIGHT", mainFrame, "BOTTOMRIGHT", 0, 0)
mainFrame.contentFrame:EnableMouse(true)

mainFrame.contentFrame.bg = mainFrame.contentFrame:CreateTexture(nil, "BACKGROUND")
mainFrame.contentFrame.bg:SetAllPoints(mainFrame.contentFrame)
mainFrame.contentFrame.bg:SetColorTexture(0.06, 0.07, 0.09, 0.94)
AddThinBorder(mainFrame.contentFrame, 0.82, 0.68, 0.25, 0.65)

mainFrame.statusIcon = mainFrame.contentFrame:CreateTexture(nil, "ARTWORK")
mainFrame.statusIcon:SetSize(34, 34)
mainFrame.statusIcon:SetPoint("TOPLEFT", mainFrame.contentFrame, "TOPLEFT", 10, -9)
mainFrame.statusIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

mainFrame.speedText = mainFrame.contentFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
mainFrame.speedText:SetPoint("TOP", mainFrame.contentFrame, "TOP", 22, -9)
mainFrame.speedText:SetJustifyH("CENTER")
mainFrame.speedText:SetText("0%")

mainFrame.statusText = mainFrame.contentFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
mainFrame.statusText:SetPoint("TOP", mainFrame.speedText, "BOTTOM", 0, -8) --ghd
mainFrame.statusText:SetJustifyH("CENTER")
mainFrame.statusText:SetText(GetCategoryMeta("idle").tag)

mainFrame.divider = mainFrame.contentFrame:CreateTexture(nil, "ARTWORK")
mainFrame.divider:SetPoint("TOP", mainFrame.contentFrame, "TOP", 0, -51) --ghd
mainFrame.divider:SetSize(mainFrame.contentFrame:GetWidth() - 24, 1)
mainFrame.divider:SetColorTexture(0.20, 0.23, 0.28, 0.65)

mainFrame.activeTimeText = mainFrame.contentFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
mainFrame.activeTimeText:SetPoint("TOP", mainFrame.divider, "BOTTOM", 0, -6)
mainFrame.activeTimeText:SetText(string.format(L.UI_CURRENT, FormatTime(0)))

mainFrame.sessionTimeText = mainFrame.contentFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
mainFrame.sessionTimeText:SetPoint("TOP", mainFrame.activeTimeText, "BOTTOM", 0, -3)
mainFrame.sessionTimeText:SetText(string.format(L.UI_SESSION, FormatTime(0)))

mainFrame.totalTimeText = mainFrame.contentFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
mainFrame.totalTimeText:SetPoint("TOP", mainFrame.sessionTimeText, "BOTTOM", 0, -4)
mainFrame.totalTimeText:SetTextColor(0.78, 0.84, 0.90, 1)
mainFrame.totalTimeText:SetText(string.format(L.UI_TOTAL, FormatTime(0)))

-- Botón de panel al pie del marco principal para abrir/cerrar el histograma de meta-categorías
mainFrame.statsBtn = CreateFrame(
    "Button",
    "SpeedometerStatsToggleBtn",
    mainFrame.contentFrame,
    "UIPanelButtonTemplate"
)
mainFrame.statsBtn:SetSize(30, 24)
mainFrame.statsBtn:SetPoint("BOTTOMRIGHT", mainFrame.contentFrame, "BOTTOMRIGHT", -6, 6)
mainFrame.statsBtn:EnableMouse(true)
mainFrame.statsBtn:SetText(">>")

mainFrame.statsBtn:SetScript("OnEnter", function(self)
    ShowTitleBarOnHover()
    if type(GameTooltip) == "table" and type(GameTooltip.SetOwner) == "function" then
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        if statsFrame:IsShown() then
            GameTooltip:SetText(L.STATS_TOGGLE_HIDE, 1.0, 0.82, 0.20)
        else
            GameTooltip:SetText(L.STATS_TOGGLE_SHOW, 1.0, 0.82, 0.20)
        end
        GameTooltip:Show()
    end
end)
mainFrame.statsBtn:SetScript("OnLeave", function(self)
    if type(GameTooltip) == "table" and type(GameTooltip.Hide) == "function" then
        GameTooltip:Hide()
    end
end)
mainFrame.statsBtn:SetScript("OnClick", function()
    if statsFrame:IsShown() then
        statsFrame:Hide()
        PlayStatsToggleSound(false)
    else
        statsFrame:Show()
        PlayStatsToggleSound(true)
        RefreshStatsHistogram()
    end
    SyncStatsToggleButton()
end)

local function IsCursorOverControls()
    if not mainFrame:IsShown() then
        return false
    end
    local overMain = mainFrame:IsMouseOver()
    local overBar = mainFrame.titleBar:IsMouseOver()
    local overContent = mainFrame.contentFrame:IsMouseOver()
    local overClose = mainFrame.closeBtn:IsMouseOver()
    local overStatsBtn = mainFrame.statsBtn:IsMouseOver()
    local overStatsFrame = statsFrame:IsShown() and statsFrame:IsMouseOver()
    local overStatsClose = statsFrame:IsShown() and statsFrame.closeBtn:IsMouseOver()
    local overScopeBtn = statsFrame:IsShown() and statsFrame.scopeBtn and statsFrame.scopeBtn:IsMouseOver()
    local overCharMenu = statsFrame:IsShown() and statsFrame.charMenu and statsFrame.charMenu:IsShown() and statsFrame.charMenu:IsMouseOver()
    return (overMain or overBar or overContent or overClose or overStatsBtn or overStatsFrame or overStatsClose or overScopeBtn or overCharMenu) and true or false
end

mainFrame.titleBar:SetScript("OnUpdate", function(self, elapsed)
    if not elapsed or elapsed <= 0 then
        return
    end
    if isDraggingPanel or IsCursorOverControls() then
        leaveElapsed = 0
        if not self:IsShown() then
            self:Show()
        end
    else
        leaveElapsed = leaveElapsed + elapsed
        if leaveElapsed >= TITLE_HIDE_DELAY then
            leaveElapsed = 0
            self:Hide()
        end
    end
end)

mainFrame:SetScript("OnEnter", ShowTitleBarOnHover)
mainFrame.titleBar:SetScript("OnEnter", ShowTitleBarOnHover)
mainFrame.contentFrame:SetScript("OnEnter", ShowTitleBarOnHover)
statsFrame:SetScript("OnEnter", ShowTitleBarOnHover)
mainFrame:HookScript("OnHide", function()
    leaveElapsed = 0
    mainFrame.titleBar:Hide()
    statsFrame:Hide()
    SyncStatsToggleButton()
end)

local events = F:RequireModule("Events", 2):New(addonName)
lifecycle:OnLogin(function()
    EnsureDB()
    if type(addon.globalDB.position) ~= "table" then
        addon.globalDB.position = {}
    elseif addon.globalDB.position.relPoint == nil
        and type(addon.globalDB.position.relativePoint) == "string" then
        addon.globalDB.position.relPoint = addon.globalDB.position.relativePoint
    end
    panelWindow:Attach(mainFrame, {
        handle = mainFrame.titleBar,
        geometry = addon.globalDB.position,
        default = { "CENTER", "CENTER", 0, 0 },
    })
    SetupMinimapIcon()
    mainFrame.titleBar:HookScript("OnDragStart", function()
        isDraggingPanel = true
    end)
    mainFrame.titleBar:HookScript("OnDragStop", function()
        isDraggingPanel = false
    end)
    ApplyLocale(addon.profileDB.locale)
    leaveElapsed = 0
    mainFrame.titleBar:Hide()
    statsFrame:Hide()
    SyncStatsToggleButton()
    if addon.profileDB.shown then
        mainFrame:Show()
    else
        mainFrame:Hide()
    end
end)
events:Register("UNIT_SPELLCAST_SUCCEEDED", function(event, unit, _, spellID)
    if unit == "player" and not IsInCombatSafe() then
        if IsFrameVisible(_G.TradeSkillFrame)
            or IsFrameVisible(_G.CraftFrame)
            or IsFrameVisible(_G.ProfessionsFrame) then
            craftGraceTimer = CRAFT_GRACE_SECONDS
        end

        local validID = (type(spellID) == "number" and not IsSecret(spellID)) and spellID or nil
        local spellName = validID and ResolveSpellNameSafe(validID) or nil
        local matched = TriggerGatherGrace(validID, spellName)

        if validID or spellName then
            PrintDebug(string.format(
                L.MSG_DEBUGSPELL_EVENT,
                tostring(validID or "secret/nil"),
                tostring(spellName or "nil"),
                tostring(matched)
            ))
        end
    end
end)

--------------------------------------------------------------------------------
-- 4. BUCLE DE SEGUIMIENTO Y COMANDOS
--------------------------------------------------------------------------------
local activeCategory = nil
local currentStreakTime = 0
local sessionStats = CreateEmptyStats()
local uiTimer = 0

local function UpdateDisplay(speedPercent, key, stats)
    local meta = GetCategoryMeta(key)
    mainFrame.speedText:SetText(string.format("%d%%", speedPercent))
    mainFrame.statusText:SetText(meta.tag)

    local iconPath = CATEGORY_ICONS[key]
    if iconPath then
        mainFrame.statusIcon:SetTexture(iconPath)
        mainFrame.statusIcon:Show()
    else
        mainFrame.statusIcon:Hide()
    end

    local sessionSec = math.max(0, SafeNumber(sessionStats[key], 0))

    mainFrame.activeTimeText:SetText(string.format(L.UI_CURRENT, FormatTime(currentStreakTime)))
    mainFrame.sessionTimeText:SetText(string.format(L.UI_SESSION, FormatTime(sessionSec)))
    mainFrame.totalTimeText:SetText(string.format(L.UI_TOTAL, FormatTime(stats[key])))

    if statsFrame:IsShown() then
        RefreshStatsHistogram()
    end
end

mainFrame:SetScript("OnUpdate", function(self, elapsed)
    if not elapsed or elapsed <= 0 then
        return
    end

    if gatheringGraceTimer > 0 then
        gatheringGraceTimer = math.max(0, gatheringGraceTimer - elapsed)
    end
    if craftGraceTimer > 0 then
        craftGraceTimer = math.max(0, craftGraceTimer - elapsed)
    end

    local stats = cachedStats
    if not stats then
        _, stats = EnsureDB()
    end

    local speedPercent = GetSpeedPercent()
    local isMoving = IsMovingSpeed(speedPercent)
    local key = ResolveCategoryKey(isMoving)

    if key ~= activeCategory then
        activeCategory = key
        currentStreakTime = 0
    end

    currentStreakTime = currentStreakTime + elapsed
    sessionStats[key] = sessionStats[key] + elapsed
    stats[key] = stats[key] + elapsed

    uiTimer = uiTimer + elapsed
    if uiTimer >= UI_REFRESH_INTERVAL then
        uiTimer = 0
        if mainFrame:IsShown() then
            UpdateDisplay(speedPercent, key, stats)
        end
    end
end)

local function ResetStatsCommand()
    local _, _, charKey = EnsureDB()
    local stats = addon.charDB
    for key in pairs(CATEGORIES) do
        stats[key] = 0
    end
    cachedStats = stats
    sessionStats = CreateEmptyStats()
    currentStreakTime = 0
    SetPanelVisible(true)
    RefreshStatsHistogram()
    PrintInfo(string.format(L.MSG_RESET_STATS, charKey))
end

local function ResetPositionCommand()
    SetPanelVisible(true)
    if ResetPanelPosition() then
        PrintInfo(L.MSG_RESET_POS)
    else
        PrintError(L.MSG_COMBAT_LOCK)
    end
end

local function ShowCommand()
    SetPanelVisible(true)
    PrintInfo(L.MSG_SHOWN)
end

local function HideCommand()
    SetPanelVisible(false)
    PrintInfo(L.MSG_HIDDEN)
end

local function ToggleSpellDebugCommand()
    debugSpellMode = not debugSpellMode
    PrintInfo(debugSpellMode and L.MSG_DEBUGSPELL_ENABLED or L.MSG_DEBUGSPELL_DISABLED)
end

local function ForceCategoryCommand(args)
    local category = string.lower(strtrim(args or ""))
    if category == "off" or category == "none" then
        forcedCategory = nil
        PrintInfo(L.MSG_FORCE_CATEGORY_OFF)
        return
    end

    if CATEGORIES[category] then
        forcedCategory = category
        activeCategory = nil
        PrintInfo(string.format(L.MSG_FORCE_CATEGORY, GetCategoryMeta(category).label))
        return
    end

    PrintError(string.format(L.MSG_FORCE_CATEGORY_UNKNOWN, category))
end

local function FindCharacterKey(requestedKey)
    local normalized = SafeString(strtrim(requestedKey or ""))
    if not normalized then
        return nil
    end
    local keys = GetSortedCharacterKeys()
    for i = 1, #keys do
        if SafeString(keys[i]) == normalized then
            return keys[i]
        end
    end
    return nil
end

local function CompareCharacterCommand(args)
    local requestedKey = strtrim(args or "")
    if requestedKey == "" or requestedKey == "off" or requestedKey == "none" then
        statsViewMode = "CHARACTER"
        comparisonStatsCharKey = nil
        RefreshStatsHistogram()
        PrintInfo(L.MSG_COMPARE_DISABLED)
        return
    end

    local _, _, currentCharKey = EnsureDB()
    local comparisonKey = FindCharacterKey(requestedKey)
    if not comparisonKey then
        PrintError(string.format(L.MSG_COMPARE_UNKNOWN, requestedKey))
        return
    end
    if comparisonKey == currentCharKey then
        PrintError(L.MSG_COMPARE_SELF)
        return
    end

    statsViewMode = "COMPARE"
    comparisonStatsCharKey = comparisonKey
    SetPanelVisible(true)
    statsFrame:Show()
    SyncStatsToggleButton()
    RefreshStatsHistogram()
    PrintInfo(string.format(L.MSG_COMPARE_ENABLED, currentCharKey, comparisonKey))
end

local function SetLanguageCommand(args)
    local langArg = strtrim(args or "")
    local norm = NormalizeLocaleCode(langArg)
    if norm == "auto" then
        EnsureDB()
        addon.profileDB.locale = "auto"
        ApplyLocale("auto")
        RefreshStatsHistogram()
        PrintInfo(string.format(L.MSG_LANG_SET, "auto (" .. activeLocaleCode .. ")"))
    elseif norm and type(SpeedometerLocales[norm]) == "table" then
        EnsureDB()
        addon.profileDB.locale = norm
        ApplyLocale(norm)
        RefreshStatsHistogram()
        PrintInfo(string.format(L.MSG_LANG_SET, activeLocaleCode))
    else
        PrintError(string.format(L.MSG_LANG_UNKNOWN, langArg))
    end
end

local function ShowSummaryCommand()
    local _, stats, charKey = EnsureDB()
    SetPanelVisible(true)
    PrintInfo(string.format(L.MSG_TOTAL_HEADER, charKey))
    for i = 1, #CATEGORY_ORDER do
        local key = CATEGORY_ORDER[i]
        local meta = GetCategoryMeta(key)
        PrintInfo(string.format("  %s: %s", meta.label, FormatTime(stats[key])))
    end
end

local commands = F:RequireModule("Commands", 1):New({
    name = "Speedometer",
    slashes = { "/speed" },
    description = L.CMD_DESCRIPTION,
    defaultHandler = ShowSummaryCommand,
    unknownMessage = function()
        ShowSummaryCommand()
        return ""
    end,
})

commands:Register({
    name = "reset",
    aliases = { "resetstats" },
    help = function() return L.CMD_HELP_RESET end,
    handler = ResetStatsCommand,
})
commands:Register({
    name = "resetpos",
    help = function() return L.CMD_HELP_RESETPOS end,
    handler = ResetPositionCommand,
})
commands:Register({
    name = "show",
    help = function() return L.CMD_HELP_SHOW end,
    handler = ShowCommand,
})
commands:Register({
    name = "hide",
    help = function() return L.CMD_HELP_HIDE end,
    handler = HideCommand,
})
commands:Register({
    name = "debugspell",
    help = function() return L.CMD_HELP_DEBUGSPELL end,
    handler = ToggleSpellDebugCommand,
})
commands:Register({
    name = "force",
    args = "<category|off>",
    help = function() return L.CMD_HELP_FORCE end,
    handler = ForceCategoryCommand,
})
commands:Register({
    name = "compare",
    args = "<character|off>",
    help = function() return L.CMD_HELP_COMPARE end,
    handler = CompareCharacterCommand,
})
commands:Register({
    name = "lang",
    args = "<locale|auto>",
    help = function() return L.CMD_HELP_LANG end,
    handler = SetLanguageCommand,
})

-- END OF FILE --