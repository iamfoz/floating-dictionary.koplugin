-- Every saved word has its turn on the review card, also one that no dictionary has. A random word without an entry gives way
-- to another one.
return function(t)
    local plugin, WordReview, WordStore = t:plugin(), t:module("WordReview"), t:module("WordStore")
    t:set("floatingdictionary_wordreview_on_open", true)

    local asked, text = {}, nil
    local dictionary = t:ui().dictionary
    local startSdcv = dictionary.startSdcv
    dictionary.startSdcv = function(self, word, ...)
        asked[#asked + 1] = word
        return startSdcv(self, word, ...)
    end
    local function review()
        asked = {}
        WordReview:maybeShowReview(plugin, "open")
        t:wait(0.3)
        if plugin.review_card and plugin.review_card.buttons.show_meaning then
            t:tap_action("show_meaning")
            t:wait(0.2)
        end
        local word = plugin.review_card and plugin.review_card.word
        text = word and t:card_text()
        t:close_windows()
        return word, table.concat(asked, " ")
    end

    t:set("floatingdictionary_wordreview_source_mode", "saved")
    t:eq(review(), nil, "no word, no card")
    for i = 1, 5 do
        WordStore.add(t:ui(), "nosuchword", "A sentence.", "nosuchword")
    end
    local word, tried = review()
    t:eq(word, "nosuchword", "a saved word comes up even if no dictionary has it")
    t:eq(text, "No definition found for \"nosuchword\".", "and the card says so")
    t:eq(tried, "nosuchword", "after one attempt")
    WordStore.removeAll()
    WordStore.add(t:ui(), "streams", "Some streams.", "streams")
    review()
    t:check(text:find("small narrow river", 1, true), "a word in the plural has its entry")
    dictionary.doc_disabled_dicts = { ["Rig English"] = true }
    review()
    t:eq(text, "No definition found for \"streams\".", "a dictionary that is off for this book is not asked")
    dictionary.doc_disabled_dicts = nil

    -- The source of random words
    local draws = {}
    function WordReview:pickFallbackWord()
        local drawn = table.remove(draws, 1)
        return drawn and { word = drawn }
    end
    t:set("floatingdictionary_wordreview_source_mode", "both")
    draws = { "dog", "dog" }
    word, tried = review()
    t:eq(tried, "streams", "no random word as long as there are saved ones")
    WordStore.removeAll()
    t:eq(review(), "dog", "but one when there are none")
    t:set("floatingdictionary_wordreview_source_mode", "random")
    draws = { "empty", "ripe", "dog", "river" }
    word, tried = review()
    t:eq(word .. " after " .. tried, "dog after empty ripe dog", "one that is only spelt like an entry does not count")
    draws = { "ripe", "empty", "nosuchword", "river" }
    t:eq(review(), nil, "three words are enough")
    t:eq(#draws, 1, "so that opening a book does not take for ever")
end
