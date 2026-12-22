--@variants classic kobo kindle
-- "Save" stores the dictionary's headword with the sentence as it is printed in the book. The card stays open, the button
-- says that the word is saved, and a second tap takes it back.
return function(t)
    t:set("floatingdictionary_popup_style", t.variant)
    local plugin, vocabulary = t:plugin(), {}
    local SAVE = t.variant == "kindle" and "Save for review" or "Save" -- there is more room in its tabs
    -- KOReader's Vocabulary Builder, as far as we can see it: what it is told, and the selection it reads its context from
    local vocab_builder = t:ui().vocabbuilder or t:ui().vocabulary_builder
    t:check(vocab_builder ~= nil and plugin:hasVocabBuilder(), "KOReader's Vocabulary Builder is recognised")
    vocab_builder.onWordLookedUp = function(_, word, _, is_manual)
        if is_manual then
            local selected = t:ui().highlight.selected_text
            vocabulary[#vocabulary + 1] = word .. "/" .. tostring(selected and selected.text)
        end
    end
    -- what the button says on the card and in the small menu
    local function labels()
        local menu, in_menu = t:small_menu(), nil
        for i, action in ipairs(menu and menu.actions or {}) do
            in_menu = action.id == "vocabulary" and menu.buttons[i].text or in_menu
        end
        return t:action_button("vocabulary").text .. " | " .. tostring(in_menu)
    end
    local function look_up(word)
        t:hold(t:word_box(word))
        t:wait_for(function() return t:card() end)
        t:wait(0.4)
    end
    local function menu_button()
        for i, action in ipairs(t:small_menu().actions) do
            if action.id == "vocabulary" then
                return t:small_menu().buttons[i].dimen
            end
        end
    end

    local rivers = t:word_box("rivers")
    look_up("rivers")
    t:eq(t:card_word(), "river", "the entry for another form of the word")
    t:eq(labels(), SAVE .. " | Save", "not saved yet")
    local before = t:card().container.dimen:copy()
    t:tap(menu_button())
    t:wait(0.3)
    t:shot("saved")
    t:eq(labels(), "Saved ✓ | Saved ✓", "both buttons say that it is saved")
    t:check(t:n_windows() == 3 and t:is_marked(rivers), "everything stays open, and no message covers it")
    t:check(t:card().container.dimen == before, "nor does the card move")
    local entry = t:saved_words().river or {}
    t:eq(entry.word, "river", "the headword is saved")
    t:eq(entry.context, "It was naive, perhaps; but the apples were ripe (and the rivers were high).", "with its sentence")
    t:eq(entry.context_word, "rivers", "and the word as printed")
    t:eq(table.concat(vocabulary, " "), "river/rivers", "Vocabulary Builder got it while it was selected")

    -- the state belongs to the word, not to the card
    t:tap_action("nav_next")
    t:wait(0.3)
    t:eq(labels(), "Saved ✓ | Saved ✓", "the entry of another dictionary is about the same word")
    t:tap_action("nav_prev")
    t:wait(0.3)
    t:hold(t:card_word_box("stream"))
    t:wait(0.6)
    t:eq(t:card_word() .. ": " .. labels(), "stream: " .. SAVE .. " | nil", "a word from the definition is another one")
    t:tap_action("vocabulary")
    t:eq(labels(), "Saved ✓ | nil", "it can be saved as well")
    t:eq((t:saved_words().stream or {}).context, nil, "without the sentence in the book, which is not about it")
    t:tap_text("^rivers$")
    t:wait(0.4)
    t:eq(t:card_word() .. ": " .. labels(), "river: Saved ✓ | Saved ✓", "back to the first one, and to its small menu")

    t:tap_action("vocabulary")
    t:wait(0.3)
    t:shot("taken_back")
    t:eq(labels(), SAVE .. " | Save", "a second tap takes it back")
    t:check(t:find_text("Vocabulary Builder keeps the word"), "as far as possible: that is told")
    t:check(t:saved_words().river == nil and t:saved_words().stream ~= nil, "only that word is gone")
    t:wait(2.5)
    t:tap(536, t:card().container.dimen.y > 200 and 60 or 1390)
    t:check(t:n_windows() == 1 and not t:is_marked(rivers), "a tap beside the card ends it")
    t:tap(1000, 700)
    t:check(not t:card() and t:n_windows() == 1, "the next page turn opens nothing")
    t:key("RPgBack")
    t:tap(40, 20) -- nothing there
    t:wait(0.3)

    -- saved before: taking it back means as it was before this tap
    t:set("floatingdictionary_save_destination", "word_review")
    look_up("river")
    t:tap_action("vocabulary")
    t:close_card()
    local first = t:saved_words().river
    look_up("rivers")
    t:eq(labels(), SAVE .. " | Save", "a new look-up can save the word again")
    t:tap_action("vocabulary")
    t:eq(t:saved_words().river.count, 2, "which counts")
    t:tap_action("vocabulary")
    local again = t:saved_words().river
    t:check(again.count == 1 and again.context == first.context and again.last_ts == first.last_ts, "what was saved before is kept")
    t:eq(#vocabulary, 2, "Vocabulary Builder is left alone if the reader wants that")
    t:check(t:find_text("^It stays on your list, as it was before%.$"), "and the reader is told so")
    t:close_card()
    t:set("floatingdictionary_save_destination", "both")

    -- "ripe" is in no dictionary: sdcv answers with words that look like it.
    look_up("ripe")
    t:check(t:card() and t:card_word() ~= "ripe", "a look-alike is shown for a word no dictionary has")
    t:tap(menu_button())
    t:wait(0.3)
    t:check(t:saved_words().ripe ~= nil, "but the word itself is saved")
    t:eq(vocabulary[#vocabulary], "ripe/ripe", "in both places")
    t:close_card()

    -- sdcv only knows the endings of English words: other forms are found as look-alikes, too.
    t:event("LookupWord", "streama")
    t:wait_for(function() return t:card() end)
    t:wait(0.4)
    t:tap_action("vocabulary")
    t:check((t:saved_words().stream or {}).count == 2, "a look-alike with another ending is saved as the entry shown")
end
