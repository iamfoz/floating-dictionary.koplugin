--@book rig.pdf
--@settings { ["floatingdictionary_save_destination"] = "word_review" }
-- In a PDF, too, a word is saved with its whole sentence, even if a comma or the end of a line follows it.
return function(t)
    local words = t:load("words")(t)
    local sentence = "The river ran past the old mill, and a small stream joined the river near the bridge."
    for _, case in ipairs({ { "mill,", "mill" }, { "bridge.", "bridge" }, { "stream", "stream" } }) do
        words.save(case[1])
        local entry = t:saved_words()[case[2]]
        t:eq(entry and entry.word .. ": " .. tostring(entry.context), case[2] .. ": " .. sentence, case[1])
        t:close_windows()
    end
end
