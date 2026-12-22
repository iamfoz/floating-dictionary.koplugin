--@variants typed typed_card_off footnote footnote_card_off window_card_off changed nothing_to_do
--@settings { ["floatingdictionary_enabled"] = not os.getenv("FD_VARIANT"):find("card_off") }
--@settings { ["floatingdictionary_smallmenu_buttons"] = os.getenv("FD_VARIANT") == "nothing_to_do" and { "highlight", "sm_add_note" } or nil }
-- A word that is typed, or picked in a footnote or in KOReader's own window, is not selected in the book: there is nothing to
-- highlight or annotate. The small menu can still save it. With the card turned off, it is the only thing that can.
return function(t)
    local ui = t:ui()
    local dictionary = ui.dictionary
    local has_card = t:get("floatingdictionary_enabled")
    local function button(text)
        return t:walk(t:small_menu(), function(w) return w.callback and w.text == text end)
    end
    local function window()
        return has_card and t:card().container.dimen or t:walk(dictionary.dict_window, function(w) return w == dictionary.dict_window.dict_frame end).dimen
    end
    local function check_menu(word)
        if not t:check(t:small_menu(), "the small menu is there for " .. word) then
            return
        end
        t:shot(word)
        local menu = t:small_menu().card.dimen
        t:check(menu:notIntersectWith(window()), "beside the definition")
        t:check(button("Highlight").disabled and button("Note").disabled and not button("Save").disabled, "with nothing to highlight or annotate")
        t:tap(button("Highlight").dimen)
        t:wait(0.3)
        t:check(t:small_menu() and #ui.annotation.annotations == 0, "a tap on a grey button does nothing")
        t:tap(button("Save").dimen)
        t:wait(0.5)
        local saved = t:saved_words()[word]
        t:check(saved and not saved.context, "the word is saved, without a sentence")
    end

    if t.variant == "nothing_to_do" then
        dictionary:onLookupWord("river", true)
        t:wait(0.8)
        t:check(t:card() and not t:small_menu(), "no small menu if none of its buttons has anything to do")
        t:close_card()
        t:hold(t:word_box("river"))
        t:wait(0.8)
        t:check(t:card() and t:small_menu(), "but for a word of the book")

    elseif t.variant:find("typed") then
        dictionary:onLookupWord("river", true) -- as Search > Dictionary lookup does
        t:wait(0.8)
        t:check(not has_card or t:card_word() == "river", "a typed word is looked up")
        check_menu("river")
        t:tap(536, 60)
        t:wait(0.4)
        t:eq(t:n_windows(), 1, "a tap outside closes everything")

    elseif t.variant == "changed" then -- "Change the word…" in the card's menu: another step for the word in the book
        dictionary:onLookupWord("rivre", true)
        t:wait(1)
        t:check(t:small_menu(), "a typed word has the small menu")
        t:plugin():changeWord("rivre")
        t:wait(0.3)
        dictionary.dictionary_lookup_dialog:setInputText("river")
        t:tap_text("^" .. require("gettext")("Search dictionary") .. "$")
        t:wait(0.8)
        t:check(t:card_word() == "river" and not t:small_menu(), "the next step has none")
        t:plugin():goBackTo(1)
        t:wait(0.5)
        t:check(t:small_menu(), "back at the first word it is there again")
        t:check(button("Highlight").disabled and not button("Save").disabled, "as before")

    elseif t.variant:find("footnote") then
        require("ui/uimanager"):show(require("ui/widget/footnotewidget"):new{ -- as ReaderLink does
            html = "<p>" .. ("stream "):rep(400) .. "</p>", doc_font_name = "FreeSerif", doc_font_size = 24,
            doc_margins = { left = 20, right = 20, top = 20, bottom = 20 },
            dialog = ui.dialog, on_tap_close_callback = function() end,
        })
        t:wait(0.6)
        local area = t:top().container.dimen
        t:hold(area.x + area.w * 0.35, area.y + area.h * 0.5)
        t:wait(0.8)
        check_menu("stream")

    else -- a word in KOReader's own window
        t:hold(t:word_box("river"))
        t:wait(0.8)
        t:eq(t:n_windows(), 3, "book, KOReader's window and small menu")
        t:check(not button("Highlight").disabled, "which can highlight a word of the book")
        local first = dictionary.dict_window
        dictionary:onHtmlDictionaryLinkTapped("Rig English", { uri = "bword://stream", x0 = 10, y0 = 10, x1 = 60, y1 = 30 })
        t:wait(0.8)
        t:check(dictionary.dict_window ~= first and t:n_windows() == 4, "another window, and the small menu above both")
        check_menu("stream")
        t:tap(536, 60)
        t:wait(0.4)
        t:check(t:top() == first, "a tap beside them leads back to the first word")
        t:tap_text("^Highlight$")
        first:onClose()
        t:wait(1)
        t:eq(#ui.annotation.annotations, 1, "which KOReader can still highlight")
    end
end
