--@settings { ["floatingdictionary_wordreview_on_resume"] = true }
-- A long-press on another word replaces whatever the plugin has open with the new lookup.
return function(t)
    local plugin = t:plugin()
    local river, apple = t:word_box("river"), t:word_box("apple")
    t:load("words")(t).save("light")
    t:broadcast("Suspend")
    t:broadcast("Resume")
    t:wait(1.2)
    t:check(plugin.review_card ~= nil, "the review card is open")
    t:hold(river)
    t:wait(0.6)
    t:eq(t:card_word(), "river", "over the review card: the word is looked up")
    t:eq(plugin.review_card, nil, "the review card is gone")
    t:eq(t:n_windows(), 3, "book, card and small menu")

    t:hold(apple)
    t:wait(0.6)
    t:eq(t:card_word(), "apple", "over a card: the new word is looked up")
    t:eq(t:n_windows(), 3, "the old card and menu are gone")
    t:eq(t:ui().highlight.selected_text.text, "apple", "the new word is the selection")

    t:hold(t:find_text("^Highlight$").box)
    t:check(t:card_word() == "apple" and t:small_menu() ~= nil, "a long-press on the small menu changes nothing")
    plugin:popCard()
    t:wait(0.3)

    -- The card turned off: KOReader's own window with the small menu over it.
    t:set("floatingdictionary_enabled", false)
    t:hold(river)
    t:wait(0.6)
    t:check(t:small_menu() ~= nil and t:n_windows() == 3, "KOReader's window and the small menu are open")
    local window = require("ui/widget/dictquicklookup").window_list[1]
    local shown = window.dict_index
    local box = window.dict_frame.dimen
    t:swipe(box.x + box.w * 0.8, box.y + box.h / 2, box.x + box.w * 0.2, box.y + box.h / 2)
    t:check(window.dict_index ~= shown, "a swipe turns to its next dictionary")
    t:check(t:small_menu() ~= nil, "and leaves the small menu open")
    t:tap(536, 60)
    t:wait(0.4)
    t:eq(t:n_windows(), 1, "a tap outside closes both")

    t:hold(river)
    t:wait(0.6)
    t:tap_text("^Close$")
    t:wait(0.4)
    t:eq(t:n_windows(), 1, "a tap on a button of that window works at once, and closes the small menu")
end
