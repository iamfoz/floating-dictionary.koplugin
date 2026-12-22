-- "Save for review" stores the dictionary's headword with the sentence as it is printed in the book, and like Translate
-- it leaves no selection behind: KOReader would take the next tap on the page for the end of the long-press.
return function(t)
    local plugin, vocabulary = t:plugin(), {}
    -- KOReader's Vocabulary Builder, as far as we can see it: what it is told, and the selection it reads its context from
    local vocab_builder = t:ui().vocabbuilder
    t:check(vocab_builder ~= nil and plugin:hasVocabBuilder(), "KOReader's Vocabulary Builder is recognised")
    vocab_builder.onWordLookedUp = function(_, word, _, is_manual)
        if is_manual then
            local selected = t:ui().highlight.selected_text
            vocabulary[#vocabulary + 1] = word .. "/" .. tostring(selected and selected.text)
        end
    end
    require("ui/network/manager").runWhenOnline = function(_, callback) callback() end
    local translated
    require("ui/translator").showTranslation = function(_, text) translated = text end

    local function turn_page_and_back()
        t:tap(1000, 700)
        t:check(not t:card() and t:n_windows() == 1, "the next page turn opens nothing")
        t:key("RPgBack")
        t:tap(40, 20) -- nothing there
        t:wait(0.3)
    end

    local rivers = t:word_box("rivers")
    t:hold(rivers)
    t:wait(0.6)
    t:eq(t:card_word(), "river", "the entry for another form of the word")
    t:tap_action("vocabulary")
    t:wait(0.4)
    local entry = t:saved_words().river or {}
    t:eq(entry.word, "river", "the headword is saved")
    t:eq(entry.context, "It was naive, perhaps; but the apples were ripe (and the rivers were high).", "with its sentence")
    t:eq(entry.context_word, "rivers", "and the word as printed")
    t:eq(table.concat(vocabulary, " "), "river/rivers", "Vocabulary Builder got it while it was selected")
    t:check(t:find_text("Added \"river\" to Word Review and Vocabulary Builder", 1), "and the message says so")
    t:check(not t:is_marked(rivers), "the word is no longer marked")
    t:wait(2.5)
    turn_page_and_back()

    t:hold(t:word_box("light"))
    t:wait(0.6)
    t:tap_action("translate")
    t:eq(translated, "light", "the word is translated")
    t:check(t:ui().highlight.selected_text == nil and t:ui().highlight.hold_pos == nil, "and no longer selected")
    turn_page_and_back()

    -- "ripe" is in no dictionary: sdcv answers with words that look like it.
    t:hold(t:word_box("ripe"))
    t:wait_for(function() return t:card() end)
    t:wait(0.4)
    t:check(t:card() and t:card_word() ~= "ripe", "a look-alike is shown for a word no dictionary has")
    t:tap_text("^Save$")
    t:wait(0.4)
    t:check(t:saved_words().ripe ~= nil, "but the word itself is saved")
    t:eq(vocabulary[2], "ripe/ripe", "in both places")
    t:plugin():popCard()

    -- sdcv only knows the endings of English words: other forms are found as look-alikes, too.
    t:event("LookupWord", "streama")
    t:wait_for(function() return t:card() end)
    t:wait(0.4)
    t:tap_action("vocabulary")
    t:check(t:saved_words().stream ~= nil, "a look-alike with another ending is saved as the entry shown")
end
