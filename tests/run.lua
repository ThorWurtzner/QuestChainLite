-- Run with Lua 5.1 from the repository root.
local rows = {
    [1] = { name = "Introduction" },
    [2] = { name = "Hunt", preQuestSingle = {1}, nextQuestInChain = 3 },
    [3] = { name = "Hunt", preQuestSingle = {2}, nextQuestInChain = 4 },
    [4] = { name = "Hunt", preQuestSingle = {3}, zoneOrSort = 1581 },
    [5] = { name = "Parallel", preQuestSingle = {1} },
    [6] = { name = "Finale", preQuestGroup = {4, 5}, questLevel = 42, startedBy = {{100}} },
    [7] = { name = "Optional", breadcrumbForQuestId = 2, nextQuestInChain = 2 },
    [8] = { name = "Side", preQuestSingle = {3} },
    [9] = { name = "Choice", preQuestSingle = {5, 8} },
    [10] = { name = "Child", parentQuest = 9 },
    [11] = { name = "Standalone" },
    [12] = { name = "Other class", requiredClasses = 1, preQuestSingle = {1} },
    [13] = { name = "Other race", requiredRaces = 64, preQuestSingle = {1} },
    [14] = { name = "Loop", nextQuestInChain = 15 },
    [15] = { name = "Loop", nextQuestInChain = 14 },
    [16] = { name = "Missing", nextQuestInChain = 999 },
    [17] = { name = "Hub" },
}
for i = 18, 26 do rows[i] = { name = "Branch " .. i, preQuestSingle = {17} } end
rows[27] = { name = "Dungeon errand", breadcrumbs = {28}, zoneOrSort = 1581 }
rows[28] = { name = "Old hint", breadcrumbForQuestId = 27, nextQuestInChain = 27 }
local ids = {}
for i = 1, #rows do ids[i] = i end

local db = {
    GetAllIds = function() return ids end,
    GetAll = function(id, fields)
        if not rows[id] then return end
        local result = {}
        for i, key in ipairs(fields) do result[i] = rows[id][key] end
        return result
    end,
    name = function(id) return rows[id] and rows[id].name end,
    objectivesText = function(id) return { "Objective " .. id } end,
}
local lib = {
    Quest = db,
    Npc = { name = function() return "Guide" end, zoneID = function() return 40 end },
    Enum = { raceMaskById = { [95] = 4294967296 }, classKeys = { MAGE = 128 } },
}
function GetLocale() return "enUS" end
function UnitClass() return "Mage", "MAGE", 8 end
function UnitRace() return "Skyborne", "Skyborne", 95 end
function GetLibQuestieDB(contract, addon)
    assert(contract == 6 and addon == "QuestChainLite")
    return lib
end
local function loadModel()
    local ns = {}
    for _, file in ipairs({ "Locale.lua", "Chains.lua" }) do
        assert(loadfile(file))("QuestChainLite", ns)
    end
    return ns
end
local ns = loadModel()
local tick
C_Timer = { After = function(_, f) tick = f end }
ns.startIndex(function() end)
assert(not ns.resolve(2), "partial index")
tick()
C_Timer.After = function(_, f) f() end
local function panel(id) return assert(ns.resolve(id)) end
for i = 2, 4 do
    local v = panel(i)
    assert(table.concat(v.ids, ",") == "2,3,4" and v.chain.step == i - 1)
    assert(v.after[#v.after].ids[1] == 6)
    assert(v.before[2].label == ns.L.intro)
end
assert(table.concat(panel(1).after[1].ids, ",") == "2,5")
assert(panel(3).after[1].ids[1] == 8)
assert(panel(6).before[1].label == ns.L.all)
assert(panel(9).before[1].label == ns.L.any)
assert(panel(10).before[1].label == ns.L.active)
assert(not ns.resolve(11))
assert(not panel(14).chain and not panel(15).chain)
assert(not panel(16).chain and panel(16).after[1].ids[1] == 999)
-- The optional introduction is also a reverse nextQuest link. Neither
-- route should bring it back after turn-in or accepting the destination.
C_QuestLog = { IsQuestFlaggedCompleted = function(id) return id == 7 end }
assert(#panel(3).before == 1 and panel(3).before[1].ids[1] == 1)
C_QuestLog = { GetLogIndexForQuestID = function(id) return id == 2 and 1 end }
assert(#panel(2).before == 1)
C_QuestLog = nil

-- A refusal must not silently fall back to the deprecated global.
LibQuestieDB = lib
GetLibQuestieDB = function() return nil end
local native = loadModel()
assert(not native.lib and not native.resolve(3))
C_QuestLine = {
    GetQuestLineInfo = function() return { questLineID = 1, questLineName = "Story" } end,
    GetQuestLineQuests = function() return {2, 3, 5} end,
}
assert(native.resolve(3).chain.name == "Story" and ns.resolve(3).chain.next == 5)
local mixed = {13, 2, 12, 3, 5}
C_QuestLine.GetQuestLineQuests = function() return mixed end
local filtered = panel(3).chain
assert(filtered.step == 2 and filtered.total == 3 and filtered.previous == 2 and filtered.next == 5)
assert(#mixed == 5 and not ns.resolve(13) and native.resolve(3).chain.total == 5)
C_QuestLine.GetQuestLineQuests = function() return {13, 11} end
assert(not ns.resolve(11), "no single-step chain after filtering")
C_QuestLine.GetQuestLineQuests = function() return {2, 3, 3} end
assert(not native.resolve(3) and ns.resolve(3).chain.next == 4)
C_QuestLine = nil
GetLibQuestieDB = nil
assert(loadModel().lib == lib)
LibQuestieDB = nil
assert(not loadModel().resolve(3))

assert(loadfile("tests/ui.lua"))(ns)
print("Quest Chain Lite tests passed")
