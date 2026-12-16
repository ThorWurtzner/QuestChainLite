-- Small stand-ins for the quest log, Questie pin renderer and quest giver.
local ns = ...
local loader, panel, selected, hover, pin, show
local frame = {}
local function noop() end
for method in ([[
    SetHeight SetAllPoints SetTextColor SetMaxLines SetJustifyH
    SetShadowOffset SetWordWrap SetNonSpaceWrap SetClampedToScreen SetFrameLevel
    SetScrollChild UpdateScrollChildRect SetVerticalScroll SetTexture
    SetVertexColor SetColorTexture EnableMouse RegisterForClicks
    HookScript RegisterEvent SetAlpha
]]):gmatch("%S+") do frame[method] = noop end
function CreateColor(r,g,b,a) return {r=r,g=g,b=b,a=a} end
function frame:SetGradient(_, left, right) self.left, self.right = left, right end
function frame:SetWidth(width) self.width = width end
function frame:SetSize(width, height) self.width, self.height = width, height end
function frame:ClearAllPoints() self.points = {} end
function frame:SetPoint(point, relative, anchor, x, y)
    self.points = self.points or {}
    self.points[point] = { relative = relative, anchor = anchor, x = x, y = y }
end
function frame:GetParent() return self.parent end
function frame:SetParent(p) self.parent = p end
function frame:SetScript(key, fn) self[key] = fn end
function frame:Show() self.visible = true end
function frame:Hide() self.visible = false end
function frame:SetShown(value) self.visible = value end
function frame:IsVisible() return self.visible end
function frame:IsMouseOver() return true end
function frame:IsOwned(owner) return owner == self.owner end
function frame:SetOwner(owner) self.owner = owner end
function frame:SetText(text) self.value = text end
function frame:AddLine(text) self.value = self.value .. "\n" .. text end
function frame:GetFrameLevel() return 1 end
local top = 900
function frame:GetTop() return top end
function frame:GetLeft() return 0 end
function frame:GetRight() return self == UIParent and 1700 or 900 end
function frame:GetBottom() return 0 end
function frame:GetEffectiveScale() return 1 end
function frame:GetStringHeight() return 14 end
function frame:GetVerticalScroll() return 0 end
function frame:GetMapID() return 1 end
local function new(parent)
    return setmetatable({ visible = true, parent = parent }, { __index = frame })
end
local paper
function frame:SetAtlas(atlas)
    self.atlas = atlas
    if atlas == "QuestDetailsBackgrounds" then paper = self end
end
frame.CreateTexture, frame.CreateFontString = new, new
function CreateFrame(kind, _, parent)
    local f = new(parent)
    if not parent then loader = f end
    if parent == QuestMapFrame.DetailsFrame or parent == QuestFrame then panel = f end
    return f
end
UIParent, GameTooltip, WorldMapFrame, QuestFrame = new(), new(), new(), new()
QuestMapFrame = { DetailsFrame = new() }
QuestFrameDetailPanel = new()
QuestFrame:Hide()
function GetCVar() return "1" end
function GetQuestID() return 3 end
UIFrameFadeRemoveFrame = noop
function QuestMapFrame_ShowQuestDetails(id) selected = id end
EventRegistry = { RegisterCallback = function(_, _, fn) hover = fn end }
QuestieLoader = { ImportModule = function() return { Render = noop } end }
function hooksecurefunc(target, key, fn)
    if key == "Render" then pin = fn
    elseif target == "QuestMapFrame_ShowQuestDetails" then show = key end
end
C_Map = { GetAreaInfo = function(id) return id == 1581 and "The Deadmines" or "Westfall" end }
C_QuestLog = {
    GetLogIndexForQuestID = function(id) return id == 8 and 2 or nil end,
    IsQuestFlaggedCompleted = function(id) return id == 5 or id == 28 end,
    IsComplete = function(id) return id == 8 end,
}
ITEM_QUALITY_COLORS = { [2] = { r = 0, g = 1, b = 0 } }
function GetNumQuestLogChoices() return 1 end
function GetQuestLogChoiceInfo() return nil, nil, 2, nil, true, 123 end
C_Item = { GetItemInfo = function() return "Reward", nil, 2, nil, nil, nil, nil, nil, nil, 123 end }
assert(loadfile("QuestChainLite.lua"))("QuestChainLite", ns)
loader:OnEvent("ADDON_LOADED", "QuestChainLite")
local function open(id)
    QuestMapFrame.DetailsFrame.questID = id
    show()
end
local function find(id)
    for _, row in ipairs(panel.rows) do
        if row.visible and (row.questID == id or row.toggle == id) then return row end
    end
    error("Missing row " .. id)
