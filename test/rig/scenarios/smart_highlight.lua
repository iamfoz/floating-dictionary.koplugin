--@book rig.pdf
--@settings { ["floatingdictionary_smart_highlight_enabled"] = true }
-- Smart Highlight: dragging the finger over two or more words highlights them at once, also where a mark without any space
-- stands between them, as in Chinese and Japanese. A long-press on one place still looks that up, also in a book that has
-- two words with a dash between them for one.
return function(t)
    local ui = t:ui()
    local function highlights()
        return #ui.annotation.annotations
    end
    t:hold_drag(t:word_box("old"), t:word_box("small"))
    t:eq(highlights(), 1, "the words are highlighted")
    t:check(ui.annotation.annotations[1].text:find("^old mill, and"), "all of them: " .. tostring(ui.annotation.annotations[1].text))
    t:check(t:n_windows() == 1 and not ui.highlight.selected_text, "without any window")

    -- the same places of the book with other words in them
    local document = ui.document
    local function read_as(text, name, key, fn)
        local original = document[name]
        document[name] = function(...)
            local hit = original(...)
            if hit then
                hit[key] = text
            end
            return hit
        end
        fn()
        document[name] = original
    end
    local light, table_box, dog = t:word_box("light"), t:word_box("table"), t:word_box("dog")
    for _, phrase in ipairs({ { "日本、中国", 1 }, { "「はい」と言った", 1 }, { "mill—pond", 1 }, { "« mill »", 0 } }) do
        local text, count = phrase[1], phrase[2]
        local before = highlights()
        read_as(text, "getTextFromPositions", "text", function()
            t:hold_drag(light, table_box)
        end)
        t:eq(highlights() - before, count, text .. " is " .. (count == 1 and "highlighted" or "one word, and not highlighted"))
        t:eq(t:n_windows() > 1, count == 0, text .. ": KOReader is asked what to do with one word only")
        t:close_windows()
        ui.highlight:clear()
    end

    local before = highlights()
    read_as("mill—pond", "getWordFromPosition", "word", function()
        t:hold(dog)
        t:wait(0.4)
    end)
    t:check(t:card() and t:card_word():find("pond"), "a long-press on two words with a dash looks them up")
    t:eq(highlights(), before, "and highlights nothing")
    t:close_card()
    t:wait(0.6)

    -- resting on the last word before lifting the finger asks for KOReader's own menu
    t:set("highlight_long_hold_threshold_s", 1)
    t:hold_drag(t:word_box("joined"), t:word_box("bridge"), 1.5)
    t:check(t:find_text("^Add note$") and highlights() == before, "a long rest at the end opens KOReader's menu")
    t:close_windows()
    ui.highlight:clear()

    t:set("floatingdictionary_smart_highlight_enabled", false)
    t:hold_drag(t:word_box("joined"), t:word_box("bridge"))
    t:check(t:find_text("^Add note$") and highlights() == before, "so does every phrase when Smart Highlight is off")
end
