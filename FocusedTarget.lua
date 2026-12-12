local ADDON_NAME, ns = ...
local Logic = ns.Logic

-- Verbose output is off by default. Players opt in with "/ft debug" (saved
-- in FocusedTargetDB). Toast, notifications and the congratulation always show.
local DEBUG = false

local SCAN_DELAY = 2      -- seconds: first scan delay and retry interval
local TOAST_HOLD = 6      -- seconds the toast stays fully visible
local TOAST_FADE = 1.5    -- seconds to fade out
local MAX_RAW_ROWS = 4    -- raw score rows logged per scan attempt

local PREFIX = "|cff33ccff[FocusedTarget]|r "

local function Print(msg)
    print(PREFIX .. tostring(msg))
end

local function Debug(msg)
    if DEBUG then
        print(PREFIX .. "|cff999999" .. tostring(msg) .. "|r")
    end
end

---------------------------------------------------------------------------
-- State
---------------------------------------------------------------------------
local state = {
    achievementID = nil,
    achievementName = nil,
    missingSet = {},
    missingList = {},
    doneList = {},
    dirty = true,       -- criteria need re-reading
    mapID = nil,
    expected = nil,
    scanTimer = nil,
    scanGeneration = 0, -- invalidates stale timer callbacks
    scanDone = false,
    scanAttempts = 0,
}

local function PlayerFaction()
    local faction = UnitFactionGroup("player")
    return faction -- "Horde" / "Alliance" / nil
end

