local addonName, ns = ...
if GetLibQuestieDB then
    ns.lib = GetLibQuestieDB(6, addonName)
else
    ns.lib = _G.LibQuestieDB
end
local db = ns.lib and ns.lib.Quest
local L = ns.L
local fields = { "preQuestSingle", "preQuestGroup", "nextQuestInChain", "childQuests",
    "parentQuest", "zoneOrSort", "breadcrumbForQuestId", "breadcrumbs" }
local indexFields = { "preQuestSingle", "preQuestGroup", "nextQuestInChain",
    "requiredRaces", "requiredClasses", "breadcrumbForQuestId", "parentQuest" }
local maxSteps = 60
local index, building
local function isID(id)
    return type(id) == "number" and not (issecretvalue and issecretvalue(id)) and id > 0
end

local function addID(list, id)
    if not isID(id) then return end
    for _, existing in ipairs(list) do
        if existing == id then return end
    end
    list[#list + 1] = id
end

local function recordLink(index, from, to)
    if not isID(from) or from == to then return end
    index[from] = index[from] or {}
    addID(index[from], to)
end

ns.isID = isID

function ns.completed(id)
    return C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted and C_QuestLog.IsQuestFlaggedCompleted(id)
end

function ns.inLog(id)
    return C_QuestLog and C_QuestLog.GetLogIndexForQuestID and isID(C_QuestLog.GetLogIndexForQuestID(id))
end

-- Forever has race flags above bit 31. The client's bit.band truncates them.
local function excluded(mask, flag)
    return isID(mask) and isID(flag) and math.floor(mask / flag) % 2 == 0
end

function ns.startIndex(ready)
    if index or building or not db or not db.GetAllIds or not db.GetAll then return end
    local ok, ids = pcall(db.GetAllIds)
    if not ok or type(ids) ~= "table" or #ids == 0 then return end
    local enum = ns.lib.Enum or {}
    local race = enum.raceMaskById and enum.raceMaskById[select(3, UnitRace("player"))]
    local class = enum.classKeys and enum.classKeys[select(2, UnitClass("player"))]
    local result = { previous = {}, unlocks = {}, hidden = {}, intros = {}, children = {} }
    local offset = 1
    building = true
    local function scanBatch()
        for i = offset, math.min(offset + 119, #ids) do
            local id = ids[i]
            local row = db.GetAll(id, indexFields)
            if row then
                if excluded(row[4], race) or excluded(row[5], class) then
                    result.hidden[id] = true
                else
                    recordLink(result.previous, row[3], id)
                    recordLink(result.intros, row[6], id)
                    recordLink(result.children, row[7], id)
                    for _, prev in ipairs(row[1] or row[2] or {}) do
                        recordLink(result.unlocks, math.abs(prev), id)
                    end
                end
            end
        end
        offset = offset + 120
    end
    local function tick()
        if not pcall(scanBatch) then
            building = false
            ready()
        elseif offset <= #ids then
            C_Timer.After(0, tick)
        else
            index, building = result, false
            ready()
        end
    end
    C_Timer.After(0, tick)
end

local function nativeChain(id, mapID)
    local api = C_QuestLine
    if not api or not api.GetQuestLineInfo or not api.GetQuestLineQuests then return end
    local info = api.GetQuestLineInfo(id, mapID)
    if not info and mapID then info = api.GetQuestLineInfo(id) end
    if not info or not isID(info.questLineID) then return end

    local raw = api.GetQuestLineQuests(info.questLineID)
    if type(raw) ~= "table" or #raw < 2 then return end
    local ids, seen, step = {}, {}, nil
    for _, questID in ipairs(raw) do
        if not isID(questID) or seen[questID] then return end
        seen[questID] = true
        if not (index and index.hidden[questID]) then
            ids[#ids + 1] = questID
            if questID == id then step = #ids end
        end
    end
    if step and #ids > 1 then
        return { step = step, total = #ids, previous = ids[step - 1], next = ids[step + 1], ids = ids, name = info.questLineName }
    end
end

local function reader()
    local cache = {}
    local function read(id)
        if not isID(id) or not db or not db.GetAll then return end
        if cache[id] ~= nil then return cache[id] end
        local ok, values = pcall(db.GetAll, id, fields)
        if not ok or not values then
            cache[id] = false
            return false
        end
        local single, group, nextID, children, parent, area, target, intros = unpack(values, 1, #fields)
        local row = { id = id, area = area, before = {}, previous = {}, intro = {}, follow = {} }
        local function valid(other)
            return isID(other) and other ~= id and not (index and index.hidden[other])
        end
        local function append(list, ids)
            for _, other in ipairs(ids or {}) do
                if valid(other) then addID(list, other) end
            end
        end
        for _, other in ipairs(single or group or {}) do
            if other < 0 then row.signed = true end
            if valid(math.abs(other)) then addID(row.before, math.abs(other)) end
        end
        row.requires = #row.before > 1 and (single and L.any or L.all) or L.requires
        row.parent = valid(parent) and parent or nil
        row.target = valid(target) and target or nil
        row.next = valid(nextID) and nextID or nil
        append(row.intro, intros)
        append(row.intro, index and index.intros[id])
        append(row.previous, index and index.previous[id])
        addID(row.follow, row.next)
        addID(row.follow, row.target)
        append(row.follow, children)
        append(row.follow, index and index.unlocks[id])
        append(row.follow, index and index.children[id])
        cache[id] = row
        return row
    end
    return read
end

local function contains(list, id)
    for _, other in ipairs(list) do if other == id then return true end end
    return false
end

-- Extend only across an agreed pair. A junction ends the local sequence,
-- without invalidating the ordered steps already found on this side of it.
local function segment(id, read)
    local first = read(id)
    if not first or not index or first.parent or first.target then return end
    local function predecessor(row)
        if row.parent or row.target or row.signed or #row.before > 1 then return end
        local prev = row.before[1]
        for _, other in ipairs(row.previous) do
            if not contains(row.intro, other) then
                if prev and prev ~= other then return end
                prev = other
            end
        end
        if not contains(row.intro, prev) then return prev end
    end
    local function successor(row)
        if row.parent or row.target then return end
        if row.next then return row.next end
        if #row.follow == 1 then return row.follow[1] end
    end
    local ids, seen, step = { id }, { [id] = true }, 1
    local function walk(direction, reverse, backwards)
        local current = first
        while true do
            local other = direction(current)
            if not other then return true end
            local row = read(other)
            if not row or reverse(row) ~= current.id then return true end
            if seen[other] or #ids == maxSteps then return false end
            seen[other] = true
            if backwards then
                table.insert(ids, 1, other)
                step = step + 1
            else
                ids[#ids + 1] = other
            end
            current = row
        end
    end
    if walk(predecessor, successor, true) and walk(successor, predecessor, false) and #ids > 1 then
        return { ids = ids, step = step, total = #ids, previous = ids[step-1], next = ids[step+1] }
    end
end

-- Keep the surrounding connections separate from the numbered route.
local function sections(view)
    local chain, read = view.chain, view.read
    local step = chain and chain.step or 1
    local before, after, seen = {}, {}, {}
    for _, id in ipairs(view.ids) do seen[id] = true end
    local function group(list, label, ids)
        local out = {}
        for _, id in ipairs(ids) do
            if not seen[id] then out[#out + 1], seen[id] = id, true end
        end
        if #out > 0 then list[#list + 1] = { label = label, ids = out } end
    end
    local function incoming(id)
        local row = read(id)
        if not row then return end
        -- Breadcrumbs can also be listed as previous quests. Suppress both
        -- references once the introduction or its destination is done.
        if #row.intro > 0 then
            local started = ns.inLog(id) or ns.completed(id)
            for _, intro in ipairs(row.intro) do
                if started or ns.completed(intro) then seen[intro] = true end
            end
        end
        group(before, L.active, { row.parent })
        group(before, row.requires, row.before)
        group(before, L.intro, row.intro)
        group(before, L.previous, row.previous)
    end
    local function outgoing(id, side)
        local row = read(id)
        if not row then return end
        local normal, optional = {}, {}
        local unlocks = true
        for _, other in ipairs(row.follow) do
            if not seen[other] then
                local dest = read(other)
                if dest and dest.target then
                    addID(optional, other)
                else
                    if not dest or dest.parent or #dest.before ~= 1 or dest.before[1] ~= id
                        or dest.signed then unlocks = false end
                    addID(normal, other)
                end
            end
        end
        local label = side and L.also or (unlocks and #normal > 1 and L.unlocks or L.leads)
        group(after, label, normal)
        group(after, L.optional, optional)
    end
    incoming(view.id)
    outgoing(view.id, step < #view.ids)
    if chain then
        if step > 1 then incoming(view.ids[1]) end
        if step < #view.ids then outgoing(view.ids[#view.ids], false) end
    end
    return before, after
end

function ns.resolve(id, mapID)
    if not isID(id) or building or (index and index.hidden[id]) then return end
    local ok, chain = pcall(nativeChain, id, mapID)
    if not ok then chain = nil end
    local read = reader()
    chain = chain or segment(id, read)
    local view = { id = id, chain = chain, ids = chain and chain.ids or { id }, read = read }
    view.before, view.after = sections(view)
    if chain or #view.before + #view.after > 0 then return view end
    -- Once a breadcrumb is irrelevant there is no chain to draw, but its
    -- destination quest can still have a useful dungeon hint in the log.
    local row = read(id)
    if row and #row.intro > 0 then return nil, row.area end
end
