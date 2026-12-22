--@variants search wikipedia larger keys
--@settings { ["floatingdictionary_enabled"] = os.getenv("FD_VARIANT") == "larger" }
--@settings { ["floatingdictionary_smallmenu_buttons"] = { "highlight", "search_book", "wikipedia" } }
-- KOReader's own dictionary window is open, because the card is switched off or because the reader wanted to see the entry
-- there. Our small menu beside it, KOReader's gestures and the keys do what the reader expects of them.
return function(t)
    local ui = t:ui()
    local windows = require("ui/widget/dictquicklookup").window_list
    local function press(id)
        for i, action in ipairs(t:small_menu().actions) do
            if action.id == id then
                t:tap(t:small_menu().buttons[i].dimen)
                return t:wait(0.6)
            end
        end
        t:check(false, "the small menu has no button for " .. id)
    end

    local dog = t:word_box("dog")
    t:hold(dog)
    t:wait(0.8)
    if t.variant == "search" then
        press("search_book")
        t:wait(0.6)
        t:shot("found")
        t:check(t:top() == ui.search.search_dialog and #windows == 0 and t:is_marked(dog), "the window makes room for the places that were found")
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
        press("wikipedia")
        t:check(t:top().is_wiki, "the article is open")
        t:top():onClose()
        t:wait(1)
        t:check(t:top() == window, "KOReader's window is there again after it")
        t:tap_text("^Highlight$")
        window:onClose()
        t:wait(1)
        t:eq(#ui.annotation.annotations, 1, "and its button still highlights the word")

    elseif t.variant == "keys" then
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

    else
        t:tap(t:card().heading.dimen)
        t:wait(0.4)
        t:tap_text("^Open in KOReader's window$")
        t:wait(0.6)
        t:check(#windows == 1 and not t:card(), "KOReader's window is open")
        local height = windows[1].height
        t:event("SetTemporaryLargeWindowMode") -- two fingers that spread
        t:wait(0.6)
        t:shot("larger")
        t:check(#windows == 1 and windows[1].height > height and not t:card(), "it gets larger, and the card does not come back")
    end
end
