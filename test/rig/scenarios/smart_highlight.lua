--@book rig.pdf
--@settings { ["floatingdictionary_smart_highlight_enabled"] = true }
-- Smart Highlight: dragging the finger over two or more words highlights them at once. A long-press on one place still
-- looks that up, also in a book that has two words with a dash between them for one.
return function(t)
    local ui = t:ui()
    local function highlights()
        return #ui.annotation.annotations
    end
    t:hold_drag(t:word_box("old"), t:word_box("small"))
    t:eq(highlights(), 1, "the words are highlighted")
    t:check(ui.annotation.annotations[1].text:find("^old mill, and"), "all of them: " .. tostring(ui.annotation.annotations[1].text))
    t:check(t:n_windows() == 1 and not ui.highlight.selected_text, "without any window")

    local dog = t:word_box("dog")
    local document, get_word = ui.document, ui.document.getWordFromPosition
    function document:getWordFromPosition(...)
        local hit = get_word(self, ...)
        if hit then
            hit.word = "mill—pond"
        end
        return hit
    end
    t:hold(dog)
    t:wait(0.4)
    document.getWordFromPosition = get_word
    t:check(t:card() and t:card_word():find("pond"), "a long-press on two words with a dash looks them up")
    t:eq(highlights(), 1, "and highlights nothing")
    t:close_card()
    t:wait(0.6)

    -- resting on the last word before lifting the finger asks for KOReader's own menu
    t:set("highlight_long_hold_threshold_s", 1)
    t:hold_drag(t:word_box("joined"), t:word_box("bridge"), 1.5)
    t:check(t:find_text("^Add note$") and highlights() == 1, "a long rest at the end opens KOReader's menu")
    t:close_windows()
    ui.highlight:clear()

    t:set("floatingdictionary_smart_highlight_enabled", false)
    t:hold_drag(t:word_box("joined"), t:word_box("bridge"))
    t:check(t:find_text("^Add note$") and highlights() == 1, "so does every phrase when Smart Highlight is off")
end
