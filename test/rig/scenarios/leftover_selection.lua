--@variants epub pdf article
--@book rig.pdf
--@settings { ["floatingdictionary_save_destination"] = "word_review" }
-- KOReader sometimes leaves a selection behind: the text of a highlight after "Copy" in its menu, or the place of a
-- long-press that did not hit a word. A word that is typed in later has nothing to do with it, nor has one in a Wikipedia
-- article to do with the word in the book that the article is about.
return function(t)
    local ui = t:ui()
    local from, to, phrase = "old", "mill", "old mill,"
    if t.variant ~= "pdf" then
        ui:switchDocument(os.getenv("KO_HOME") .. "/books/rig.epub")
        t:wait(1)
        ui = t:ui()
        from, to, phrase = "apple", "tree", "apple tree"
    end

    if t.variant == "article" then
        require("ui/network/manager").runWhenOnline = function(_, callback) callback() end
        ui.wikipedia.onLookupWikipedia = function(self, word, _, boxes, _, _, when_closed)
            self:showDict(word, { { dict = "Wikipedia EN", word = word, definition = ("river "):rep(300), lang = "en" } }, boxes, nil, when_closed)
            return true
        end
        t:hold(t:word_box("light"))
        t:wait(0.5)
        t:tap_action("wikipedia")
        t:wait(0.6)
        local area = t:top().dict_frame.dimen
        t:hold(area.x + area.w * 0.35, area.y + area.h * 0.5, 3.6) -- three seconds ask the dictionaries
        t:wait(0.6)
        t:eq(t:card_word(), "river", "the card is about a word in the article")
        t:tap_action("vocabulary")
        t:wait(0.4)
        local entry = t:saved_words().river
        t:check(entry and not entry.context, "it is saved without the sentence of the other word: " .. tostring(entry and entry.context))
        return
    end

    local function check_typed_word(word, after)
        local function look_up()
            t:event("LookupWord", word)
            t:wait(0.6)
        end
        look_up()
        t:tap_action("highlight")
        t:wait(0.4)
        t:eq(#ui.annotation.annotations, 1, after .. ": the old text is not highlighted once more")
        if not t:card() then
            look_up()
        end
        t:tap_action("vocabulary")
        t:wait(0.4)
        local entry = t:saved_words()[word]
        t:check(entry and not entry.context, after .. ": the word is saved without a sentence")
        t:close_windows()
        t:check(not ui.highlight.selected_text and not ui.highlight.hold_pos, after .. ": nothing is left selected")
    end

    local last = t:word_box(to)
    t:hold_drag(t:word_box(from), { x = last.x + last.w - 3, y = last.y + last.h / 2 })
    t:wait(0.4)
    t:tap_text("^Highlight$")
    t:wait(0.4)
    local function open_menu()
        t:tap(t:word_box(from))
        t:wait(0.4)
        t:tap_text("^…$")
        t:wait(0.4)
    end
    open_menu()
    t:tap_text("^Copy$")
    t:wait_for(function() return t:n_windows() == 1 end)
    t:eq(ui.highlight.selected_text and ui.highlight.selected_text.text, phrase, "KOReader leaves the text selected")
    check_typed_word("river", "after Copy")

    ui.highlight.hold_pos = ui.view:screenToPageTransform(last) -- as after a long-press beside the text
    check_typed_word("stream", "after a long-press")

    -- The text of the highlight itself can be looked up and saved with its sentence. Older versions of KOReader do not say that
    -- it was selected.
    local onLookupWord = ui.dictionary.onLookupWord
    for _, version in ipairs({ "now", "v2024.11" }) do
        ui.dictionary.onLookupWord = version == "now" and onLookupWord or function(self, word, is_sane, boxes)
            return onLookupWord(self, word, is_sane, boxes)
        end
        open_menu()
        t:tap_text("^Dictionary$")
        t:wait(0.8)
        t:tap_action("vocabulary")
        t:wait(0.4)
        local entry = t:saved_words()[phrase:gsub(",", "")]
        t:check(entry and entry.context and entry.context:find(phrase, 1, true), version .. ": the text of a highlight has its sentence")
        t:module("WordStore").removeAll()
        t:close_windows()
        ui.highlight.selected_text = nil
    end
end
