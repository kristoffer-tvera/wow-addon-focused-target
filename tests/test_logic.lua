-- Run from the addon folder: lua tests/test_logic.lua
local chunk = assert(loadfile("FocusedTarget_Logic.lua"))
local ns = {}
chunk("FocusedTarget", ns)
local L = ns.Logic

local function eq(a, b, msg)
    assert(a == b, (msg or "") .. " expected " .. tostring(b) .. " got " .. tostring(a))
end

-- NormalizeName
eq(L.NormalizeName("Bob-Realm"), "Bob")
eq(L.NormalizeName("Exarch Thoss"), "Exarch Thoss")
eq(L.NormalizeName(nil), nil)

-- Map lookup
eq(L.GetExpectedCount(727), 10)
eq(L.GetExpectedCount(761), 10)
eq(L.GetExpectedCount(1366), 15)
eq(L.GetExpectedCount(2107), 15)
eq(L.GetExpectedCount(1), nil)

-- BuildMissing
local set, missing, done = L.BuildMissing({
    { name = "A", completed = true },
    { name = "B", completed = false },
    { name = "C", completed = nil },
    { name = "", completed = false },
})
eq(#missing, 2); eq(#done, 1); eq(set.B, true); eq(set.C, true); eq(set.A, nil)

-- FilterEnemies (player is Horde = 0)
local enemies = L.FilterEnemies({
    { name = "Friend-Realm", faction = 0 },
    { name = "Foe1", faction = 1 },
    { name = "Foe2-Realm", faction = 1 },
    { name = "NoFaction" },
}, 0)
eq(#enemies, 2); eq(enemies[2], "Foe2")

-- IsScanComplete
eq(L.IsScanComplete(10, 10), true)
eq(L.IsScanComplete(9, 10), false)
eq(L.IsScanComplete(11, 10), false)
eq(L.IsScanComplete(10, nil), false)

-- Intersect
local hit = L.Intersect({ "Foe1", "B", "B", "C" }, set)
eq(#hit, 2); eq(hit[1], "B"); eq(hit[2], "C")

print("All logic tests passed.")
