QUEST CHAIN LITE 2.0.2
World of Warcraft: Forever 1.60.1, interface 16001

Install

1. Extract the QuestChainLite folder into World of Warcraft\_forever_\Interface\AddOns.
   Replace the existing QuestChainLite files if you are updating.
   The resulting path should end in AddOns\QuestChainLite\QuestChainLite.toc.
2. If you updated while logged in, type /reload in chat to load the update.
3. Check that Quest Chain Lite is enabled in the AddOns list.
   Keep QuestieDB enabled if you have it. It comes with the current Forever Questie release.

Use

Hover a quest in the quest log or a Questie world map pin for a single line of
chain progress and, when known, a dungeon destination. On pins with multiple
quests, the line names the quest it describes. Open the quest for the full list.

Open a quest in the map's quest log or at a quest giver to see its connections
on a parchment panel. The panel follows the offer, progress and reward pages.
It moves to the left when the right side is too narrow and stays hidden at
a quest giver if neither side has room. Instant Quest Text disables the fade.

Reading the panel

- Numbers show your position within a sequence. Blizzard's ordered quest lines
  take precedence. With QuestieDB, numbering stops at ambiguous connections.
  For example, Tiger Mastery has four steps between Welcome to the Jungle and
  Big Game Hunter. The latter also requires Panther Mastery and Raptor Mastery.
- The highlighted row is the quest you opened. A checkmark means turned in.
  Other active quests show an exclamation mark. A question mark means ready
  to turn in. Click another active quest in the map panel to view it outside
  combat. At a quest giver, rows are preview-only.
- Separate groups show direct prerequisites, optional introductions, side
  quests and follow-ups. "Requires one" means alternatives. "Requires all"
  means every listed quest is needed. Click "+N more" to expand larger groups.
- A dungeon icon indicates a dungeon quest on the current route or a connected
  branch. Hover the selected quest or its log entry for the destination when
  known. A branch may have additional requirements.
- Hover rows for level, starter and area, objectives, requirements and item
  rewards. Active quests use live progress when available. Future quests
  depend on the data the client and QuestieDB can supply. Reward choices
  appear separately, with quantity and quality color when available.

Changes in 2.0.2

- Restores compact progress such as 3/5 in the panel and hover tooltips.
- Enlarges dungeon icons and aligns them with the quest status column.
  A dungeon marker moves over only when a second icon is visible.

Changes in 2.0.1

- Shortens map and quest log tooltips. Follow-up names stay in the panel.
- Hides optional introductions once turned in or their destination is underway.
  The log keeps the dungeon name when the introduction was the only link.
- Insets the parchment, softens the selected row and aligns quest titles.
  Short lists use the space normally reserved for the scrollbar.
- Filters Blizzard's ordered steps using QuestieDB race and class restrictions
  when available, then recalculates the step count.

Changes in 2.0.0

- Keeps clear sequences numbered inside branching quest lines and groups
  nearby connections instead of listing every earlier and later quest.
- Adds shared quest titles, prerequisite progress and expandable groups.
- Filters QuestieDB connections with incompatible race or class requirements
  when the provider supplies the appropriate character masks.
- Adds dungeon destinations, starter locations and quest levels to previews.
- Adds quest log navigation, active and ready markers and cached item lookup.
- Uses QuestieDB contract 6 when available. Older providers and Blizzard-only
  installations remain supported. Questie map pins require Questie.
- Includes English, German and French interface labels with English fallback.

Development

Run "lua tests/run.lua" with Lua 5.1 from the repository root. Tests use
synthetic records and simulated game frames and are excluded from the package.
For a live check, open Tiger Mastery, Big Game Hunter and The Defias Brotherhood.
Verify the numbered steps, shared requirements and dungeon destination, then
check a quest giver and a Questie world map pin. The Questie hook depends on
its tooltip renderer. Offline tests do not verify real in-game layout.

Blizzard UI source mirror
https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_UIPanels_Game/Mainline/QuestMapFrame.lua
https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_UIPanels_Game/Mainline/QuestFrame.lua

QuestieDB API
https://github.com/Questie/QuestieDB/blob/master/docs/api.md
