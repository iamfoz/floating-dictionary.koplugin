--@settings { ["floatingdictionary_save_destination"] = "word_review" }
--@settings { ["floatingdictionary_smallmenu_buttons"] = { "highlight", "vocabulary", "search_book" } }
-- What the buttons of the small menu do, with the card still open beside it.
return function(t)
    local ui = t:ui()
    local river = t:word_box("river")
    local function look_up(box)
        t:hold(box)
        t:wait_for(function() return t:small_menu() end)
        t:wait(0.3)
    end

    look_up(river)
    t:tap_text("^Highlight$")
    t:wait(0.6)
    t:eq(#ui.annotation.annotations, 1, "Highlight in the small menu does that")
    t:check(t:card(), "the card stays for the reader to read on")
    t:tap_action("vocabulary")
    t:wait(0.3)
    local entry = t:saved_words().river
    t:check(entry and entry.context and entry.context:find("^The river ran past"), "the word can still be saved with its sentence")
    t:close_windows()
    t:check(not ui.highlight.selected_text, "and nothing is left selected")
    ui.annotation.annotations[1] = nil

    -- one dictionary answers "rivers" with "river", another one has "rivers" itself
    t:write_dictionary("more", "bookname=Rig More", { { "rivers", "rivers: large streams" } })
    t:reload_dictionaries()
    t:set("floatingdictionary_dictionary_order", { "Rig English", "Rig More" })
    look_up(t:word_box("rivers"))
    t:card():onNextDictionary()
    t:wait(0.3)
    t:eq(t:card_word(), "rivers", "the card shows the entry of the other dictionary")
    t:tap_text("^Save$")
    t:wait(0.3)
    t:eq(t:saved_words().rivers and "rivers", "rivers", "Save in the small menu saves the word that the card shows")
    t:eq(t:saved_words().river.count, 1, "and not the one of the first entry")
    t:close_windows()

    look_up(river)
    t:tap_text("^Search$")
    t:wait(0.6)
    t:tap_text("^▷$")
    t:wait(0.8)
    t:shot("found")
    t:check(ui.search.search_dialog and not t:card() and t:is_marked(river), "Search shows the places in the book: the card is gone")
    t:key("Back")
    t:wait(0.5)
    t:eq(t:n_windows(), 1, "nothing is left open")
end
