-- "Search" marks the word in the book at once, without a form to fill in. Who has chosen KOReader's list of all places gets
-- that, and who has ticked something in KOReader's form gets the form, because it only counts there.
--@variants classic kindle pdf
--@book rig.pdf
--@settings { ["floatingdictionary_popup_style"] = os.getenv("FD_VARIANT") == "kindle" and "kindle" or "classic" }
--@settings { ["floatingdictionary_smallmenu_buttons"] = { "highlight", "search_book" } }
return function(t)
    local ui = t:ui()
    if t.variant ~= "pdf" then
        ui:switchDocument(os.getenv("KO_HOME") .. "/books/rig.epub")
        t:wait(1)
        ui = t:ui()
    end
    local word = t.variant == "pdf" and "stream" or "dog"

    local box = t:word_box(word) -- asking for it takes the marks away
    t:check(not t:is_marked(box), "the word is not marked yet")
    local function check_bar(from)
        t:wait(1)
        t:check(ui.search.search_dialog and t:top() == ui.search.search_dialog, from .. ": KOReader's bar of arrows, and no keyboard")
        t:eq(ui.search.last_search_text, word, from .. ": the word that is searched for")
        t:check(not t:card() and not t:small_menu(), from .. ": the look-up has ended")
        t:check(t:is_marked(box), from .. ": the word is marked in the book")
        t:shot(from:gsub(" ", "_"))
        t:key("Back")
        t:wait(0.4)
        t:eq(t:n_windows(), 1, from .. ": the bar can be closed")
        t:check(not ui.highlight.selected_text, from .. ": nothing is left selected")
    end
    t:hold(box)
    t:wait(0.6)
    t:tap_action("search_book")
    check_bar("the card")
    t:hold(box)
    t:wait(0.6)
    t:tap_text("^Search$", 1) -- of the small menu, which is drawn last
    check_bar("the small menu")

    t:set("fulltext_search_find_all", true)
    t:hold(box)
    t:wait(0.6)
    t:tap_action("search_book")
    t:wait_for(function() return t:find_text("results") or t:top().item_table end, 10)
    t:wait(0.5)
    t:shot("list")
    t:check(t:top().item_table and #t:top().item_table >= 1, "the list of all places")
    t:close_windows()
    t:set("fulltext_search_find_all", nil)

    -- Since v2026, KOReader keeps the kind of search in a table. The usual one can come in another table.
    local usual = ui.search.default_search_type
    if usual then
        ui.search.current_search_type = require("util").tableDeepCopy(usual)
        t:hold(box)
        t:wait(0.6)
        t:tap_action("search_book")
        check_bar("the usual kind of search")
        ui.search.current_search_type = ui.search.search_types[1]
        t:hold(box)
        t:wait(0.6)
        t:tap_action("search_book")
        t:wait(0.8)
        t:check(t:top() == ui.search.input_dialog or t:n_windows() == 3, "another kind of search starts in the form")
        t:close_windows()
        -- KOReader since the end of 2026 has this setting, and goes by it in any search.
        t:set("fulltext_search_type", { regex = false, case_insensitive = false })
        t:hold(box)
        t:wait(0.6)
        t:tap_action("search_book")
        check_bar("a kind of search that KOReader remembers")
        t:set("fulltext_search_type", nil)
        ui.search.current_search_type = usual
    end

    ui.search:onShowFulltextSearchInput(word)
    t:wait(0.5)
    t:tap_text("^" .. require("gettext")("Case sensitive") .. "$", 1)
    t:tap_text("^" .. select(2, require("ui/bidi").getArrowLabels()) .. "$", 1)
    t:wait(1)
    t:check(ui.search.search_dialog and ui.search.case_insensitive == false, "a search with an option of KOReader's form")
    t:key("Back")
    t:wait(0.4)
    t:hold(box)
    t:wait(0.6)
    t:tap_action("search_book")
    t:wait(0.8)
    local form = ui.search.input_dialog
    t:check(t:top() == form or t:n_windows() == 3, "the next one starts in the form")
    t:eq(form:getInputText(), word, "with the word in it")
    t:check(ui.search.check_button_case.checked, "and the option still ticked")
    t:check(not t:card() and not t:small_menu(), "the look-up has ended")
    t:shot("form")
    t:close_windows()
end
