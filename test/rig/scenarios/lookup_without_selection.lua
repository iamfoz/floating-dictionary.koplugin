-- A typed or nested lookup has no selection in the book: no small menu, which could only highlight or annotate one.
return function(t)
    local dictionary = t:ui().dictionary
    dictionary:onLookupWord("river", true) -- as Search > Dictionary lookup does
    t:wait(0.8)
    t:eq(t:card_word(), "river", "a typed word is looked up")
    t:check(not t:small_menu(), "without the small menu")
    t:tap(536, 200)
    t:wait(0.4)
    t:eq(t:n_windows(), 1, "a tap outside closes it")

    -- The card turned off: the small menu belongs to the selection, not to lookups inside KOReader's own window.
    t:set("floatingdictionary_enabled", false)
    t:hold(t:word_box("river"))
    t:wait(0.8)
    t:eq(t:n_windows(), 3, "book, KOReader's window and small menu")
    local menu = t:small_menu()
    dictionary:onHtmlDictionaryLinkTapped("Rig English", { uri = "bword://stream", x0 = 10, y0 = 10, x1 = 60, y1 = 30 })
    t:wait(0.8)
    t:eq(t:small_menu(), menu, "no second small menu for a link followed in KOReader's window")
end
