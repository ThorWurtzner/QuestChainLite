local _, ns = ...
local en = {
    title = "Quest Chain", progress = "Step %d of %d", quest = "Quest #%d",
    previous = "Previous", oneFollow = "1 follow-up", requires = "Requires", any = "Requires one",
    all = "Requires all", active = "Requires active", intro = "Optional introduction",
    optional = "Optional", unlocks = "Unlocks", leads = "Leads to", also = "Also leads to",
    branch = "Dungeon branch", dungeon = "Dungeon", more = "+%d more", less = "Show fewer",
    rewards = "Rewards", choose = "Choose one", open = "Click to view in quest log",
    requirements = "Requirements %d/%d", follow = "%d follow-ups",
    related = "Related quests", ready = "Ready to turn in", log = "In quest log",
}
local translations = {
    deDE = {
        title = "Questreihe", progress = "Schritt %d von %d", quest = "Quest Nr. %d",
        previous = "Vorher", oneFollow = "1 Folgequest", requires = "Benötigt", any = "Benötigt eine",
        all = "Benötigt alle", active = "Muss aktiv sein", intro = "Optionaler Einstieg",
        optional = "Optional", unlocks = "Schaltet frei", leads = "Führt zu", also = "Führt auch zu",
        branch = "Dungeon-Abzweig", dungeon = "Dungeon", more = "+%d weitere", less = "Weniger anzeigen",
        rewards = "Belohnungen", choose = "Wählt eine Belohnung", open = "Klicken, um im Questlog anzuzeigen",
        requirements = "Voraussetzungen %d/%d", follow = "%d Folgequests",
        related = "Verwandte Quests", ready = "Bereit zur Abgabe", log = "Im Questlog",
    },
    frFR = {
        title = "Suite de quêtes", progress = "Étape %d sur %d", quest = "Quête n° %d",
        previous = "Avant", oneFollow = "1 suite", requires = "Requiert", any = "Au choix",
        all = "Toutes requises", active = "Doit être active", intro = "Introduction facultative",
        optional = "Facultatif", unlocks = "Débloque", leads = "Mène à", also = "Mène aussi à",
        branch = "Branche de donjon", dungeon = "Donjon", more = "+%d autres", less = "Afficher moins",
        rewards = "Récompenses", choose = "Au choix", open = "Cliquer pour voir dans le journal",
        requirements = "Prérequis %d/%d", follow = "%d suites",
        related = "Quêtes liées", ready = "À rendre", log = "Dans le journal",
    },
}
ns.L = setmetatable(translations[GetLocale()] or {}, { __index = en })
