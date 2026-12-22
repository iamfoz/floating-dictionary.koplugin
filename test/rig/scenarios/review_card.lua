--@variants classic kobo kindle
--@settings { ["floatingdictionary_wordreview_on_resume"] = true }
-- A saved word comes back as a question, in the sentence that it was found in. The card that answers it can do what the
-- card of a look-up can.
return function(t)
    t:set("floatingdictionary_popup_style", t.variant)
    local plugin, words = t:plugin(), t:load("words")(t)
    local function wake_up()
        t:broadcast("Suspend")
        t:broadcast("Resume")
        t:wait(1.2)
    end

    words.save("rivers")
    t:close_windows()
    wake_up()
    t:shot("question")
    t:eq(t:card_word(), "river", "the saved word")
    t:eq(t:card_text(), "It was naive, perhaps; but the apples were ripe (and the rivers were high).", "its sentence")
    t:check(t:card_shows("<b>rivers</b>"), "with the word in bold")
    t:eq(t:card_counter(), nil, "no number yet")
    t:tap_action("show_meaning")
    t:wait(0.3)
    t:shot("answer")
    t:eq(t:card_dictionary() .. " " .. t:card_counter(), "Rig English 1/3", "the meaning, of the first dictionary")
    t:tap_action("nav_next")
    t:wait(0.3)
    t:eq(t:card_dictionary(), "Rig Español", "and of the next one")

    t:tap_action("mastered")
    t:check(t:find_text("^Mastered ✓$"), "the button says that the word is learnt")
    t:eq(t:saved_words().river.mastered, true, "and so does the file")
    t:shot("mastered")
    t:tap_action("nav_prev")
    t:wait(0.3)
    t:check(t:find_text("^Mastered ✓$"), "also on the card for another entry")
    t:tap_action("mastered")
    t:check(t:find_text("^Mark as Mastered$"), "a second tap takes it back")
    t:eq(t:saved_words().river.mastered, nil, "in the file, too")

    -- on with a word from the definition
    t:hold(t:card_word_box("stream"))
    t:wait(0.6)
    t:eq(plugin.review_card, nil, "a long-press on a word closes the review card")
    t:check(t:card_word() == "stream" and t:small_menu(), "and looks it up")
    t:tap(536, 60)
    t:eq(t:n_windows(), 1, "a tap beside the card closes it")
    wake_up()
    t:key("RPgFwd")
    t:wait(0.3)
    t:eq(t:card_dictionary(), "Rig English", "a page button shows the meaning as well")
    t:tap(t:link_box())
    t:wait(0.6)
    t:check(plugin.review_card == nil and t:card_word() == "stream", "a tap on a link looks it up")
    t:close_windows()

    -- KOReader may answer a look-up with a window of its own, if the reader has presets for dictionaries.
    local dictionary = t:ui().dictionary
    local stardictLookup = dictionary.stardictLookup
    dictionary.stardictLookup = function() end
    wake_up()
    t:tap_action("show_meaning")
    t:hold(t:card_word_box("copious"))
    t:wait(0.4)
    dictionary.stardictLookup = stardictLookup
    t:eq(t:n_windows(), 1, "a look-up that ends there")
    t:hold(t:word_box("river"))
    t:wait(0.6)
    t:check(t:small_menu(), "does not take the small menu from the next word in the book")
    t:close_windows()

    local function review(word)
        t:event("LookupWord", word)
        t:wait_for(function() return t:card() end)
        if not t:saved_words()[word] then
            t:tap_action("vocabulary")
        end
        t:close_windows()
        for _, row in ipairs(t:module("WordStore").rows(t:ui(), true)) do
            t:module("WordStore").setMastered(row, row.word ~= word)
        end
        wake_up()
        t:eq(t:card_word(), word, "the word to review")
    end

    -- a word that was saved without a sentence
    review("dog")
    t:shot("no_sentence")
    t:eq(t:card_text(), "Do you remember what it means?", "a word without a sentence has a question instead")
    t:close_windows()

    -- a word that only one dictionary has
    local box = nil
    local function swipe(to_the_left)
        box = t:card().htmlwidget.dimen
        local left, right = box.x + 100, box.x + box.w - 100
        t:swipe(to_the_left and right or left, box.y + 10, to_the_left and left or right, box.y + 10)
        t:wait(0.3)
    end
    for i, show_it in ipairs({
        function() swipe(true) end,
        function() t:key("RPgFwd") end,
        function() t:tap_action("show_meaning") end,
    }) do
        review("light")
        swipe(false)
        t:key("RPgBack")
        t:wait(0.3)
        t:eq(t:card_text(), "Do you remember what it means?", "nothing comes before the question")
        show_it()
        t:wait(0.3)
        t:check(t:card_text():find("natural agent") and not t:card_counter(), "its meaning comes after it (" .. i .. ")")
        t:check(not t:action_button("nav_next") and t:action_button("mastered"), "without arrows")
        swipe(true)
        swipe(false)
        t:key("RPgFwd")
        t:key("RPgBack")
        t:wait(0.3)
        t:check(plugin.review_card and t:card_text():find("natural agent") and t:n_windows() == 2, "and it is the only one")
        t:close_windows()
    end

    -- the arrows that the reader has taken off the card
    t:set("floatingdictionary_visible_actions", { nav_prev = false, nav_next = false })
    review("river")
    t:tap_action("show_meaning")
    t:wait(0.3)
    t:check(t:action_button("mastered") and not t:action_button("nav_prev") and not t:action_button("nav_next"), "are not on this one either")
    swipe(true)
    t:eq(t:card_counter(), "2/3", "a swipe leads to the next entry")
    t:close_windows()
    t:set("floatingdictionary_visible_actions", nil)

    -- a word of the day, which nobody has saved: nothing to tick off
    plugin:showReviewCard({ word = "light" }, { { word = "light", dict = "Rig English", definition = "Not dark." } }, 1)
    t:wait(0.3)
    t:shot("no_buttons")
    t:eq(next(t:card().buttons), nil, "a card without buttons")
    swipe(true)
    t:eq(t:card_text(), "Not dark.", "stays when there is nothing else")
    t:tap(536, 60)
    t:eq(t:n_windows() .. tostring(plugin.review_card), "1nil", "until it is tapped away")
end
