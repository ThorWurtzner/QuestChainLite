local addonName, ns = ...
local L, lib, isID = ns.L, ns.lib, ns.isID
local db = lib and lib.Quest
local completed, inLog = ns.completed, ns.inLog
local chainIcon = "|TInterface\\AddOns\\QuestChainLite\\Icon.tga:13:13:0:0|t"
-- The map atlas has a wide transparent margin around the portal.
local dungeonIcon = "|A:Dungeon:24:24:0:0|a"
local questieTags, refreshChainPanel

-- QuestieDB AreaTable IDs for confirmed dungeon areas. Used for future quests
-- whose tags the client may not have cached. Mixed areas such as Spire need a tag.
local dungeonAreas = {
    [209] = true, [491] = true, [717] = true, [718] = true, [719] = true,
    [721] = true, [722] = true, [796] = true, [978] = true, [1176] = true,
    [1337] = true, [1417] = true, [1477] = true, [1517] = true, [1581] = true,
    [1584] = true, [1585] = true, [1717] = true, [2017] = true, [2057] = true,
    [2100] = true, [2437] = true, [2557] = true, [10029] = true,
    [16544] = true, [16558] = true, [16559] = true, [16560] = true, -- City of Dalaran
    [16611] = true, [16612] = true, [16614] = true, [16615] = true, [16617] = true, -- Ruins of Lordaeron
    [16732] = true, [16877] = true, [16878] = true, [16879] = true, [16880] = true, -- Excavation Site
    [16919] = true, [17803] = true, -- Hall of Thanes and Blackrock Depths
}

local function isDungeonQuest(id, area)
    local tag
    if questieTags then
        local ok, corrected = pcall(questieTags, id)
        if ok then tag = corrected end
    end
    if not tag and C_QuestLog and C_QuestLog.GetQuestTagInfo then
        local ok, info = pcall(C_QuestLog.GetQuestTagInfo, id)
        if ok and info then tag = info.tagID end
    end
    if tag == 81 or tag == 85 then return true end -- Dungeon or Heroic
    if tag == 41 or tag == 62 or tag == 88 or tag == 89 then return false end -- PvP or raid
    return dungeonAreas[area] == true
end

local function areaName(id)
    if isID(id) and C_Map and C_Map.GetAreaInfo then
        local ok, name = pcall(C_Map.GetAreaInfo, id)
        if ok and name and name ~= "" then return name end
    end
end

