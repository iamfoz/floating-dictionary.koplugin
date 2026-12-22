--@variants footnote wikipedia footnote_card_off wikipedia_card_off
--@settings { ["floatingdictionary_enabled"] = not os.getenv("FD_VARIANT"):find("card_off") }
-- A footnote or a Wikipedia article lies over the book, and a word in it is looked up. A long-press on another word of it,
-- beside the card (or beside KOReader's own window), must not reach a word of the book below, which nobody can see.
return function(t)
    local ui = t:ui()
    local is_wikipedia = t.variant:find("wikipedia") ~= nil
    local looked_up = {}
    local onLookupWord = ui.dictionary.onLookupWord
    ui.dictionary.onLookupWord = function(self, word, ...)
        looked_up[#looked_up + 1] = word
        return onLookupWord(self, word, ...)
    end
    local text = ("bridge stream apple "):rep(400)
    if is_wikipedia then
        ui.wikipedia:showDict("Article", { { dict = "Wikipedia EN", word = "Article", definition = text, lang = "en" } })
    else
        require("ui/uimanager"):show(require("ui/widget/footnotewidget"):new{ -- as ReaderLink does
            html = "<p>" .. text .. "</p>", doc_font_name = "FreeSerif", doc_font_size = 24,
            doc_margins = { left = 20, right = 20, top = 20, bottom = 20 },
            dialog = ui.dialog, on_tap_close_callback = function() end,
        })
    end
    t:wait(0.6)
    local window = t:top()
    local area = is_wikipedia and window.dict_frame.dimen or window.container.dimen
    -- In a Wikipedia article, only a press of three seconds asks the dictionaries.
    t:hold(area.x + area.w * 0.35, area.y + area.h * 0.5, is_wikipedia and 3.6 or 0.8)
    t:wait(0.6)
    t:check(#looked_up == 1 and t:top() ~= window, "a word of the window is looked up: " .. tostring(looked_up[1]))

    local top = t:card() and t:card().container.dimen or ui.dictionary.dict_window.dict_frame.dimen
    local y = top.y - 35 > area.y + 20 and top.y - 35 or top.y + top.h + 40
    if y < area.y + area.h - 20 then -- there the window can still be seen
        t:hold(area.x + area.w * 0.35, y)
        t:wait(0.8)
        t:shot("second")
        t:check(not looked_up[2] or #looked_up[2] < 10, "one word at most is looked up: " .. tostring(looked_up[2]))
        t:check(not ui.highlight.selected_text and not ui.highlight.hold_pos, "nothing is selected in the book")
    end

    while t:top() ~= ui do
        t:key("Back")
    end
    local count, page = #looked_up, ui:getCurrentPage()
    t:tap(1000, 700)
    t:wait(1)
    t:check(#looked_up == count and ui:getCurrentPage() == page + 1, "with all windows closed, a tap turns the page as ever")
end
