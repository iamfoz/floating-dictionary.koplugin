-- "Save" in the small menu saves the word of the entry that the card shows, as the button of the card does.
return function(t)
    local function save_second_entry(tap_save)
        t:hold(t:word_box("the"))
        t:wait(0.6)
        t:eq(t:card_word(), "the", "two entries answer this word")
        t:card():onNextDictionary()
        t:wait(0.4)
        t:eq(t:card_word(), "jukes, the", "the second one is on the card")
        tap_save()
        t:wait(0.4)
        local words = {}
        for word in pairs(t:saved_words()) do
            table.insert(words, word)
        end
        return table.concat(words, " / ")
    end
    t:eq(save_second_entry(function()
        t:tap(t:walk(t:small_menu(), function(w) return w.onTapSelectButton and w.text == "Save" end).dimen)
    end), "jukes, the", "the small menu saves that one")
    t:check(t:saved_words()["jukes, the"].context, "with the sentence in the book")
    t:close_card()
    t:wait(0.6)
    t:eq(save_second_entry(function() t:tap_action("vocabulary") end), "jukes, the", "the card saves the same word")
end