-- Prefer a dungeon on the ordered route over one on a side branch.
local function dungeonInfo(view)
    local queue, seen = {}, {}
    local function enqueue(id)
        if not seen[id] and #queue < 60 then
            seen[id] = true
            queue[#queue+1] = id
        end
    end
    for i = view.chain and view.chain.step or 1, #view.ids do enqueue(view.ids[i]) end
    local ordered = #queue
    local i = 1
    while queue[i] do
        local id = queue[i]
        local row = view.read(id)
        local area = row and row.area
        if isDungeonQuest(id, area) then
            local name = dungeonAreas[area] and areaName(area)
            local label = i == 1 and L.dungeon or (i <= ordered and L.leads or L.branch)
            return dungeonIcon, name and (label .. ": " .. name) or nil
        end
        if row then
            for _, nextID in ipairs(row.follow) do enqueue(nextID) end
        end
        i = i + 1
    end
    return chainIcon
end

local function questName(id)
    local title = C_QuestLog and C_QuestLog.GetTitleForQuestID and C_QuestLog.GetTitleForQuestID(id)
    if (not title or title == "") and db and type(db.name) == "function" then
        local ok, name = pcall(db.name, id)
        if ok then title = name end
    end
    if type(title) == "string" and title ~= "" then return title end
    return L.quest:format(id), true
end

local function chainTitle(chain)
    if not chain then return L.title end
    if type(chain.name) == "string" and chain.name ~= "" then return chain.name end
    local first, missing = questName(chain.ids[1])
    if missing then return L.title end
    for i = 2, chain.total do
        if questName(chain.ids[i]) ~= first then return L.title end
    end
    return first
end

local function readyToTurnIn(id)
    return C_QuestLog and C_QuestLog.IsComplete and C_QuestLog.IsComplete(id)
end

local starterTypes = { "Npc", "Object", "Item" }
local function previewSource(id)
    if not db or not db.GetAll then return end
    local values = db.GetAll(id, { "questLevel", "startedBy" })
    if not values then return end
    local level, starters = values[1], values[2]
    -- Only give a location when there is a single, unambiguous starter.
    local count, entity, source = 0
    if starters then
        for i = 1, 3 do
            local ids = starters[i]
            if ids and #ids > 0 then
                count = count + #ids
                source = ids[1]
                entity = lib[starterTypes[i]]
            end
        end
    end
    if count ~= 1 or not entity or not entity.name then return level end
    local name = entity.name(source)
    if not name or name == "" then return level end
    local zone = entity ~= lib.Item and entity.zoneID and areaName(entity.zoneID(source))
    return level, zone and (name .. " · " .. zone) or name
end

local panel, mapPanelHooked, questGiverHooked, panelRefreshQueued
local requestedTitles = {}
local headerHeight = 54
local hoveredRow
local requestedRewardItems = {}
local requestedRewardQuests = {}

local function hideRowPreview(row)
    if GameTooltip and GameTooltip:IsOwned(row) then GameTooltip:Hide() end
end

local function leavePanelRow(row)
    if hoveredRow == row then hoveredRow = nil end
    hideRowPreview(row)
end

local function previewObjectives(id)
    local lines = {}
    local function addText(text)
        if type(text) ~= "string" or (issecretvalue and issecretvalue(text)) then return end
        text = text:gsub("%$[Bb]", " "):gsub("%s+", " "):match("^%s*(.-)%s*$")
        if text ~= "" and #lines < 6 then lines[#lines + 1] = text end
    end

    local api = C_QuestLog
    if api and type(api.GetQuestObjectives) == "function" then
        local ok, objectives = pcall(api.GetQuestObjectives, id)
        if ok and type(objectives) == "table" then
            for _, objective in ipairs(objectives) do addText(objective.text) end
        end
    end
    if #lines > 0 then return lines end

    if db and type(db.objectivesText) == "function" then
        local ok, objectives = pcall(db.objectivesText, id)
        if ok and type(objectives) == "table" then
            for _, text in ipairs(objectives) do addText(text) end
        end
    end
    if #lines > 0 then return lines end

    if QuestFrame and panel and panel:GetParent() == QuestFrame
        and QuestFrame:IsVisible() and GetQuestID() == id
        and type(GetObjectiveText) == "function" then
        local ok, text = pcall(GetObjectiveText)
        if ok then addText(text) end
    end
    return lines
end

local function previewRewardGroup(id, choice)
    local items = {}
    local fromNPC = QuestFrame and panel and panel:GetParent() == QuestFrame
        and QuestFrame:IsVisible() and GetQuestID() == id
    local kind = choice and "choice" or "reward"
    local getCount, getInfo
    if fromNPC then
        getCount = choice and GetNumQuestChoices or GetNumQuestRewards
        getInfo = GetQuestItemInfo
    else
        getCount = choice and GetNumQuestLogChoices or GetNumQuestLogRewards
        getInfo = choice and GetQuestLogChoiceInfo or GetQuestLogRewardInfo
    end
    if type(getCount) ~= "function" or type(getInfo) ~= "function" then return items end
    local ok, count
    if fromNPC then ok, count = pcall(getCount) else ok, count = pcall(getCount, id) end
    if not ok or type(count) ~= "number" then return items end
    for index = 1, count do
        local loaded, name, texture, quantity, quality, usable, itemID
        local itemReward = true
        if fromNPC then
            loaded, name, texture, quantity, quality, usable, itemID = pcall(getInfo, kind, index)
            if type(GetQuestItemInfoLootType) == "function" then
                local checked, lootType = pcall(GetQuestItemInfoLootType, kind, index)
                itemReward = checked and lootType == 0
            end
        else
            loaded, name, texture, quantity, quality, usable, itemID = pcall(getInfo, index, id)
        end
        if loaded and itemReward and isID(itemID) then
            if (not name or name == "" or not texture or not quality) and C_Item and C_Item.GetItemInfo then
                local ok, itemName, _, rarity, _, _, _, _, _, _, icon = pcall(C_Item.GetItemInfo, itemID)
                if ok and itemName then
                    name, texture, quality = itemName, texture or icon, quality or rarity
                end
            end
            local color = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
            if type(name) == "string" and name ~= "" and texture and color then
                local text = ("|T%s:14:14:0:0|t %s"):format(texture, name)
                if type(quantity) == "number" and quantity > 1 then
                    text = text .. (" x%d"):format(quantity)
                end
                items[#items + 1] = { text = text, color = color }
            elseif not requestedRewardItems[itemID] and C_Item and C_Item.RequestLoadItemDataByID then
                requestedRewardItems[itemID] = true
                pcall(C_Item.RequestLoadItemDataByID, itemID)
            end
        end
    end
    return items
end

local function loadPreviewRewards(id)
    if requestedRewardQuests[id] or type(HaveQuestRewardData) ~= "function"
        or not C_TaskQuest or type(C_TaskQuest.RequestPreloadRewardData) ~= "function" then return end
    local ok, ready = pcall(HaveQuestRewardData, id)
    if ok and not ready then
        requestedRewardQuests[id] = true
        pcall(C_TaskQuest.RequestPreloadRewardData, id)
    end
end

local function addRewardGroup(tooltip, items, label)
    if #items == 0 then return end
    tooltip:AddLine(" ")
    tooltip:AddLine(label, 0.78, 0.78, 0.78)
    for _, item in ipairs(items) do
        local color = item.color
        tooltip:AddLine(item.text, color.r, color.g, color.b, true)
    end
end

local function canOpen(id)
    return panel and panel.questID ~= id and panel:GetParent() ~= QuestFrame
        and QuestMapFrame_ShowQuestDetails and inLog(id) and not (InCombatLockdown and InCombatLockdown())
end

local function addRequirements(tooltip, record)
    if not record then return end
    if record.parent then
        tooltip:AddLine(L.active .. ": " .. questName(record.parent), 1, 0.82, 0.35, true)
    end
    if #record.before < 2 then return end
    tooltip:AddLine(record.requires, 0.78, 0.78, 0.78)
    for i, id in ipairs(record.before) do
        if i > 6 then
            tooltip:AddLine(L.more:format(#record.before - 6), 0.78, 0.78, 0.78)
            break
        end
        local done = completed(id)
        local marker = done and "|TInterface\\RaidFrame\\ReadyCheck-Ready:12:12|t " or "- "
        tooltip:AddLine(marker .. questName(id), done and 0.5 or 1, 1, done and 0.5 or 1, true)
    end
end

local function refreshRowPreview()
    local row = hoveredRow
    if not row then return end
    if not row:IsVisible() or not row:IsMouseOver() or not isID(row.questID) then
        leavePanelRow(row)
        return
    end
    local id = row.questID
    local lines = previewObjectives(id)
    local rewards = previewRewardGroup(id, false)
    local choices = previewRewardGroup(id, true)
    loadPreviewRewards(id)
    if (#lines == 0 or #rewards + #choices == 0)
        and not requestedTitles[id] and C_QuestLog and C_QuestLog.RequestLoadQuestByID then
        requestedTitles[id] = true
        pcall(C_QuestLog.RequestLoadQuestByID, id)
    end
    local ok, level, source = pcall(previewSource, id)
    local record = row.record
    local active = inLog(id)
    if #lines + #rewards + #choices == 0 and not source and not active
        and not (record and (#record.before > 1 or record.parent)) and not row.destination then
        hideRowPreview(row)
        return
    end
    local title = questName(id)
    if ok and isID(level) then title = ("[%d] %s"):format(level, title) end
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    GameTooltip:SetText(title, 1, 0.82, 0, 1, true)
    if source then GameTooltip:AddLine(source, 0.76, 0.78, 0.82, true) end
    if active and readyToTurnIn(id) then
        GameTooltip:AddLine(L.ready, 0.6, 1, 0.6)
    elseif active and panel.questID ~= id and not canOpen(id) then
        GameTooltip:AddLine(L.log, 0.6, 1, 0.6)
    end
    if row.destination then GameTooltip:AddLine(row.destination, 1, 0.82, 0.35, true) end
    addRequirements(GameTooltip, record)
    for _, text in ipairs(lines) do GameTooltip:AddLine(text, 1, 1, 1, true) end
    addRewardGroup(GameTooltip, rewards, L.rewards)
    addRewardGroup(GameTooltip, choices, L.choose)
    if canOpen(id) then GameTooltip:AddLine(L.open, 0.7, 0.8, 1, true) end
    GameTooltip:Show()
end

local function createChainPanel(host)
    local frame = CreateFrame("Frame", nil, host)
    frame:Hide()
    frame:SetFrameLevel(host:GetFrameLevel() + 6)
    frame:SetClampedToScreen(true)

    local paper = frame:CreateTexture(nil, "BACKGROUND")
    -- The border atlas has transparent outer edges. Keep parchment under
    -- its inner rim, including behind the header and bottom corners.
    paper:SetPoint("TOPLEFT", frame, "TOPLEFT", 6, -6)
    paper:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -6, 6)
    paper:SetAtlas("QuestDetailsBackgrounds")

    local header = frame:CreateTexture(nil, "ARTWORK", nil, -1)
    header:SetPoint("TOPLEFT", frame, "TOPLEFT", 6, -6)
    header:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -6, -6)
    header:SetHeight(headerHeight - 6)
    header:SetAtlas("questlog-reward-top-frame")

    local border = CreateFrame("Frame", nil, frame, "QuestLogBorderFrameTemplate")
    border:ClearAllPoints()
    border:SetAllPoints(frame)
    border:SetFrameLevel(frame:GetFrameLevel() + 1)

    frame.title = frame:CreateFontString(nil, "OVERLAY", "QuestFont_Huge")
    frame.title:SetPoint("TOPLEFT", frame, "TOPLEFT", 12, -11)
    frame.title:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -12, -11)
    frame.title:SetTextColor(0.90, 0.79, 0.67)
    frame.title:SetMaxLines(1)

    frame.progress = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    frame.progress:SetPoint("CENTER", frame, "TOP", 0, -40)
    frame.progress:SetTextColor(0.82, 0.70, 0.54)

    local scroll = CreateFrame("ScrollFrame", "QuestChainLiteChainScroll", frame, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", frame, "TOPLEFT", 12, -headerHeight)
    scroll.scrollBarHideable = true
    frame.scroll, frame.bar = scroll, scroll.ScrollBar or QuestChainLiteChainScrollScrollBar
    frame.body = CreateFrame("Frame", nil, scroll)
    frame.body:SetSize(1, 1)
    scroll:SetScrollChild(frame.body)
    frame.rows = {}
    return frame
end

local function positionChainPanel(frame, details, map)
    local anchor = map or details
    local scale = frame:GetEffectiveScale()
    local function edge(owner, method)
        local value = owner[method](owner)
        return value and value * owner:GetEffectiveScale() / scale
    end
    local anchorTop = edge(anchor, "GetTop")
    local detailTop = edge(details, "GetTop")
    if not anchorTop or not detailTop then return end

    local screenBottom = edge(UIParent, "GetBottom") or 0
    local screenLeft = edge(UIParent, "GetLeft") or 0
    local screenRight = edge(UIParent, "GetRight") or 0
    local rightWidth = screenRight - (edge(anchor, "GetRight") or screenRight) - 20
    local leftWidth = (edge(anchor, "GetLeft") or screenLeft) - screenLeft - 20
    local top = detailTop - 12
    local rightTop = top
    if map then
        for _, tab in ipairs(QuestMapFrame.TabButtons or {}) do
            if tab:IsVisible() then rightTop = math.min(rightTop, (edge(tab, "GetBottom") or rightTop) - 8) end
        end
    end
    local portrait = QuestModelScene
    if portrait and portrait:IsVisible() and portrait:GetParent() == anchor then
        rightTop = math.min(rightTop, (edge(portrait, "GetBottom") or rightTop) - 8)
        local text = portrait.ModelTextFrame
        if text and text:IsVisible() then rightTop = math.min(rightTop, (edge(text, "GetBottom") or rightTop) - 8) end
    end

    frame:ClearAllPoints()
    local width
    local minWidth = map and 200 or 160
    if rightWidth >= minWidth and rightTop - screenBottom >= 180 then
        top, width = rightTop, rightWidth
        frame:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 9, top - anchorTop)
    elseif leftWidth >= minWidth then
        width = leftWidth
        frame:SetPoint("TOPRIGHT", anchor, "TOPLEFT", -9, top - anchorTop)
    elseif map then
        -- Keep the quest parchment clear even when there is no room outside the map.
        width = math.max(160, (edge(details, "GetLeft") or screenLeft) - screenLeft - 19)
        frame:SetPoint("TOPRIGHT", details, "TOPLEFT", -9, top - detailTop)
    else
        return
    end
    return math.min(248, width), math.max(132, math.min(420, top - screenBottom - 12))
end

local function getPanelRow(frame, i)
    if frame.rows[i] then return frame.rows[i] end
    local row = CreateFrame("Button", nil, frame.body)
    row:RegisterForClicks("LeftButtonUp")
    row:SetScript("OnClick", function(self)
        if self.toggle then
            panel.expanded[self.toggle] = not panel.expanded[self.toggle]
            refreshChainPanel()
        elseif self.questID and canOpen(self.questID) then
            QuestMapFrame_ShowQuestDetails(self.questID)
        end
    end)
    row:EnableMouse(true)
    row:SetScript("OnEnter", function(self)
        if not self.questID then return end
        hoveredRow = self
        refreshRowPreview()
    end)
    row:SetScript("OnLeave", leavePanelRow)
    row:SetScript("OnHide", leavePanelRow)
    -- A tapered wash of ink keeps the parchment visible at both edges.
    local light = CreateColor(0.63, 0.29, 0.04, 0)
    local dark = CreateColor(0.63, 0.29, 0.04, 0.26)
    row.highlight = row:CreateTexture(nil, "BACKGROUND")
    row.highlight:SetPoint("TOPLEFT", row, "TOPLEFT", 0, -1)
    row.highlight:SetPoint("BOTTOMRIGHT", row, "BOTTOM", 0, 1)
    row.highlight:SetColorTexture(1, 1, 1)
    row.highlight:SetGradient("HORIZONTAL", light, dark)
    row.highlightRight = row:CreateTexture(nil, "BACKGROUND")
    row.highlightRight:SetPoint("TOPLEFT", row, "TOP", 0, -1)
    row.highlightRight:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 1)
    row.highlightRight:SetColorTexture(1, 1, 1)
    row.highlightRight:SetGradient("HORIZONTAL", dark, light)
    row.number = row:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    row.number:SetShadowOffset(0, 0)
    row.number:SetPoint("TOPRIGHT", row, "TOPLEFT", 18, -6)
    row.dungeon = row:CreateTexture(nil, "ARTWORK")
    row.dungeon:SetAtlas("Dungeon")
    row.dungeon:SetSize(32, 32)
    row.dungeon:Hide()
    row.text = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    row.text:SetJustifyH("LEFT")
    row.text:SetShadowOffset(0, 0)
    row.text:SetWordWrap(true)
    row.text:SetNonSpaceWrap(true)
    row.done = row:CreateTexture(nil, "ARTWORK")
    row.done:SetPoint("TOPRIGHT", row, "TOPRIGHT", -3, -5)
    row.done:SetSize(13, 13)
    row.done:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready")
    frame.rows[i] = row
    return row
end

local function hideChainPanel()
    if panel and panel.questID then
        if hoveredRow then leavePanelRow(hoveredRow) end
        panel:Hide()
        UIFrameFadeRemoveFrame(panel)
        panel:SetAlpha(1)
        panel.questID = nil
    end
end

local function panelEntries(view, expanded)
    local entries, numbers = {}, {}
    local function append(groups, side)
        for i, group in ipairs(groups) do
            local key = side .. i
            local ids = group.ids
            entries[#entries+1] = group.label
            local limit = expanded[key] and #ids or math.min(6, #ids)
            for j = 1, limit do entries[#entries+1] = ids[j] end
            if #ids > 6 then
                entries[#entries+1] = {
                    key = key, label = expanded[key] and L.less or L.more:format(#ids - limit),
                }
            end
        end
    end
    append(view.before, "before")
    for i, id in ipairs(view.ids) do
        entries[#entries+1] = id
        if view.chain then numbers[id] = i end
    end
    append(view.after, "after")
    return entries, numbers
end

local function markState(row, id, selected)
    local showStatus, turnedIn = false, false
    row.done:SetVertexColor(1, 1, 1)
    if inLog(id) then
        local ready = readyToTurnIn(id)
        row.done:SetTexture(ready and "Interface\\GossipFrame\\ActiveQuestIcon"
            or "Interface\\GossipFrame\\AvailableQuestIcon")
        if ready then row.done:SetVertexColor(0.45, 1, 0.45) end
        showStatus = ready or not selected
    elseif not selected and completed(id) then
        row.done:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready")
        showStatus, turnedIn = true, true
    end
    row.done:SetShown(showStatus)
    -- Align the portal with the checkmark column on the first line. Only
    -- allocate a second slot when the row actually has both markers.
    row.textInset = 46
    if row.isDungeon then
        local shift = showStatus and 17 or 0
        row.dungeon:ClearAllPoints()
        row.dungeon:SetPoint("CENTER", row.done, "CENTER", -shift, 0)
        row.textInset = row.textInset + shift
    end
    return turnedIn
end

local function progressText(view)
    local chain = view.chain
    if chain then return ("%d/%d"):format(chain.step, chain.total) end
    local record = view.read(view.id)
    if record and record.requires == L.all then
        local done = 0
        for _, id in ipairs(record.before) do
            if completed(id) then done = done + 1 end
        end
        return L.requirements:format(done, #record.before)
    end
    local count = 0
    for _, group in ipairs(view.after) do count = count + #group.ids end
    if count > 1 then return L.follow:format(count) end
    if record and record.target then return L.intro end
    if count == 1 then return L.oneFollow end
    return L.related
end

-- Questie already names the quest. Only repeat its title when the pin
-- represents more than one quest and the step would otherwise be ambiguous.
local function hasOtherQuests(tooltip, id)
    for other in pairs(tooltip.questOrder or {}) do
        if other ~= id then return true end
    end
    for _, quests in pairs(tooltip.npcAndObjectOrder or {}) do
        for _, quest in pairs(quests) do
            if quest.questId and quest.questId ~= id then return true end
        end
    end
    return false
end

local function addChain(tooltip, id, mapID, onMap)
    local view, area = ns.resolve(id, mapID)
    if not view then
        if onMap or not dungeonAreas[area] or not isDungeonQuest(id, area) then return end
        local name = areaName(area)
        if not name then return end
        tooltip:AddLine(dungeonIcon .. " " .. L.dungeon .. ": " .. name, 1, 0.82, 0.35, true)
        return true
    end
    local icon, destination = dungeonInfo(view)
    local caption = progressText(view)
    if caption == L.related and destination then
        caption = destination
    elseif caption == L.related then
        caption = L.title
    elseif destination then
        caption = caption .. "  ·  |cffffd580" .. destination .. "|r"
    end
    if onMap and hasOtherQuests(tooltip, id) then
        caption = questName(id) .. "  ·  " .. caption
    end
    tooltip:AddLine(icon .. " " .. caption, 0.84, 0.81, 0.73, true)
    return true
end

local function showChainPanel(host, map, view)
    local id, chain, read = view.id, view.chain, view.read
    local icon, destination = dungeonInfo(view)
    panel = panel or createChainPanel(host)
    local opening = not panel:IsVisible()
    local reopening = panel.questID ~= id or panel:GetParent() ~= host
    if reopening then panel.expanded = {} end
    local entries, numbers = panelEntries(view, panel.expanded)
    if panel:GetParent() ~= host then
        panel:SetParent(host)
        panel:SetFrameLevel(host:GetFrameLevel() + 6)
    end
    local width, maxHeight = positionChainPanel(panel, host, map)
    if not width then hideChainPanel() return end
    local previousScroll = not reopening and panel.scroll:GetVerticalScroll() or 0
    panel.questID = id
    panel:SetWidth(width)
    panel.title:SetText(chainTitle(chain))
    if panel.title.IsTruncated and panel.title:IsTruncated() then panel.title:SetText(L.title) end
    panel.progress:SetWidth(width - 18)
    panel.progress:SetMaxLines(1)
    panel.progress:SetText(icon .. "  " .. progressText(view))

    for i, entry in ipairs(entries) do
        local row = getPanelRow(panel, i)
        local section = type(entry) ~= "number"
        row.toggle = type(entry) == "table" and entry.key or nil
        local selected = entry == id
        row.questID = not section and entry or nil
        row.record = not section and read(entry) or nil
        row.destination = selected and destination or nil
        row:EnableMouse(not section or row.toggle ~= nil)
        row.highlight:SetShown(selected)
        row.highlightRight:SetShown(selected)
        if selected then
            row.number:SetTextColor(0.38, 0.12, 0.02)
        else
            row.number:SetTextColor(0.46, 0.29, 0.15)
        end
        row.text:ClearAllPoints()
        row.text:SetPoint("TOPLEFT", row, "TOPLEFT", section and 6 or 26, -5)
        row.isDungeon = not section and isDungeonQuest(entry, row.record and row.record.area)
        row.dungeon:SetShown(row.isDungeon)
        if section then
            row.textInset = 12
            row.number:SetText("")
            row.text:SetText(row.toggle and entry.label or entry)
            row.text:SetTextColor(0.44, 0.24, 0.09)
            row.done:Hide()
        else
            local name, missing = questName(entry)
            if missing and not requestedTitles[entry] and C_QuestLog and C_QuestLog.RequestLoadQuestByID then
                requestedTitles[entry] = true
                pcall(C_QuestLog.RequestLoadQuestByID, entry)
            end
            local done = markState(row, entry, selected)
            row.number:SetText(numbers[entry] and tostring(numbers[entry]) or (selected and ">" or "-"))
            row.text:SetText(name)
            if selected then
                row.text:SetTextColor(0.22, 0.10, 0.03)
            elseif done then
                row.text:SetTextColor(0.26, 0.31, 0.15)
            else
                row.text:SetTextColor(0.27, 0.18, 0.10)
            end
        end
        row:Show()
    end
    for i = #entries + 1, #panel.rows do panel.rows[i]:Hide() end

    -- Only reserve a scrollbar gutter when needed. Measure again at the
    -- narrower width so wrapped titles and the selected row stay aligned.
    local function layout(right)
        local bodyWidth = width - 12 - right
        panel.scroll:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -right, 10)
        panel.body:SetWidth(bodyWidth)
        local offset, selectedTop, selectedBottom = 4, 0, 0
        for i = 1, #entries do
            local row = panel.rows[i]
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", panel.body, "TOPLEFT", 0, -offset)
            row:SetWidth(bodyWidth)
            row.text:SetWidth(bodyWidth - row.textInset)
            local height = math.max(24, row.text:GetStringHeight() + 10)
            row:SetHeight(height)
            if row.questID == id then selectedTop, selectedBottom = offset, offset + height end
            offset = offset + height
        end
        return offset + 4, selectedTop, selectedBottom
    end
    local bodyHeight, selectedTop, selectedBottom = layout(12)
    if bodyHeight > maxHeight - headerHeight - 10 then
        bodyHeight, selectedTop, selectedBottom = layout(25)
    end
    local height = math.min(maxHeight, headerHeight + bodyHeight + 10)
    local viewport = height - headerHeight - 10
    panel.body:SetHeight(bodyHeight)
    panel:SetHeight(height)
    panel:Show()
    if opening and GetCVar("instantQuestText") ~= "1" then
        UIFrameFadeIn(panel, 0.14, 0.35, 1)
    elseif not opening and reopening then
        UIFrameFadeRemoveFrame(panel)
        panel:SetAlpha(1)
    end
    panel.scroll:UpdateScrollChildRect()
    if reopening and selectedBottom > viewport then
        previousScroll = math.max(0, selectedTop - math.floor(viewport / 3))
    end
    panel.scroll:SetVerticalScroll(math.min(previousScroll, math.max(0, bodyHeight - viewport)))
    if panel.bar then panel.bar:SetShown(bodyHeight > viewport) end
    refreshRowPreview()
end

local function isVisible(frame)
    return frame and frame:IsVisible()
end

local function viewedQuest()
    if isVisible(QuestFrame) and (isVisible(QuestFrameDetailPanel)
        or isVisible(QuestFrameProgressPanel) or isVisible(QuestFrameRewardPanel)) then
        local mapID = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
        return QuestFrame, GetQuestID(), mapID
    end
    local details = QuestMapFrame and QuestMapFrame.DetailsFrame
    if WorldMapFrame and isVisible(details) then
        return details, details.questID, WorldMapFrame:GetMapID(), WorldMapFrame
    end
end

local function updateChainPanel()
    local host, id, mapID, map = viewedQuest()
    if not isID(id) then
        hideChainPanel()
        return
    end
    local view = ns.resolve(id, mapID)
    if view then
        showChainPanel(host, map, view)
    else
        hideChainPanel()
    end
end

refreshChainPanel = function()
    if panelRefreshQueued then return end
    panelRefreshQueued = true
    C_Timer.After(0, function()
        panelRefreshQueued = false
        updateChainPanel()
    end)
end

local function onPanelHostHidden(host)
    if panel and panel:GetParent() == host then hideChainPanel() end
    refreshChainPanel()
end

local function hookChainPanel()
    if not questGiverHooked and QuestFrame then
        questGiverHooked = true
        QuestFrame:HookScript("OnShow", refreshChainPanel)
        QuestFrame:HookScript("OnHide", onPanelHostHidden)
        refreshChainPanel()
    end
    if mapPanelHooked or not QuestMapFrame or not QuestMapFrame.DetailsFrame or not WorldMapFrame
        or type(QuestMapFrame_ShowQuestDetails) ~= "function" then return end
    mapPanelHooked = true
    hooksecurefunc("QuestMapFrame_ShowQuestDetails", refreshChainPanel)
    QuestMapFrame.DetailsFrame:HookScript("OnShow", refreshChainPanel)
    QuestMapFrame.DetailsFrame:HookScript("OnHide", onPanelHostHidden)
    WorldMapFrame:HookScript("OnSizeChanged", refreshChainPanel)
    refreshChainPanel()
end

-- The stock quest log fires this after building its existing hover tooltip.
if EventRegistry and EventRegistry.RegisterCallback then
    EventRegistry:RegisterCallback("QuestMapLogTitleButton.OnEnter", function(_, button, id)
        if not isID(id) or not GameTooltip:IsOwned(button) then return end
        local mapID = WorldMapFrame and WorldMapFrame:GetMapID()
        if addChain(GameTooltip, id, mapID, false) then GameTooltip:Show() end
    end, {})
end

-- Questie's map tooltip layout is optional. Post-hook rendering so the summary
-- survives Questie's modifier-key redraws and stays inside its normal tooltip.
local function hookQuestieMap()
    if not QuestieLoader or type(QuestieLoader.ImportModule) ~= "function" then return end
    local imported, db = pcall(QuestieLoader.ImportModule, QuestieLoader, "QuestieDB")
    if imported and db and type(db.GetQuestTagInfo) == "function" then questieTags = db.GetQuestTagInfo end
    local ok, layout = pcall(QuestieLoader.ImportModule, QuestieLoader, "TooltipLayout")
    if not ok or not layout or type(layout.Render) ~= "function" then return end
    hooksecurefunc(layout, "Render", function(_, tooltip)
        local icon = tooltip._owner
        local data = icon and icon.data
        if not data or not data.QuestData or icon.miniMapIcon or not isID(data.Id) then return end
        if not tooltip._Rebuild or not tooltip:IsOwned(icon) then return end
        addChain(tooltip, data.Id, icon.UiMapID, true)
    end)
    return true
end

local function indexWhenReady()
    local function build()
        ns.startIndex(refreshChainPanel)
    end
    local api = Questie and Questie.API
    if api and type(api.RegisterOnReady) == "function" then
        api.RegisterOnReady(build)
    else
        build()
    end
end

local loader = CreateFrame("Frame")
local mapHooked = hookQuestieMap()
hookChainPanel()
loader:RegisterEvent("ADDON_LOADED")
loader:RegisterEvent("QUEST_DATA_LOAD_RESULT")
loader:RegisterEvent("QUEST_TURNED_IN")
loader:RegisterEvent("QUEST_DETAIL")
loader:RegisterEvent("QUEST_PROGRESS")
loader:RegisterEvent("QUEST_COMPLETE")
loader:RegisterEvent("QUEST_GREETING")
loader:RegisterEvent("QUEST_FINISHED")
loader:RegisterEvent("DISPLAY_SIZE_CHANGED")
loader:RegisterEvent("UI_SCALE_CHANGED")
loader:RegisterEvent("QUEST_LOG_UPDATE")
loader:RegisterEvent("QUEST_ITEM_UPDATE")
loader:RegisterEvent("ITEM_DATA_LOAD_RESULT")
loader:SetScript("OnEvent", function(_, event, arg, success)
    if event == "QUEST_LOG_UPDATE" then
        if panel and panel:IsVisible() then
            for _, row in ipairs(panel.rows) do
                if row.questID and row:IsVisible() then
                    local inset = row.textInset
                    markState(row, row.questID, row.questID == panel.questID)
                    if row.textInset ~= inset then refreshChainPanel() end
                end
            end
            refreshRowPreview()
        end
    elseif event == "QUEST_ITEM_UPDATE" then
        refreshRowPreview()
    elseif event == "ITEM_DATA_LOAD_RESULT" then
        if success and requestedRewardItems[arg] then refreshRowPreview() end
    elseif event == "ADDON_LOADED" then
        hookChainPanel()
        if arg == addonName or arg == "Questie" or arg == "QuestieDB" then
            if not mapHooked then mapHooked = hookQuestieMap() end
            indexWhenReady()
        end
    elseif event ~= "QUEST_DATA_LOAD_RESULT" or (success and requestedTitles[arg]) then
        refreshChainPanel()
    end
end)
