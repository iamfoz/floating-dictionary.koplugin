-- The review card never comes up with nothing to say: a word without an entry gives way to another one.
return function(t)
    local plugin, WordReview, WordStore = t:plugin(), t:module("WordReview"), t:module("WordStore")
    plugin.review_popup_stack = {}
    t:set("floatingdictionary_wordreview_on_open", true)

    local asked = {}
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
        local card = plugin.review_popup_stack[#plugin.review_popup_stack]
        local word = card and (card.word or "?")
        t:close_windows()
        return word, table.concat(asked, " ")
    end

    t:set("floatingdictionary_wordreview_source_mode", "saved")
    t:eq(review(), nil, "no word, no card")
    for i = 1, 5 do
        WordStore.add(t:ui(), "nosuchword", "A sentence.", "nosuchword")
    end
    local word, tried = review()
    t:eq(word, nil, "nothing to show for a saved word that no dictionary has")
    t:eq(tried, "nosuchword", "which is looked up once, not again and again")
    WordStore.add(t:ui(), "streams", "Some streams.", "streams")
    for _ = 1, 4 do
        t:eq(review(), "stream", "a word that has an entry is found, also in the plural")
    end
    dictionary.doc_disabled_dicts = { ["Rig English"] = true }
    t:eq(review(), nil, "a dictionary that is off for this book is not asked")
    dictionary.doc_disabled_dicts = nil

    -- The source of random words
    local draws = {}
    function WordReview:pickFallbackWord()
        local drawn = table.remove(draws, 1)
        return drawn and { word = drawn }
    end
    t:set("floatingdictionary_wordreview_source_mode", "both")
    WordStore.removeAll()
    WordStore.add(t:ui(), "nosuchword", "A sentence.", "nosuchword")
    draws = { "dog" }
    word, tried = review()
    t:eq(word, "dog", "a random word comes in when the saved ones have no entry")
    t:eq(tried, "nosuchword dog", "after one attempt at them")
    t:set("floatingdictionary_wordreview_source_mode", "random")
    draws = { "empty", "ripe", "dog", "river" }
    word, tried = review()
    t:eq(word .. " after " .. tried, "dog after empty ripe dog", "one that is only spelt like an entry does not count")
    draws = { "ripe", "empty", "nosuchword", "river" }
    t:eq(review(), nil, "three words are enough")
    t:eq(#draws, 1, "so that opening a book does not take for ever")
end
