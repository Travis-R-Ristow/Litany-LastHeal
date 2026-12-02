--[[
    Core.lua

    Ties everything together: SavedVariables, event wiring, and slash commands.

    Casts are detected with UNIT_SPELLCAST_SUCCEEDED, which is not affected by
    Midnight/Forever "Secret Value" restrictions for the player's own casts.
]]

local addonName, ns = ...

local defaults = {
    point = "CENTER",
    relPoint = "CENTER",
    x = 0,
    y = -150,
    scale = 1.0,
    showName = true,
    onlyInCombat = true,
    mode = "litany", -- litany|general
    includeNames = {}, -- [lowerSpellName] = true
    excludeNames = {}, -- [lowerSpellName] = true
    include = {},  -- [spellID] = true  : force "is a heal"
    exclude = {},  -- [spellID] = true  : force "not a heal"
    healKeywords = { "heal" },
}

ns.defaults = defaults

local function Print(message)
    print("|cff66ccffLastHeal|r: " .. tostring(message))
end
ns.Print = Print

local function copyDefaults(dst, src)
    for key, value in pairs(src) do
        if dst[key] == nil then
            if type(value) == "table" then
                dst[key] = {}
                copyDefaults(dst[key], value)
            else
                dst[key] = value
            end
        elseif type(value) == "table" and type(dst[key]) == "table" then
            copyDefaults(dst[key], value)
        end
    end
end

local function initDB()
    LastHealDB = LastHealDB or {}
    copyDefaults(LastHealDB, defaults)
    ns.db = LastHealDB
end

-- Event handling -----------------------------------------------------------

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGIN")

events:SetScript("OnEvent", function(self, event, ...)
    if event == "ADDON_LOADED" then
        if ... == addonName then
            initDB()
        end
        return
    end

    if event == "PLAYER_LOGIN" then
        ns.inCombat = InCombatLockdown() and true or false
        ns.Display.Create()
        ns.Display.ApplyPosition()
        ns.Display.ApplyScale()

        self:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
        self:RegisterEvent("PLAYER_REGEN_DISABLED")
        self:RegisterEvent("PLAYER_REGEN_ENABLED")

        ns.Display.UpdateVisibility()
        return
    end

    if event == "UNIT_SPELLCAST_SUCCEEDED" then
        local _, _, spellID = ...
        ns.lastCastSpellID = spellID
        if ns.IsHealingSpell(spellID) then
            ns.Display.SetSpell(spellID)
            ns.lastShownSpellID = spellID
            ns.Display.UpdateVisibility()
        end
        return
    end

    if event == "PLAYER_REGEN_DISABLED" then
        ns.inCombat = true
        ns.Display.UpdateVisibility()
        return
    end

    if event == "PLAYER_REGEN_ENABLED" then
        ns.inCombat = false
        ns.Display.UpdateVisibility()
        return
    end
end)

-- Slash commands -----------------------------------------------------------

local function printHelp()
    Print("commands:")
    print("  /lastheal lock|unlock  - toggle move mode")
    print("  /lastheal reset        - reset position")
    print("  /lastheal scale <0.5-3>- set size")
    print("  /lastheal name         - toggle the spell name")
    print("  /lastheal combat       - toggle show-only-in-combat")
    print("  /lastheal add          - treat your last cast as a heal")
    print("  /lastheal remove       - stop treating your last cast as a heal")
    print("  /lastheal list         - show your overrides")
    print("  /lastheal known        - show the built-in heal list")
    print("  /lastheal mode         - show active mode")
    print("  /lastheal mode litany  - priest litany-focused tracking")
    print("  /lastheal mode general - broader heal tracking")
end

local function describeSpell(spellID)
    return (ns.GetSpellName(spellID) or "spell") .. " (" .. tostring(spellID) .. ")"
end

