-- Pure logic for Focused Target. No WoW API calls here, so it can be unit
-- tested with plain Lua 5.1 (see tests/test_logic.lua).
local _, ns = ...
ns = ns or {}

local Logic = {}
ns.Logic = Logic

-- Achievement IDs per player faction. The achievement lists the OPPOSITE
-- faction's champions. Verify in game with /ft.
Logic.ACHIEVEMENT_IDS = {
    Horde = 61959,
    Alliance = 61958,
}

-- Score row faction index per player faction (assumed 0 = Horde, 1 = Alliance).
Logic.FACTION_INDEX = {
    Horde = 0,
    Alliance = 1,
}

-- Instance map ID -> enemies expected per side.
-- Arathi Basin ID is uncertain, so both candidates are listed.
Logic.MAP_ENEMY_COUNT = {
    [727] = 10,  -- Silvershard Mines
    [761] = 10,  -- The Battle for Gilneas
    [1366] = 15, -- Arathi Basin (candidate)
    [2107] = 15, -- Arathi Basin (candidate)
}

-- "Name-Realm" -> "Name". Returns nil for non-string input.
function Logic.NormalizeName(name)
    if type(name) ~= "string" then return nil end
    return (name:gsub("%-.*$", ""))
end

-- Expected enemy count for a map ID, or nil if the map is not supported.
function Logic.GetExpectedCount(mapID)
    return Logic.MAP_ENEMY_COUNT[mapID]
end

-- Builds the missing set and done list from criteria.
-- criteria: array of { name = string, completed = bool }
-- Returns missingSet (name -> true), missingList, doneList.
function Logic.BuildMissing(criteria)
    local missingSet, missingList, doneList = {}, {}, {}
    for _, c in ipairs(criteria) do
        if c.name and c.name ~= "" then
            if c.completed then
                doneList[#doneList + 1] = c.name
            else
                missingSet[c.name] = true
                missingList[#missingList + 1] = c.name
            end
        end
    end
    return missingSet, missingList, doneList
end

-- Returns the normalized names of rows that are not on the player's side.
-- rows: array of { name = string, faction = number }
function Logic.FilterEnemies(rows, playerFactionIndex)
    local enemies = {}
    for _, row in ipairs(rows) do
        local name = Logic.NormalizeName(row.name)
        if name and row.faction ~= nil and row.faction ~= playerFactionIndex then
            enemies[#enemies + 1] = name
        end
    end
    return enemies
end

-- Scan is complete only when we saw exactly the expected number of enemies.
function Logic.IsScanComplete(enemyCount, expected)
    return expected ~= nil and enemyCount == expected
end

-- Names present in both the enemy list and the missing set (order of enemies).
function Logic.Intersect(enemyNames, missingSet)
    local result, seen = {}, {}
    for _, name in ipairs(enemyNames) do
        if missingSet[name] and not seen[name] then
            seen[name] = true
            result[#result + 1] = name
        end
    end
    return result
end

return Logic