---------------------------------------------------------------------------
-- Task 2: achievement / criteria resolution
---------------------------------------------------------------------------
local function RefreshCriteria(verbose)
    local faction = PlayerFaction()
    local achID = faction and Logic.ACHIEVEMENT_IDS[faction]
    if not achID then
        Debug("No faction yet, cannot resolve achievement.")
        return false
    end

    local _, name, _, completed = GetAchievementInfo(achID)
    local num = GetAchievementNumCriteria(achID) or 0
    local criteria = {}
    for i = 1, num do
        local criteriaString, _, criteriaCompleted = GetAchievementCriteriaInfo(achID, i)
        criteria[#criteria + 1] = { name = criteriaString, completed = criteriaCompleted }
    end

    state.achievementID = achID
    state.achievementName = name
    state.missingSet, state.missingList, state.doneList = Logic.BuildMissing(criteria)
    state.dirty = false

    if verbose then
        Debug(("Faction %s -> achievement %d (%s), earned=%s, criteria=%d")
            :format(faction, achID, tostring(name), tostring(completed), num))
        Debug(("Missing %d/%d: %s"):format(#state.missingList, num,
            #state.missingList > 0 and table.concat(state.missingList, ", ") or "-"))
        Debug(("Done %d/%d: %s"):format(#state.doneList, num,
            #state.doneList > 0 and table.concat(state.doneList, ", ") or "-"))
    end
    return true
end

local function EnsureCriteria(verbose)
    if state.dirty or verbose then
        return RefreshCriteria(verbose)
    end
    return true
end

---------------------------------------------------------------------------
-- Task 5: toast + notification
---------------------------------------------------------------------------
local toast

local function CreateToast()
    local f = CreateFrame("Frame", "FocusedTargetToast", UIParent, "BackdropTemplate")
    f:SetSize(340, 80)
    f:SetPoint("TOP", UIParent, "TOP", 0, -160)
    f:SetFrameStrata("FULLSCREEN_DIALOG")
    f:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 14,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    f:SetBackdropColor(0, 0, 0, 0.85)
    f:Hide()

    f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    f.title:SetPoint("TOP", 0, -10)
    f.title:SetText("Focused Target")

    f.text = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    f.text:SetPoint("TOP", f.title, "BOTTOM", 0, -6)
    f.text:SetWidth(310)

    local ag = f:CreateAnimationGroup()
    local fade = ag:CreateAnimation("Alpha")
    fade:SetFromAlpha(1)
    fade:SetToAlpha(0)
    fade:SetStartDelay(TOAST_HOLD)
    fade:SetDuration(TOAST_FADE)
    ag:SetScript("OnFinished", function() f:Hide() end)
    f.fadeGroup = ag

    return f
end

local function ShowToast(names)
    toast = toast or CreateToast()
    toast.fadeGroup:Stop()
    toast.text:SetText(table.concat(names, "\n"))
    toast:SetHeight(46 + toast.text:GetStringHeight())
    toast:SetAlpha(1)
    toast:Show()
    toast.fadeGroup:Play()
end

local function Notify(names)
    for _, name in ipairs(names) do
        Print("|cffffd100" .. name .. "|r is in this match and you still need them!")
    end
    ShowToast(names)
    if SOUNDKIT and SOUNDKIT.READY_CHECK then
        PlaySound(SOUNDKIT.READY_CHECK, "Master")
    end
end

---------------------------------------------------------------------------
-- Task 4: scoreboard scan
---------------------------------------------------------------------------
local function CancelScan()
    state.scanGeneration = state.scanGeneration + 1
    if state.scanTimer then
        state.scanTimer:Cancel()
        state.scanTimer = nil
    end
end

local function ReadScoreRows()
    local rows = {}
    local n = GetNumBattlefieldScores() or 0
    for i = 1, n do
        local info = C_PvP.GetScoreInfo(i)
        if info then
            rows[#rows + 1] = { name = info.name, faction = info.faction }
        end
    end
    return rows
end

local function OnScanComplete(enemies)
    state.scanDone = true
    Debug(("Scan complete with %d/%d enemies, stopping for this match."):format(#enemies, state.expected))

    EnsureCriteria(false)
    local present = Logic.Intersect(enemies, state.missingSet)
    Debug(("Intersection: %d missing champion(s) present%s"):format(
        #present, #present > 0 and (": " .. table.concat(present, ", ")) or ""))

    if #present > 0 then
        Notify(present)
    else
        Debug("No missing champions in this match")
    end
end

local function ScanTick(generation)
    if generation ~= state.scanGeneration or state.scanDone or not state.expected then return end
    state.scanTimer = nil
    state.scanAttempts = state.scanAttempts + 1

    RequestBattlefieldScoreData()
    local rows = ReadScoreRows()

    if DEBUG then
        for i = 1, math.min(MAX_RAW_ROWS, #rows) do
            Debug(("  row %d: name=%s faction=%s"):format(i, tostring(rows[i].name), tostring(rows[i].faction)))
        end
    end

    local faction = PlayerFaction()
    local playerIndex = faction and Logic.FACTION_INDEX[faction]
    local enemies = Logic.FilterEnemies(rows, playerIndex)
    Debug(("Scan #%d: %d rows total, %d/%d enemies"):format(
        state.scanAttempts, #rows, #enemies, state.expected))

    if Logic.IsScanComplete(#enemies, state.expected) then
        OnScanComplete(enemies)
    else
        state.scanTimer = C_Timer.NewTimer(SCAN_DELAY, function() ScanTick(generation) end)
    end
end

local function StartScan()
    CancelScan()
    state.scanDone = false
    state.scanAttempts = 0
    local generation = state.scanGeneration
    state.scanTimer = C_Timer.NewTimer(SCAN_DELAY, function() ScanTick(generation) end)
    Debug(("Scan scheduled in %ds."):format(SCAN_DELAY))
end

---------------------------------------------------------------------------
-- Task 3: zone detection
---------------------------------------------------------------------------
local function ResetMatchState()
    if state.scanTimer or state.expected or state.scanDone then
        Debug("Match state reset.")
    end
    CancelScan()
    state.mapID = nil
    state.expected = nil
    state.scanDone = false
    state.scanAttempts = 0
end

local function OnEnteringWorld()
    ResetMatchState()

    local name, instanceType, _, _, _, _, _, mapID = GetInstanceInfo()
    Debug(("Zone: %s | map ID %s | type %s"):format(tostring(name), tostring(mapID), tostring(instanceType)))

    if instanceType ~= "pvp" then return end

    local expected = Logic.GetExpectedCount(mapID)
    if not expected then
        Debug(("Unknown battleground map %s (%s), staying idle. Add its ID to MAP_ENEMY_COUNT."):format(
            tostring(mapID), tostring(name)))
        return
    end

    state.mapID = mapID
    state.expected = expected
    Debug(("Supported battleground, expecting %d enemies."):format(expected))

    if EnsureCriteria(true) then
        StartScan()
    end
end

---------------------------------------------------------------------------
-- Task 6: congratulation
---------------------------------------------------------------------------
local function Congratulate()
    Print("|cff00ff00Congratulations!|r You have completed |cffffd100Focused Target|r. All champions defeated!")
end

---------------------------------------------------------------------------
-- Slash command
---------------------------------------------------------------------------
SLASH_FOCUSEDTARGET1 = "/ft"
SlashCmdList["FOCUSEDTARGET"] = function(msg)
    msg = (msg or ""):lower():match("^%s*(.-)%s*$")
    if msg == "debug" then
        DEBUG = not DEBUG
        FocusedTargetDB = FocusedTargetDB or {}
        FocusedTargetDB.debug = DEBUG
        Print("Debug mode " .. (DEBUG and "|cff00ff00on|r" or "|cffff4040off|r") .. ".")
    else
        Print("Usage: /ft debug (toggle verbose output)")
    end
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local frame = CreateFrame("Frame")
frame:RegisterEvent("PLAYER_LOGIN")
frame:RegisterEvent("PLAYER_ENTERING_WORLD")
frame:RegisterEvent("ACHIEVEMENT_EARNED")
frame:RegisterEvent("CRITERIA_UPDATE")

frame:SetScript("OnEvent", function(_, event, arg1)
    if event == "PLAYER_LOGIN" then
        FocusedTargetDB = FocusedTargetDB or {}
        DEBUG = FocusedTargetDB.debug == true
        Debug("Loaded. Debug output is on. Type /ft debug to turn it off.")
    elseif event == "PLAYER_ENTERING_WORLD" then
        OnEnteringWorld()
    elseif event == "CRITERIA_UPDATE" then
        state.dirty = true
    elseif event == "ACHIEVEMENT_EARNED" then
        local faction = PlayerFaction()
        local achID = faction and Logic.ACHIEVEMENT_IDS[faction]
        Debug("ACHIEVEMENT_EARNED id=" .. tostring(arg1))
        if achID and arg1 == achID then
            Congratulate()
        end
    end
end)
