--[[
    Heals.lua

    Spell lookups and "is this a heal?" classification.

    WoW Forever runs on the modern Mainline client, so the current C_Spell.*
    namespace is used. Lightweight fallbacks to the legacy globals keep the
    addon from hard-erroring if it is ever loaded on an older client.
]]

local addonName, ns = ...

-- A spell is treated as a heal when any of these appear in its description.
-- Stored in SavedVariables so it can be tuned per character/locale if needed.
local DEFAULT_KEYWORDS = { "heal" }

-- Built-in list of WoW Forever (1.60.1) health-restoring spells, by class.
-- Matched by spell NAME so every rank is covered and balance patches that
-- change spell IDs don't matter. Talent-gated heals are included safely: a
-- name only matches if the player actually casts that spell.
-- Deliberately excluded: absorbs (Power Word: Shield), mana totems, and
-- passive/proc heals (Bloom, Seal of Light) that fire no named cast.
local KNOWN_HEAL_SPELLS = {
    -- Priest
    "Lesser Heal", "Heal", "Greater Heal", "Flash Heal", "Renew",
    "Prayer of Healing", "Desperate Prayer", "Holy Nova",
    "Prayer of Mending", "Penance",
    -- Paladin
    "Holy Light", "Flash of Light", "Lay on Hands", "Holy Shock",
    -- Druid
    "Healing Touch", "Rejuvenation", "Regrowth", "Tranquility",
    "Swiftmend", "Wild Growth", "Frenzied Regeneration",
    -- Shaman
    "Healing Wave", "Lesser Healing Wave", "Chain Heal",
    "Healing Stream Totem", "Riptide",
    -- Other classes' self/pet heals (only fire for those classes)
    "Drain Life", "Health Funnel", "Mend Pet", "Death Coil", "Siphon Life",
}

-- Lower-cased name lookup built once from the list above.
local knownHealNames = {}
for _, name in ipairs(KNOWN_HEAL_SPELLS) do
    knownHealNames[name:lower()] = true
end

-- Litany of Light (Priest Holy talent) proc condition:
-- "When you cast a healing spell ... if your previous heal was a different spell."
-- This list is intentionally priest-focused to avoid false positives such as
-- Devouring Plague (a damage spell with self-heal side effect).
local LITANY_HEAL_SPELLS = {
    "Lesser Heal",
    "Heal",
    "Greater Heal",
    "Flash Heal",
    "Renew",
    "Prayer of Healing",
    "Desperate Prayer",
    "Holy Nova",
    "Prayer of Mending",
    "Penance",
}

local litanyHealNames = {}
for _, name in ipairs(LITANY_HEAL_SPELLS) do
    litanyHealNames[name:lower()] = true
end

-- Cache of description-based classification results, keyed by spellID.
local classificationCache = {}

local function getSpellInfo(spellID)
    if C_Spell and C_Spell.GetSpellInfo then
        return C_Spell.GetSpellInfo(spellID)
    end
    return nil
end

function ns.GetSpellName(spellID)
    local info = getSpellInfo(spellID)
    if info and info.name then
        return info.name
    end
    if GetSpellInfo then
        return (GetSpellInfo(spellID))
    end
    return nil
end

local function normalizeName(name)
    if not name or name == "" then
        return nil
    end
    return name:lower()
end

function ns.GetSpellTexture(spellID)
    if C_Spell and C_Spell.GetSpellTexture then
        return C_Spell.GetSpellTexture(spellID)
    end
    if GetSpellTexture then
        return GetSpellTexture(spellID)
    end
    return nil
end

local function getSpellDescription(spellID)
    if C_Spell and C_Spell.GetSpellDescription then
        return C_Spell.GetSpellDescription(spellID)
    end
    return nil
end

-- Classify a spell as a heal by scanning its description for keywords.
-- Returns false (without caching) when the spell data is not loaded yet, so a
-- later cast can retry once the client has the data.
local function looksLikeHeal(spellID)
    local cached = classificationCache[spellID]
    if cached ~= nil then
        return cached
    end

    local description = getSpellDescription(spellID)
    if not description or description == "" then
        if C_Spell and C_Spell.RequestLoadSpellData then
            C_Spell.RequestLoadSpellData(spellID)
        end
        return false
    end

    local keywords = (ns.db and ns.db.healKeywords) or DEFAULT_KEYWORDS
    local haystack = description:lower()
    local result = false
    for _, keyword in ipairs(keywords) do
        if haystack:find(keyword, 1, true) then
            result = true
            break
        end
    end

    classificationCache[spellID] = result
    return result
end

-- Decide whether a cast should update the LastHeal display.
-- Order of precedence:
--   1) user overrides
--   2) mode default set (litany-only or general)
--   3) description heuristic (general mode only)
function ns.IsHealingSpell(spellID)
    if not spellID then
        return false
    end

    local name = ns.GetSpellName(spellID)
    local nameKey = normalizeName(name)
    local db = ns.db
    if db then
        if nameKey and db.excludeNames[nameKey] then
            return false
        end
        if nameKey and db.includeNames[nameKey] then
            return true
        end
        if db.exclude[spellID] then
            return false
        end
        if db.include[spellID] then
            return true
        end
    end

    if db and db.mode == "litany" then
        return nameKey and litanyHealNames[nameKey] or false
    end

    if nameKey and knownHealNames[nameKey] then
        return true
    end

    return looksLikeHeal(spellID)
end

ns.DEFAULT_KEYWORDS = DEFAULT_KEYWORDS
ns.KNOWN_HEAL_SPELLS = KNOWN_HEAL_SPELLS
ns.LITANY_HEAL_SPELLS = LITANY_HEAL_SPELLS
