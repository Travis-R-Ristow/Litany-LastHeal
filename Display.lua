--[[
    Display.lua

    The on-screen frame: a single icon (optionally with the spell name) showing
    the heal you most recently cast. The frame is movable while unlocked and its
    position is saved between sessions.
]]

local addonName, ns = ...

local ICON_SIZE = 48

local Display = {}
ns.Display = Display

local frame

local function savePosition()
    local point, _, relPoint, x, y = frame:GetPoint()
    local db = ns.db
    db.point, db.relPoint, db.x, db.y = point, relPoint, x, y
end

function Display.ApplyPosition()
    local db = ns.db
    frame:ClearAllPoints()
    frame:SetPoint(db.point or "CENTER", UIParent, db.relPoint or "CENTER", db.x or 0, db.y or 0)
end

function Display.ApplyScale()
    frame:SetScale(ns.db.scale or 1)
end

-- Show/hide the frame according to the current mode:
--  * editing (unlocked)  -> always visible
--  * nothing recorded    -> hidden
--  * "only in combat"    -> visible only while in combat
function Display.UpdateVisibility()
    if not frame then
        return
    end

    if ns.editing then
        frame:Show()
        return
    end

    if not frame.currentSpellID then
        frame:Hide()
        return
    end

    if ns.db.onlyInCombat and not ns.inCombat then
        frame:Hide()
    else
        frame:Show()
    end
end

function Display.SetSpell(spellID)
    frame.currentSpellID = spellID
    frame.icon:SetTexture(ns.GetSpellTexture(spellID))

    if ns.db.showName then
        frame.name:SetText(ns.GetSpellName(spellID) or "")
        frame.name:Show()
    else
        frame.name:Hide()
    end
end

-- Refresh name visibility after a settings change without changing the spell.
function Display.RefreshName()
    if frame.currentSpellID and ns.db.showName then
        frame.name:SetText(ns.GetSpellName(frame.currentSpellID) or "")
        frame.name:Show()
    else
        frame.name:Hide()
    end
end

function Display.SetEditing(editing)
    ns.editing = editing

    if editing then
        frame:EnableMouse(true)
        frame:SetMovable(true)
        frame:RegisterForDrag("LeftButton")
        frame.editOverlay:Show()
        frame.hint:Show()
    else
        frame:EnableMouse(false)
        frame:RegisterForDrag()
        frame.editOverlay:Hide()
        frame.hint:Hide()
    end

    Display.UpdateVisibility()
end

function Display.Create()
    if frame then
        return frame
    end

    frame = CreateFrame("Frame", "LastHealFrame", UIParent)
    frame:SetSize(ICON_SIZE, ICON_SIZE)
    frame:SetClampedToScreen(true)

    -- Black background acts as a thin border around the inset icon.
    local background = frame:CreateTexture(nil, "BACKGROUND")
    background:SetAllPoints()
    background:SetColorTexture(0, 0, 0, 1)

    local icon = frame:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", 2, -2)
    icon:SetPoint("BOTTOMRIGHT", -2, 2)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    frame.icon = icon

    -- Tint shown only while repositioning, so the empty frame is grabbable.
    local editOverlay = frame:CreateTexture(nil, "OVERLAY")
    editOverlay:SetAllPoints()
    editOverlay:SetColorTexture(0.1, 0.6, 1, 0.35)
    editOverlay:Hide()
    frame.editOverlay = editOverlay

    local name = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    name:SetPoint("TOP", frame, "BOTTOM", 0, -2)
    name:SetJustifyH("CENTER")
    frame.name = name

    local hint = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hint:SetPoint("BOTTOM", frame, "TOP", 0, 2)
    hint:SetText("Drag to move\n/lastheal lock")
    hint:SetJustifyH("CENTER")
    hint:Hide()
    frame.hint = hint

    frame:SetScript("OnDragStart", function(self)
        if ns.editing then
            self:StartMoving()
        end
    end)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        savePosition()
    end)

    frame:Hide()
    Display.frame = frame
    return frame
end
