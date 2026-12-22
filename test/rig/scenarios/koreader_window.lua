--@variants search wikipedia larger keys card
--@settings { ["floatingdictionary_enabled"] = os.getenv("FD_VARIANT") == "card" }
--@settings { ["floatingdictionary_smallmenu_buttons"] = { "highlight", "search_book", "wikipedia" } }
-- The card is switched off, and KOReader's own dictionary window is open beside our small menu. The buttons of the menu,
-- KOReader's gestures and the keys do what the reader expects of them.
return function(t)
    local ui = t:ui()
    local windows = require("ui/widget/dictquicklookup").window_list
    local dog = t:word_box("dog")
    local function press(label)
        t:tap(t:walk(t:small_menu(), function(w) return w.callback and w.text == label end).dimen)
        t:wait(0.6)
    end

    t:hold(dog)
    t:wait(0.8)
    if t.variant == "search" or t.variant == "card" then
        press("Search")
        t:check(t:top().getInputText and t:top():getInputText() == "dog", "KOReader asks what to search for")
        t:check(#windows == 0 and not t:card() and t:n_windows() == 2, "the dictionary makes room for the places that are found")
        t:tap_text("^▷$")
        t:wait(1)
        t:shot("found")
        t:check(t:is_marked(dog) and t:top() == ui.search.search_dialog and t:n_windows() == 2, "where the reader can see them")
        t:key("Back")
        t:wait(0.5)
        t:check(t:n_windows() == 1 and not ui.highlight.selected_text and not ui.highlight.hold_pos, "nothing is left open or selected")

    elseif t.variant == "wikipedia" then
        require("ui/network/manager").runWhenOnline = function(_, callback) callback() end
        ui.wikipedia.onLookupWikipedia = function(self, word, _, boxes, _, _, when_closed)
            self:showDict(word, { { dict = "Wikipedia EN", word = word, definition = "An article.", lang = "en" } }, boxes, nil, when_closed)
            return true
        end
        local window = windows[1]
        press("Wiki")
        t:check(t:top().is_wiki, "the article is open")
        t:top():onClose()
        t:wait(1)
        t:check(t:top() == window, "KOReader's window is there again after it")
        t:tap_text("^Highlight$")
        window:onClose()
        t:wait(1)
        t:eq(#ui.annotation.annotations, 1, "and its button still highlights the word")

    elseif t.variant == "larger" then
        t:key("Back")
        t:check(not t:small_menu() and t:top() == windows[1], "Back closes the menu, not the window")
        local height = windows[1].height
        t:event("SetTemporaryLargeWindowMode") -- two fingers that spread
        t:wait(0.6)
        t:shot("larger")
        t:check(#windows == 1 and windows[1].height > height, "the window gets larger")
        t:check(not t:small_menu(), "and the menu does not come back")

    else
        local window = windows[1]
        t:check(t:small_menu() and window.dict_index == 1, "the small menu stands beside the first entry")
        t:key("RPgFwd")
        t:eq(window.dict_index, 2, "page forward turns to the next one")
        t:key("RPgBack")
        t:eq(window.dict_index, 1, "page back to the previous one")
        t:check(t:small_menu(), "and the menu stays")
        t:key("Back")
        t:check(not t:small_menu() and t:top() == window, "Back closes the menu first")
        t:key("Back")
        t:eq(t:n_windows(), 1, "and then the window")
        t:hold(dog)
        t:wait(0.8)
        t:key("Back", "Shift")
        t:eq(t:n_windows(), 1, "together with Shift, it closes both at once")
    end
end
