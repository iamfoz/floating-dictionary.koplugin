--@book rig.pdf
--@settings { ["floatingdictionary_save_destination"] = "word_review" }
-- In a PDF, too, a word is saved with its whole sentence, even if a comma or the end of a line follows it.
return function(t)
    local words = t:load("words")(t)
    for _, case in ipairs({
        { "mill,", "The river ran past the old mill, and a small stream joined the river near the bridge." },
        { "bridge.", "The river ran past the old mill, and a small stream joined the river near the bridge." },
    }) do
        words.save(case[1])
        local found
        for _, entry in pairs(t:saved_words()) do
            found = found or entry.context
        end
        t:eq(found, case[2], case[1])
        t:tap_action("vocabulary")
        t:close_windows()
    end
end
