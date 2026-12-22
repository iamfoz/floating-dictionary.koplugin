--@variants card small_menu article
--@settings { ["default_highlight_action"] = "dictionary", ["floatingdictionary_smallmenu_buttons"] = { "search_book" } }
-- "Search" looks for the text as it is printed in the book, not for what the dictionaries were asked for. And it shows the
-- places, even if the word was looked up in a window that lies over the book.
return function(t)
    if t.variant == "article" then
        local ui = t:ui()
        ui.wikipedia:showDict("Article", { { dict = "Wikipedia EN", word = "Article", definition = ("river "):rep(700), lang = "en" } })
        t:wait(0.6)
        local window = t:top()
        local area = window.dict_frame.dimen
        t:hold(area.x + area.w * 0.35, area.y + area.h * 0.5, 3.6) -- three seconds ask the dictionaries
        t:wait(0.6)
        t:eq(t:card_word(), "river", "the card is open over the article")
        t:tap_action("search_book")
        t:wait(1)
        t:shot("found")
        t:check(ui.search.search_dialog and not require("ui/uimanager"):isWidgetShown(window), "nothing hides the places in the book")
        return
    end

    local ui = t:load("words")(t).open_book({
        "Tom told the boys that he couldn’t care less about them.", "He saw the river—which was high—again. He couldn’t.",
        "The (deep) “river”, he said.",
    })
    ui.search.default_search_type = { flags = 0, regex = false } -- as before v2026.07.1: "couldn't" does not find "couldn’t"
    ui.search.current_search_type = ui.search.default_search_type
    for _, case in ipairs({
        { "couldn", "t", "couldn’t" },
        { "that", "less", "that he couldn’t care less" },
        { "saw", "was", "saw the river—which was" },
        { "deep", "river", "deep) “river", 2 },
    }) do
        local first, last = t:word_box(case[1]), t:word_box(case[2], case[4])
        t:hold_drag(first, { x = last.x + last.w - 3, y = last.y + last.h / 2 })
        t:wait(0.6)
        if t.variant == "card" then
            t:tap_action("search_book")
        else
            t:tap(t:small_menu().buttons[1].dimen)
        end
        t:wait(1)
        t:eq(ui.search.last_search_text, case[3], "the text as printed")
        t:check(ui.search.search_dialog and t:is_marked(first), "is found in the book")
        t:close_windows()
        t:wait(0.4)
    end
end
