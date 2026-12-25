-- With FastDict turned off, KOReader's own search answers for the review card, which has no use for words that are only
-- spelt alike.
--@settings { ["floatingdictionary_fastdict_enabled"] = false, ["floatingdictionary_wordreview_on_open"] = false }
return function(t)
    local words = t:load("words")(t)
    words.add("river", "zzqqx")
    local plugin = t:plugin()
    local entries = plugin:findEntries("river")
    t:check(entries and #entries >= 3, "the dictionaries answer: " .. (entries and #entries or 0))
    t:eq(plugin:findEntries("strem"), nil, "nothing for a word that is only spelt alike")
    t:broadcast("Suspend")
    t:broadcast("Resume")
    t:wait_for(function() return plugin.review_card end, 5)
    t:check(plugin.review_card, "the review card comes")
    t:shot("review")
    t:close_windows()
    t:hold(t:word_box("river"))
    t:wait_for(function() return t:card() end)
    t:eq(t:card() and t:card_word(), "river", "and the card works as before")
end