local function getTrackedSpell()
    local spellID = ns.lastCastSpellID or ns.lastShownSpellID
    if not spellID then
        return nil, nil, nil
    end
    local name = ns.GetSpellName(spellID)
    if not name or name == "" then
        return spellID, nil, nil
    end
    return spellID, name, name:lower()
end

local handlers = {}

function handlers.lock()
    ns.Display.SetEditing(false)
    Print("locked.")
end

function handlers.unlock()
    ns.Display.SetEditing(true)
    Print("unlocked - drag the icon, then /lastheal lock.")
end

function handlers.reset()
    local db = ns.db
    db.point, db.relPoint, db.x, db.y =
        defaults.point, defaults.relPoint, defaults.x, defaults.y
    ns.Display.ApplyPosition()
    Print("position reset.")
end

function handlers.scale(arg)
    local value = tonumber(arg)
    if not value then
        Print("usage: /lastheal scale <0.5-3>")
        return
    end
    value = math.max(0.5, math.min(3, value))
    ns.db.scale = value
    ns.Display.ApplyScale()
    Print(("scale set to %.2f."):format(value))
end

function handlers.name()
    ns.db.showName = not ns.db.showName
    ns.Display.RefreshName()
    Print("spell name " .. (ns.db.showName and "shown." or "hidden."))
end

function handlers.combat()
    ns.db.onlyInCombat = not ns.db.onlyInCombat
    ns.Display.UpdateVisibility()
    Print(ns.db.onlyInCombat and "showing only in combat." or "always showing.")
end

function handlers.add()
    local spellID, spellName, spellKey = getTrackedSpell()
    if not spellID or not spellName or not spellKey then
        Print("cast a spell first, then run this again.")
        return
    end
    ns.db.includeNames[spellKey] = true
    ns.db.excludeNames[spellKey] = nil
    ns.db.include[spellID] = true
    ns.db.exclude[spellID] = nil
    Print("now tracking " .. spellName .. ".")
end

function handlers.remove()
    local spellID, spellName, spellKey = getTrackedSpell()
    if not spellID or not spellName or not spellKey then
        Print("cast the spell you want to drop, then run this again.")
        return
    end
    ns.db.excludeNames[spellKey] = true
    ns.db.includeNames[spellKey] = nil
    ns.db.exclude[spellID] = true
    ns.db.include[spellID] = nil
    Print("no longer tracking " .. spellName .. ".")
end

function handlers.list()
    local shown = false
    for spellName in pairs(ns.db.includeNames) do
        Print("+ " .. spellName)
        shown = true
    end
    for spellName in pairs(ns.db.excludeNames) do
        Print("- " .. spellName)
        shown = true
    end
    for spellID in pairs(ns.db.include) do
        Print("+ " .. describeSpell(spellID))
        shown = true
    end
    for spellID in pairs(ns.db.exclude) do
        Print("- " .. describeSpell(spellID))
        shown = true
    end
    if not shown then
        Print("no overrides set.")
    end
end

function handlers.known()
    local list
    if ns.db.mode == "litany" then
        list = ns.LITANY_HEAL_SPELLS
        Print("litany heals (" .. #list .. "):")
    else
        list = ns.KNOWN_HEAL_SPELLS
        Print("built-in heals (" .. #list .. "):")
    end
    print("  " .. table.concat(list, ", "))
end

function handlers.mode(arg)
    local mode = (arg or ""):lower()
    if mode == "" then
        Print("current mode: " .. ns.db.mode)
        return
    end
    if mode ~= "litany" and mode ~= "general" then
        Print("usage: /lastheal mode litany|general")
        return
    end
    ns.db.mode = mode
    Print("mode set to " .. mode .. ".")
end

SLASH_LASTHEAL1 = "/lastheal"
SLASH_LASTHEAL2 = "/lh"
SlashCmdList.LASTHEAL = function(msg)
    local command, rest = msg:match("^%s*(%S*)%s*(.-)%s*$")
    command = (command or ""):lower()

    local handler = handlers[command]
    if handler then
        handler(rest)
    else
        printHelp()
    end
end