end
local function expect(s) assert(GameTooltip.value:find(s, 1, true), GameTooltip.value) end
open(3)
assert(panel.title.value == "Hunt" and panel.progress.value == "|A:Dungeon:24:24:0:0|a  2/3")
assert(find(3).number.value == "2" and find(3).highlight.visible)
assert(paper.points.TOPLEFT.x == 6 and paper.points.BOTTOMRIGHT.y == 6)
assert(panel.body.width == panel.width - 24)
assert(find(3).highlight.left.a == 0 and find(3).highlightRight.right.a == 0)
assert(find(3).highlight.right.a == find(3).highlightRight.left.a)
assert(find(4).dungeon.visible and not find(3).dungeon.visible)
assert(find(4).text.points.TOPLEFT.x == find(3).text.points.TOPLEFT.x)
open(4)
assert(not find(3).highlight.visible and not find(3).highlightRight.visible)
assert(find(4).highlight.visible and find(4).highlightRight.visible)
local dungeonRow = find(4)
local marker = dungeonRow.dungeon
assert(marker.atlas == "Dungeon" and marker.width == 32 and marker.height == 32)
local function checkSlot(shift)
    local point = marker.points.CENTER
    assert(point.relative == dungeonRow.done and point.anchor == "CENTER")
    assert(point.x == -shift and point.y == 0 and marker.visible)
    assert(dungeonRow.done.visible == (shift > 0))
    assert(dungeonRow.text.width == panel.body.width - 46 - shift)
end
checkSlot(0)
local getIndex, isComplete = C_QuestLog.GetLogIndexForQuestID, C_QuestLog.IsComplete
C_QuestLog.GetLogIndexForQuestID = function(id) return id == 4 and 1 or getIndex(id) end
C_QuestLog.IsComplete = function(id) return id == 4 or isComplete(id) end
loader:OnEvent("QUEST_LOG_UPDATE")
checkSlot(17)
C_QuestLog.IsComplete = isComplete
loader:OnEvent("QUEST_LOG_UPDATE")
checkSlot(0)
open(3)
checkSlot(17)
C_QuestLog.GetLogIndexForQuestID = getIndex
open(3)
checkSlot(0)
local row = find(6)
row:OnEnter()
expect("[42] Finale")
expect("Guide · Westfall")
expect("Requires all")
expect("ReadyCheck-Ready")
expect("Objective 6")
expect("Choose one")
expect("Reward x2")
row:OnClick()
assert(not selected)
row:OnLeave()
row = find(8)
row:OnEnter()
expect("Ready to turn in")
expect("Click to view")
row:OnClick()
assert(selected == 8)
row:OnLeave()
local button = {}
GameTooltip.owner, GameTooltip.value = button, ""
hover(nil, button, 27)
expect("Dungeon: The Deadmines")
assert(not GameTooltip.value:find("Old hint") and not GameTooltip.value:find("Optional"))
open(27)
assert(not panel.visible)
GameTooltip.value = ""
hover(nil, button, 3)
expect("|A:Dungeon:24:24:0:0|a 2/3")
expect("Leads to: The Deadmines")
assert(not GameTooltip.value:find("Side") and not GameTooltip.value:find("Next:"))
local icon = { data = { QuestData = true, Id = 3 } }
GameTooltip.owner, GameTooltip._owner, GameTooltip._Rebuild, GameTooltip.value = icon, icon, noop, "Hunt"
GameTooltip.npcAndObjectOrder = { Guide = { Hunt = {questId = 3} } }
pin(nil, GameTooltip)
expect("|A:Dungeon:24:24:0:0|a 2/3")
assert(select(2, GameTooltip.value:gsub("\n", "")) == 1)
assert(select(2, GameTooltip.value:gsub("Hunt", "")) == 1)
assert(not GameTooltip.value:find("Next:") and not GameTooltip.value:find("Side"))
GameTooltip.value = ""
GameTooltip.npcAndObjectOrder.Guide.Side = {questId = 8}
pin(nil, GameTooltip)
expect("Hunt")
GameTooltip.value = ""
icon.data.Id = 11
pin(nil, GameTooltip)
assert(GameTooltip.value == "")
open(6)
assert(panel.progress.value:find("Requirements 1/2"))
top = 230
open(17)
assert(panel.body.width == panel.width - 37)
assert(panel.progress.value:find("9 follow-ups", 1, true))
assert(find("after1").text.value == "+3 more")
find("after1"):OnClick()
assert(find(26).visible)
find("after1"):OnClick()
assert(find("after1").text.value == "+3 more")
top = 900
open(3)
assert(panel.body.width == panel.width - 24)
open(11)
assert(not panel.visible)
QuestFrame:Show()
loader:OnEvent("QUEST_DETAIL")
assert(panel:GetParent() == QuestFrame and panel.visible)
selected = nil
find(8):OnClick()
assert(not selected)
find(3):OnEnter()
expect("Objective 3")
loader:OnEvent("QUEST_LOG_UPDATE")
