--@variants highlight copy translate note style style_beside_card note_beside_card search
--@settings { ["highlight_prompt"] = os.getenv("FD_VARIANT") == "style" and "style" or nil }
-- The device falls asleep while KOReader's menu for several words is open, its question for the style of a highlight, or its
-- bar of arrows for a search. After waking, they still work: the words are still selected, and the places that were found
-- are still marked.
return function(t)
    local ui = t:ui()
    local function sleep()
        t:broadcast("Suspend")
        t:wait(0.5)
        t:broadcast("Resume")
        t:wait(1.5)
        t:repaint()
        t:shot("awake")
    end

    if t.variant == "search" then
        local river = t:word_box("river")
        ui.search:searchText("river") -- as the form for a search does
        t:wait(1)
        t:check(t:is_marked(river), "the place is marked")
        sleep()
        t:check(t:top() == ui.search.search_dialog, "the bar is still open")
        t:check(t:is_marked(river), "the place is still marked")
        return
    end

    if t.variant:find("beside_card") then
        t:set("highlight_prompt", "style")
        t:hold(t:word_box("river"))
        t:wait(0.6)
        t:tap(t:find_text(t.variant == "style_beside_card" and "^Highlight$" or "^Note$").box) -- in the small menu
        t:wait(0.4)
        sleep()
        t:check(not t:card(), "the card is closed")
        t:tap_text("^Underline$")
        t:wait(0.5)
        t:eq(#ui.annotation.annotations, 1, "the word is highlighted in the style that is picked then")
        if t.variant == "note_beside_card" then
            t:check(t:top().getInputText, "and KOReader asks for the note")
        end
        return
    end

    t:hold_drag(t:word_box("apple"), t:word_box("tree"))
    t:wait(0.4)
    if t.variant == "style" then
        t:tap_text("^Highlight$") -- KOReader is set to ask for the style first
        t:wait(0.4)
        sleep()
        t:tap_text("^Underline$")
        t:wait(0.5)
        t:eq(#ui.annotation.annotations, 1, "the words are highlighted in the style that is picked then")
        return
    end

    sleep()
    t:check(t:find_text("^Add note$") and ui.highlight.selected_text, "the menu is still open, and its words are selected")
    if t.variant == "highlight" then
        t:tap_text("^Highlight$")
        t:wait(0.5)
        t:eq(#ui.annotation.annotations, 1, "Highlight does that")
    elseif t.variant == "note" then
        t:tap_text("^Add note$")
        t:wait(0.5)
        t:check(t:top().getInputText, "Add note asks for one")
    else
        t:check(t:tap_text(t.variant == "copy" and "^Copy$" or "^Translate$"), "the button is there") -- without an error
        t:wait(0.5)
    end
end
