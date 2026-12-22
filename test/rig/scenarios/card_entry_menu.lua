--@variants classic kobo kindle
--@settings { ["floatingdictionary_small_menu_enabled"] = false }
-- A tap on the heading lists the entries, lets the reader correct the word, and opens KOReader's own window.
return function(t)
    local UIManager = require("ui/uimanager")
    local DictQuickLookup = require("ui/widget/dictquicklookup")
    local dictionary = t:ui().dictionary
    t:set("floatingdictionary_popup_style", t.variant)
    local river = t:word_box("river")

    local function open_card()
        t:hold(river)
        t:wait(0.6)
        return t:card()
    end
    local function open_menu()
        t:tap(t:card().heading.dimen)
        t:wait(0.2)
        local rows = {}
        for _, entry in ipairs(t:texts(true)) do
            rows[#rows + 1] = t:plain(entry.text)
        end
        return table.concat(rows, "|")
    end

    -- the entries
    open_card()
    local rows = open_menu()
    t:shot("menu")
    t:check(rows:find("1. Rig English  ✓|2. Rig Español|3. Rig Plain", 1, true), "all entries, and which one is shown: " .. rows)
    t:tap_text("^2%. ")
    t:eq(t:card_dictionary(), "Rig Español", "a tap shows another one")
    t:eq(t:card_counter(), "2/3", "with its number")
    t:eq(t:n_windows(), 2, "and closes the menu")
    rows = open_menu()
    t:check(rows:find("2. Rig Español  ✓", 1, true), "which is marked the next time")
    t:tap(20, 20)
    t:check(t:card() and t:n_windows() == 2, "a tap beside the menu closes the menu only")

    -- the word, corrected
    open_menu()
    t:tap_text("^Change the word")
    t:wait(0.5)
    local dialog = dictionary.dictionary_lookup_dialog
    t:eq(dialog:getInputText(), "river", "KOReader's box for look-ups has the word in it")
    t:shot("change")
    t:tap_text("^Cancel$")
    t:check(t:card() and t:n_windows() == 2, "Cancel leaves the card open")
    t:tap(t:card().container.dimen.x + 30, t:card().container.dimen.y - 40)
    t:wait(0.3)
    t:check(not t:card(), "and it can be closed")
    open_card()
    t:check(not t:card().trail, "the next word begins anew")
    open_menu()
    t:tap_text("^Change the word")
    t:wait(0.5)
    dictionary.dictionary_lookup_dialog:setInputText("stream")
    t:tap_text("^Search dictionary$")
    t:wait(0.8)
    t:eq(t:card_word(), "stream", "the corrected word is looked up")
    t:eq(t:card_trail(), "river → stream", "as a step of the same look-up")
    t:check(t:is_marked(river), "the word in the book is still marked")
    t:plugin():goBackTo(1)
    t:wait(0.3)
    t:eq(t:card_word(), "river", "one can go back")

    -- KOReader's window
    t:plugin():showEntry(3)
    t:wait(0.3)
    open_menu()
    t:tap_text("^Open in KOReader's window$")
    t:wait(0.6)
    t:shot("window")
    local window = t:top()
    t:check(window == dictionary.dict_window and #DictQuickLookup.window_list == 1, "KOReader's own window opens")
    t:check(not t:card() and t:n_windows() == 2, "in place of the card")
    t:check(window.dictionary:find("^Rig Plain"), "with the same entry")
    t:check(t:is_marked(river), "the word is still marked")
    dictionary:onLookupWord("stream", true)
    t:wait(0.6)
    t:check(not t:card() and #DictQuickLookup.window_list == 2, "what is looked up there stays there")
    t:top():onClose()
    t:wait(0.3)
    window:onClose()
    t:wait(1)
    t:check(not t:is_marked(river), "closing it takes the mark away")
    open_card()
    t:eq(t:card_word(), "river", "and the next look-up shows the card again")

    -- after a word that was followed in the definition, too
    t:tap(t:link_box())
    t:wait(0.6)
    t:eq(t:card_word(), "stream", "a word from the definition")
    open_menu()
    t:tap_text("^Open in KOReader's window$")
    t:wait(0.6)
    t:eq(t:top().word, "stream", "is shown by KOReader")
    t:top():onClose()
    t:wait(1)
    t:check(not t:is_marked(river), "and no mark is left in the book")

    -- a corrected word has nothing to do with the book, but the first one still has its mark there
    open_card()
    open_menu()
    t:tap_text("^Change the word")
    t:wait(0.5)
    dictionary.dictionary_lookup_dialog:setInputText("stream")
    t:tap_text("^Search dictionary$")
    t:wait(0.8)
    t:eq(t:card_word(), "stream", "a corrected word")
    t:close_card()
    t:wait(1)
    t:check(not t:is_marked(river) and t:n_windows() == 1, "leaves no mark in the book either")

    -- a word with one entry
    dictionary:onLookupWord("nosuchwordatall", true)
    t:wait_for(function() return t:card() end)
    t:wait(0.3)
    if t:card() and t:card_text():find("No results", 1, true) then
        t:shot("nothing")
        t:check(t:action_button("change_word"), "without an entry, the card offers to change the word")
        t:check(not open_menu():find("1%. "), "and its menu lists nothing")
        t:tap(20, 20)
        t:tap_action("change_word")
        t:wait(0.4)
        t:eq(dictionary.dictionary_lookup_dialog:getInputText(), "nosuchwordatall", "with the word to begin with")
        t:tap_text("^Cancel$")
    end
    t:check(t:card(), "the card is there")
    t:close_card()

    -- the device goes to sleep with the menu open
    open_card()
    open_menu()
    t:broadcast("Suspend")
    t:wait(0.3)
    t:eq(t:n_windows(), 1, "the menu is closed together with the card")
    t:broadcast("Resume")
    t:wait(0.3)

    -- keys
    open_card()
    t:key("Menu")
    t:check(t:find_text("^1%. Rig English", 1, true), "a key opens the menu as well")
    UIManager:close(t:top())
    t:close_card()
end
